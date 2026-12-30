import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:photo_view/src/controller/photo_view_geometry.dart';
import 'package:photo_view/src/controller/photo_view_metrics.dart';
import 'package:photo_view/src/controller/photo_view_move.dart';
import 'package:photo_view/src/notifications/photo_view_notification.dart';
import 'package:photo_view/src/view/photo_view_position.dart';

/// How fast a finger has to leave the screen, in logical pixels per second, for
/// the content to go on.
const _minFlingSpeed = 400;

/// How far the content goes after a fling, in logical pixels.
const _flingDistance = 100.0;

/// How long after a pinch the last finger is still part of it.
///
/// Fingers never leave at the same time. The last one is still moving fast,
/// but nobody wants to throw the content with it.
const _pinchTail = Duration(milliseconds: 100);

/// One gesture that moves the content, from when some fingers grab it until
/// they leave.
///
/// It keeps the point of the content that the fingers grabbed under them.
class PhotoViewDrag {
  /// Grabs the content of [_position], and tells about it.
  PhotoViewDrag(
    this._position,
    ScaleStartDetails details, {
    required this.touches,
    bool isLost = false,
  })  : _start = _position.metrics!,
        _isLost = isLost,
        _focalPoint = _toLocal(_position, details.focalPoint) {
    _grabbed = _start.grab(_focalPoint);
    if (details.pointerCount == 1) _pivot = _position.heldPoint;

    PhotoViewNotification start(PhotoViewMetrics? metrics) {
      return PhotoViewScaleStartNotification(
        context: _position.context,
        controller: _position.controller,
        metrics: metrics!,
        pageIndex: _position.pageIndex,
        details: details,
      );
    }

    if (isLost) {
      _takeover = _position.takeovers;
      _position.dispatch(start);
    } else {
      _takeover = _position.startDragging(cause: start);
    }
    _followCallbacks();
  }

  /// How many times a finger had touched the screen when this started.
  final int touches;

  final PhotoViewPosition _position;
  PhotoViewMetrics _start;

  /// How the fingers left the content the last time that they moved.
  late PhotoViewMetrics _last = _start;

  /// The point between the fingers, in local coordinates.
  Offset _focalPoint;

  /// The content under [_focalPoint], see [PhotoViewGeometry.grab].
  late Offset _grabbed;

  /// The point of the content that stayed in its place while the scale was
  /// going back to its limits, if the last finger of a pinch stopped that.
  Offset? _pivot;

  /// The point of the content that stays in its place if the scale has to go
  /// back to its limits now.
  Offset? get heldPoint => _pivot ?? _position.metrics?.grab(_focalPoint);

  /// How far apart the fingers are, compared to when they came.
  double _spread = 1;

  /// The [_spread] at [_start].
  double _startSpread = 1;

  /// How much the fingers turned, which can be more than a full turn.
  double _turned = 0;
  double _lastRotation = 0;

  Duration? _lastUpdate;

  /// What [PhotoViewPosition.takeovers] was when the fingers got the content.
  late int _takeover;

  /// Whether something else, for example a controller, took the content from
  /// the fingers.
  ///
  /// As in any scrollable, they do not get it back until they touch it again.
  bool get _hasLost => _isLost || _takeover != _position.takeovers;
  final bool _isLost;

  /// In a mirrored view, the content turns the other way around.
  late final double _turnSign = _areaOnScreen < 0 ? -1 : 1;

  /// How much space one logical pixel takes on the screen, negative in a
  /// mirrored view.
  double get _areaOnScreen {
    final renderObject = _position.context.findRenderObject()!;
    final transform = renderObject.getTransformTo(null);
    return transform.entry(0, 0) * transform.entry(1, 1) -
        transform.entry(0, 1) * transform.entry(1, 0);
  }

  /// Whether the view is painted, unlike a page that a gallery only keeps.
  ///
  /// If it is not, nobody can tell where the fingers are on it.
  bool get _isOnScreen => _areaOnScreen != 0;

  /// Whether the fingers may have moved while the view was not painted, for
  /// example because a gallery showed another page.
  bool _hasLeftScreen = false;

  /// Follows the fingers.
  void update(ScaleUpdateDetails details) {
    final now = _position.metrics;
    if (now == null) return;
    _spread = details.scale;
    if (!_isOnScreen) _hasLeftScreen = true;
    if (_hasLost || !_isOnScreen) return _tell(now, details);
    if (_hasLeftScreen) {
      _hasLeftScreen = false;
      _focalPoint = _toLocal(_position, details.focalPoint);
      _lastRotation = details.rotation;
      _grabAgain(now);
    }
    _followLayout(now);
    final widget = _position.widget;
    final isPinch = details.pointerCount > 1;
    _lastUpdate = details.sourceTimeStamp;
    if (isPinch && details.scale != 1) _position.lastPinch = _lastUpdate;

    var next = now;
    if (widget.scaleEnabled && isPinch) {
      final wanted = _start.scale * _spread / _startSpread;
      final scale = widget.strictScale ? next.clampScale(wanted) : wanted;
      // With strictScale, the fingers can want a smaller scale than the initial
      // one of now, which can be bigger than the one from the start.
      final isBack =
          scale == next.initialScale && wanted <= _start.initialScale;
      next = next.withPickedScale(
        scale,
        reference: isBack ? scale : _start.initialScale,
      );
    }
    if (widget.rotateEnabled) {
      // The angle between two fingers jumps when it crosses half a turn.
      _turned += _turnSign * wrapAngle(details.rotation - _lastRotation);
      _lastRotation = details.rotation;
      next = next.copyWith(rotation: _start.rotation + _turned);
    }
    if (widget.panEnabled) {
      _focalPoint = _toLocal(_position, details.focalPoint);
    }
    final wanted = next.dragTo(_focalPoint, _grabbed);
    next = _position.bounded(next.copyWith(position: wanted));
    // The fingers went on after the edge. When they turn around, the content
    // comes along at once. While zooming it does not, or going back to the same
    // scale would not go back to the same place.
    if (next.position != wanted &&
        next.scale == _start.scale &&
        next.rotation == _start.rotation) {
      _grabbed = next.grab(_focalPoint);
    }
    // From here on, the content is where the fingers left it. They may have
    // caught it on its way to another scale.
    if (!next.scaleState.isZooming &&
        (next.position != now.position ||
            next.scale != next.scaleFor(next.scaleState))) {
      next = next.withPickedScale(next.scale);
    }

    _last = next;
    _tell(next, details);
    _followCallbacks();
  }

  /// Zooms with [zoom], and goes on from there if the fingers have the content.
  ///
  /// For example, the user can turn the wheel of a mouse while dragging with
  /// it.
  void zoomWith(VoidCallback zoom) {
    final hadLost = _hasLost;
    zoom();
    if (!hadLost) _followCallbacks();
  }

  /// Goes on from where a callback put the content, if it did.
  ///
  /// For example, a callback can keep the content on one axis.
  void _followCallbacks() {
    final metrics = _position.metrics;
    final isMoved = !_isLost && _takeover != _position.takeovers;
    if (!isMoved || metrics == null || _position.currentMove != null) return;
    _takeover = _position.startDragging();
    _grabAgain(metrics);
  }

  /// Makes the current places of the fingers and the content the start of the
  /// drag.
  void _grabAgain(PhotoViewMetrics metrics) {
    _start = metrics;
    _last = metrics;
    _startSpread = _spread > 0 ? _spread : 1;
    _turned = 0;
    _pivot = null;
    _grabbed = metrics.grab(_focalPoint);
  }

  void _tell(PhotoViewMetrics next, ScaleUpdateDetails details) {
    _position.update(
      next,
      cause: (metrics) => PhotoViewScaleUpdateNotification(
        context: _position.context,
        controller: _position.controller,
        metrics: metrics!,
        pageIndex: _position.pageIndex,
        details: details,
      ),
    );
  }

  /// Goes on in a new layout, for example because a callback hid an app bar.
  void _followLayout(PhotoViewMetrics now) {
    if (now.childSize != _start.childSize) _changeContent(now);
    // The scale of a content that is not zoomed follows the size of the view.
    // Then it is as if the content had started at that scale.
    if (now.scale == _last.scale) return;
    _start = _start.copyWith(
      scale: _start.scale == _last.scale
          ? now.scale
          : _start.scale * now.scale / _last.scale,
      initialScale: now.initialScale,
    );
  }

  /// Goes on with another image, for instance a better version of the same one.
  void _changeContent(PhotoViewMetrics now) {
    final start = _position
        .resized(_start, now.childSize)
        .copyWith(initialScale: now.initialScale);
    if (start.scale > 0) {
      final ratio = _start.scale / start.scale;
      _grabbed *= ratio;
      _pivot = _pivot == null ? null : _pivot! * ratio;
    }
    _start = start;
    _last = _position.resized(_last, now.childSize);
  }

  /// Lets the content go.
  ///
  /// Returns whether the fingers that are still there have to touch the content
  /// again to get it.
  bool end(ScaleEndDetails details) {
    final hasLost = _hasLost;
    _position.stopDragging(heldPoint);

    final request = _position.requests;
    _position.dispatch(
      (metrics) => PhotoViewScaleEndNotification(
        context: _position.context,
        controller: _position.controller,
        metrics: metrics!,
        pageIndex: _position.pageIndex,
        details: details,
      ),
      // The content may have lost its space while the fingers were on it.
      metrics: _position.lastMetrics,
    );
    if (_position.currentMove != null) return true;
    if (_position.goBackToLimits()) return hasLost;
    final metrics = _position.metrics;
    if (metrics == null || request != _position.requests) return hasLost;

    _followLayout(metrics);
    final velocity = _vectorToLocal(details.velocity.pixelsPerSecond);
    if (_position.widget.panEnabled &&
        metrics.scale == _start.scale &&
        !hasLost &&
        !_isEndOfPinch &&
        velocity.distance >= _minFlingSpeed) {
      final direction = velocity / velocity.distance;
      unawaited(
        _position.animate(
          PhotoViewMove(
            position: metrics.position + direction * _flingDistance,
          ),
        ),
      );
    }
    return hasLost;
  }

  bool get _isEndOfPinch {
    return switch ((_lastUpdate, _position.lastPinch)) {
      (final last?, final pinch?) => last - pinch < _pinchTail,
      _ => false,
    };
  }

  Offset _vectorToLocal(Offset vector) {
    return _toLocal(_position, vector) - _toLocal(_position, Offset.zero);
  }

  // The view may move while it is being dragged, for instance because it grows
  // with its content. The local coordinates in the details do not know.
  static Offset _toLocal(PhotoViewPosition position, Offset globalPoint) {
    final box = position.context.findRenderObject()! as RenderBox;
    return box.globalToLocal(globalPoint);
  }
}

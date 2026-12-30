import 'dart:async';
import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:photo_view/src/controller/photo_view_controller.dart';
import 'package:photo_view/src/controller/photo_view_geometry.dart';
import 'package:photo_view/src/controller/photo_view_metrics.dart';
import 'package:photo_view/src/controller/photo_view_move.dart';
import 'package:photo_view/src/gallery/photo_view_page_scope.dart';
import 'package:photo_view/src/notifications/photo_view_interest.dart';
import 'package:photo_view/src/notifications/photo_view_notification.dart';
import 'package:photo_view/src/photo_view.dart';
import 'package:photo_view/src/scale/photo_view_scale_state.dart';

/// Creates a notification about [metrics].
typedef PhotoViewNotificationBuilder<T extends PhotoViewNotification> = T
    Function(PhotoViewMetrics? metrics);

/// How one [PhotoView] shows its content, and the only place that changes it.
///
/// It is to a [PhotoView] what a [ScrollPosition] is to a [Scrollable]. The
/// render object asks it for the layout and listens to it. Gestures and
/// controllers move it. It tells everybody else about it.
class PhotoViewPosition extends ChangeNotifier
    implements PhotoViewControllerClient {
  /// Creates the position of the [PhotoView] at [context].
  PhotoViewPosition({
    required this.context,
    required PhotoView widget,
    required PhotoViewController controller,
    required TickerProvider vsync,
  })  : _widget = widget,
        _controller = controller {
    _animation = AnimationController(vsync: vsync)..addListener(_tick);
    _controller.attach(this);
  }

  /// The context of the [PhotoView].
  final BuildContext context;

  late final AnimationController _animation;
  Curve _curve = defaultMoveCurve;

  /// What the animation is doing, and where the content was when it started.
  ({PhotoViewMove move, PhotoViewMetrics from})? _moving;

  /// The point of the content that the last fingers held, see
  /// [PhotoViewGeometry.grab].
  ///
  /// If they left the scale past the limits, it goes back around this point. It
  /// is null once somebody else chooses the scale.
  Offset? get heldPoint => _heldPoint;
  Offset? _heldPoint;

  // What listeners heard last. It is behind [metrics] until the end of a frame
  // that changed the layout.
  PhotoViewMetrics? _announced;
  PhotoViewScaleState? _announcedScaleState;
  final _afterFrame = <VoidCallback>[];
  bool _isAnnouncementScheduled = false;

  bool _isSizedByContent = false;
  BoxConstraints _constraints = const BoxConstraints();
  bool _isActive = true;
  bool _isDisposed = false;

  /// How the content is shown, or null while there is nothing to show.
  PhotoViewMetrics? get metrics => _metrics;
  PhotoViewMetrics? _metrics;

  /// How the content is shown, or was shown for the last time.
  PhotoViewMetrics? get lastMetrics => _metrics ?? _hiddenMetrics;
  PhotoViewMetrics? _hiddenMetrics;

  @override
  bool get isDisplaying => _metrics != null;

  /// How many times somebody asked for a movement, even for one that changes
  /// nothing.
  ///
  /// Compare it before and after calling back to know if the callback did.
  int get requests => _requests;
  int _requests = 0;

  /// How many times something took the content from whatever was moving it.
  ///
  /// If it is not the same number as when some fingers got the content, they
  /// have lost it.
  int get takeovers => _takeovers;
  int _takeovers = 0;

  /// Whether the render object has to lay the content out again.
  bool get needsLayout => _needsLayout;
  bool _needsLayout = true;

  /// Whether there are fingers moving the content.
  bool get isDragging => _isDragging;
  bool _isDragging = false;

  /// When two fingers changed the scale for the last time.
  Duration? lastPinch;

  /// What the content is being animated to, if it is.
  PhotoViewMove? get currentMove => _moving?.move;

  /// The configuration of the view.
  PhotoView get widget => _widget;
  PhotoView _widget;
  set widget(PhotoView value) {
    final old = _widget;
    _widget = value;
    if (old.initialScale != value.initialScale ||
        old.minScale != value.minScale ||
        old.maxScale != value.maxScale ||
        old.alignment != value.alignment ||
        old.viewportSize != value.viewportSize ||
        old.childSize != value.childSize ||
        old.shrinkWrap != value.shrinkWrap ||
        old.unboundedPan != value.unboundedPan) {
      _markNeedsLayout();
    }
  }

  /// The controller that moves the view and remembers how it was.
  PhotoViewController get controller => _controller;
  PhotoViewController _controller;
  set controller(PhotoViewController value) {
    if (value == _controller) return;
    _controller.detach(this);
    _controller = value..attach(this);
    _clear();
  }

  /// The direction that [PhotoView.alignment] is resolved with.
  TextDirection? get textDirection => _textDirection;
  TextDirection? _textDirection;
  set textDirection(TextDirection? value) {
    if (value == _textDirection) return;
    _textDirection = value;
    _markNeedsLayout();
  }

  /// The size of the image, once it is known.
  ///
  /// Not used by a [PhotoView.customChild].
  Size? get imageSize => _imageSize;
  Size? _imageSize;
  set imageSize(Size? value) {
    if (value == _imageSize) return;
    _imageSize = value;
    _markNeedsLayout();
  }

  /// Stops showing the content, until it is laid out again.
  ///
  /// The controller remembers how it was.
  void hide() {
    rememberDestination();
    _clear();
  }

  void _clear() {
    _takeOver();
    _hideMetrics();
    _markNeedsLayout();
  }

  void _hideMetrics() {
    _stopAnimation();
    _hiddenMetrics = lastMetrics;
    _metrics = null;
    // When the content appears again, the listeners are always told.
    _announced = null;
  }

  /// Leaves the controller to other views.
  void deactivate() {
    _isActive = false;
    rememberDestination();
    _controller.detach(this);
  }

  /// Takes the controller back after a [deactivate].
  void activate() {
    _isActive = true;
    if (_controller.isDisposed) return;
    _controller.attach(this);
    final metrics = _metrics;
    if (metrics == null) return;
    final moves = [..._controller.pendingMoves];
    // An animation goes on, so the content is not yet where [deactivate] said.
    _controller.remember(this, metrics);
    // Calls that were made after [deactivate] would be lost otherwise.
    moves.forEach(_controller.repeat);
  }

  /// How the content is going to be shown when it stops moving.
  @override
  PhotoViewMetrics? get destination {
    return switch ((_metrics, _moving)) {
      (final now?, (:final move, :final from)) =>
        _land(move, now, _constraints, from: from),
      _ => _metrics,
    };
  }

  /// Lets the controller know where the content is going, because nobody is
  /// going to see it get there.
  @override
  void rememberDestination() {
    if (destination case final destination?) {
      _controller.rememberLast(this, destination);
    }
  }

  @override
  void dispose() {
    _isDisposed = true;
    _controller.detach(this);
    _animation.dispose();
    super.dispose();
  }

  void _markNeedsLayout() {
    _needsLayout = true;
    notifyListeners();
  }

  // -------------------------------------------------------------------------
  // Layout

  /// Fits the content in [constraints] and returns the size of the view.
  ///
  /// Called while laying out, so nobody hears about it until the frame ends.
  Size layout(BoxConstraints constraints) {
    _needsLayout = false;
    final previous = _metrics;
    // Somebody moved the content while there was no space to show it.
    if (previous == null && _controller.pendingMoves.isNotEmpty) _takeOver();
    final next = _fit(constraints);
    if (next == null) {
      rememberDestination();
      // The fingers still have it, and can go on when there is space again.
      _hideMetrics();
      return constraints.constrain(Size.zero);
    }
    _constraints = constraints;
    _isSizedByContent = _widget.shrinkWrap ||
        !constraints.hasBoundedWidth ||
        !constraints.hasBoundedHeight;
    if (next != previous) {
      _metrics = next;
      if (previous != null) _adaptMovement(previous, next);
      _controller.remember(this, next);
      _scheduleAnnouncement();
    }
    return next.boxSize;
  }

  /// The size that [layout] would return.
  Size sizeFor(BoxConstraints constraints) {
    return _fit(constraints)?.boxSize ?? constraints.constrain(Size.zero);
  }

  /// [metrics] with a content of another size.
  ///
  /// Another image is as big on the screen as the previous one, because it is
  /// often a better version of the same photo. The scale of a custom child does
  /// not depend on its size.
  PhotoViewMetrics resized(PhotoViewMetrics metrics, Size childSize) {
    return metrics.copyWith(
      childSize: childSize,
      scale: metrics.scale * _scaleRatio(metrics.childSize, childSize),
    );
  }

  double _scaleRatio(Size oldSize, Size newSize) {
    return _widget.child == null ? _sizeRatio(oldSize, newSize) : 1;
  }

  /// How many times bigger [a] is than [b].
  static double _sizeRatio(Size a, Size b) {
    return a == b ? 1 : math.sqrt((a.width / b.width) * (a.height / b.height));
  }

  /// How many times bigger the content is on the screen in [next] than it was
  /// in [previous].
  static double _growth(PhotoViewMetrics previous, PhotoViewMetrics next) {
    if (previous.scale == 0) return 1;
    return next.scale /
        previous.scale *
        _sizeRatio(next.childSize, previous.childSize);
  }

  /// Makes the current movement, which started in a layout like [previous], go
  /// on in the one of [next].
  void _adaptMovement(PhotoViewMetrics previous, PhotoViewMetrics next) {
    final scaleRatio = _scaleRatio(previous.childSize, next.childSize);
    if (_heldPoint case final point?) _heldPoint = point / scaleRatio;

    final moving = _moving;
    if (moving == null) return;
    var move = moving.move.timesScale(scaleRatio);
    var from = resized(moving.from, next.childSize);
    if (move.changesScale) {
      // The limits always apply after a new size, see [_refit].
      if (!_hasSameLimits(previous, next)) move = move.withinScaleLimits();
    } else if (next.scale != from.scale) {
      final growth = _growth(previous, next);
      move = move.timesPosition(growth);
      from = from.copyWith(position: from.position * growth, scale: next.scale);
    }
    _moving = (move: move, from: from);
  }

  /// The size of the content, or zero if it is not known: while the image
  /// loads, or for a custom child without a `childSize`.
  Size get contentSize {
    return _widget.child == null
        ? _imageSize ?? Size.zero
        : _widget.childSize ?? Size.zero;
  }

  /// The size that the view would like to have if one side is given: the one of
  /// the content, or less if it has to be made smaller to fit.
  Size intrinsicSize({double width = double.infinity, double? height}) {
    final constraints = BoxConstraints.tightFor(
      width: width.isFinite ? width : null,
      height: height != null && height.isFinite ? height : null,
    );
    final wanted = contentSize;
    if (wanted.isEmpty) return Size.zero;
    final fitted = sizeFor(constraints);
    return Size(
      math.min(wanted.width, fitted.width),
      math.min(wanted.height, fitted.height),
    );
  }

  /// How the content is shown within [constraints], or null if there is no
  /// space for it.
  PhotoViewMetrics? _fit(BoxConstraints constraints) {
    final viewportSize = _widget.viewportSize ?? constraints.biggest;
    final childSize = _widget.child == null
        ? _imageSize ?? Size.zero
        : _widget.childSize ?? viewportSize;
    assert(childSize.isFinite, _debugMissingChildSize(constraints));
    if (viewportSize.isEmpty || childSize.isEmpty) return null;

    final previous = _metrics;
    var next = _limitsFor(
      previous == null ? null : resized(previous, childSize),
      viewportSize: viewportSize,
      childSize: childSize,
    );
    if (previous == null) {
      PhotoViewMetrics laidOut(PhotoViewMetrics metrics) {
        final result = bounded(metrics);
        return result.copyWith(boxSize: _sizeOf(result, constraints));
      }

      next = _controller.restore(next, (last) => resized(last, childSize));
      next = _refit(next, previous: _controller.lastShown);
      for (final call in _controller.pendingMoves) {
        final move = call.withinScaleLimits();
        // The focal point is a place in the view, so what is there depends on
        // the limits of the position.
        next = move.focalPoint == null
            ? move.resolve(next)
            : laidOut(_land(move, laidOut(next), constraints));
      }
    } else if (!_hasSameLimits(previous, next)) {
      next = _refit(next, previous: previous);
    }
    next = bounded(next);
    return next.copyWith(boxSize: _sizeOf(next, constraints));
  }

  /// [previous] with the sizes and the scale limits of now, or the initial
  /// metrics if there is none.
  PhotoViewMetrics _limitsFor(
    PhotoViewMetrics? previous, {
    required Size viewportSize,
    required Size childSize,
  }) {
    final minScale = _widget.minScale.resolve(
      viewportSize: viewportSize,
      childSize: childSize,
    );
    final maxScale = math.max(
      minScale,
      _widget.maxScale.resolve(
        viewportSize: viewportSize,
        childSize: childSize,
      ),
    );
    final wantedScale = _widget.initialScale.resolve(
      viewportSize: viewportSize,
      childSize: childSize,
    );
    assert(
      minScale.isFinite && minScale >= 0 && wantedScale.isFinite,
      'The scale of a PhotoView has to be finite, and it cannot be negative. '
      'For a content of $childSize in a viewport of $viewportSize, the '
      'PhotoViewScale of minScale, ${_widget.minScale}, is $minScale and the '
      'one of initialScale, ${_widget.initialScale}, is $wantedScale.',
    );
    final initialScale = wantedScale.clamp(minScale, maxScale);
    return PhotoViewMetrics(
      position: previous?.position ?? Offset.zero,
      scale: previous?.scale ?? initialScale,
      rotation: previous?.rotation ?? 0,
      scaleState: previous?.scaleState ?? PhotoViewScaleState.initial,
      initialScale: initialScale,
      minScale: minScale,
      maxScale: maxScale,
      childSize: childSize,
      viewportSize: viewportSize,
      alignment: _widget.alignment.resolve(textDirection),
      boxSize: previous?.boxSize,
    );
  }

  bool _hasSameLimits(PhotoViewMetrics a, PhotoViewMetrics b) {
    return a.initialScale == b.initialScale &&
        a.minScale == b.minScale &&
        a.maxScale == b.maxScale &&
        a.childSize == b.childSize &&
        a.viewportSize == b.viewportSize;
  }

  /// Brings the scale of [metrics] to where its limits want it.
  ///
  /// The position is still the one of [previous], which is how the content was
  /// shown before its size or its limits changed.
  PhotoViewMetrics _refit(
    PhotoViewMetrics metrics, {
    required PhotoViewMetrics? previous,
  }) {
    // The animation finds its way to the new scale by itself.
    if (_moving?.move.changesScale ?? false) return metrics;
    final scaleState = metrics.scaleState;
    // The fingers may go past the limits. It comes back when they leave.
    if (scaleState.isZooming && isDragging) return metrics;
    final scale = metrics.scaleFor(scaleState);
    // A zoomed photo stays zoomed, even if the initial scale is another one
    // now. For example, an app can hide its app bar because of the zoom, which
    // makes the view bigger. If that undid the zoom, the app bar would come
    // back.
    if (scale == metrics.scale) return metrics;
    final next = scaleState.isZooming
        ? metrics.withPickedScale(scale)
        : metrics.copyWith(scale: scale);
    if (previous == null) return next;
    // The same part of the content stays in the same place.
    return next.copyWith(position: next.position * _growth(previous, next));
  }

  Size _sizeOf(PhotoViewMetrics metrics, BoxConstraints constraints) {
    final content = metrics.childSize * metrics.scale;
    if (_widget.shrinkWrap) return constraints.constrain(content);
    // A side without a limit is as big as the content too.
    return constraints.constrain(
      Size(
        constraints.hasBoundedWidth ? constraints.maxWidth : content.width,
        constraints.hasBoundedHeight ? constraints.maxHeight : content.height,
      ),
    );
  }

  String _debugMissingChildSize(BoxConstraints constraints) {
    return 'A PhotoView.customChild without a childSize makes its child as big '
        'as the space it has, but there is no limit to that space: '
        '$constraints. Pass a childSize, or put the PhotoView in a widget that '
        'has a size.';
  }

  // -------------------------------------------------------------------------
  // Movement

  @override
  void jump(PhotoViewMove move) {
    _requests++;
    // This is where somebody wants the content, even if it is past the limits.
    _heldPoint = null;
    final target = _land(move, _stopped, _constraints);
    // If nothing changes, the fingers keep the content.
    if (_moving == null && target == _metrics) return;
    _takeOver();
    update(target);
  }

  /// The scale that is [factor] times as big as the current one, or the limit
  /// that is in the way.
  ///
  /// Null if the content cannot be zoomed that way.
  double? scaleTimes(double factor) {
    final now = _metrics;
    if (now == null) return null;
    final wanted = now.clampScale(now.scale * factor);
    // Without limits, it would get to zero or to infinity, and stay there.
    if (wanted == 0 || !wanted.isFinite) return null;
    // Zooming in and back out does not always end at exactly the same number.
    final scale =
        now.looksTheSame(wanted, now.initialScale) ? now.initialScale : wanted;
    // A controller can leave it past a limit. Zooming further that way does not
    // bring it back.
    return (scale - now.scale) * (factor - 1) > 0 ? scale : null;
  }

  /// Makes the content [factor] times as big at once, within its limits. What
  /// is at [focalPoint] stays there.
  void zoom(double factor, {required Offset focalPoint}) {
    if (scaleTimes(factor) case final scale?) {
      jump(PhotoViewMove(scale: scale, focalPoint: focalPoint));
    }
  }

  @override
  Future<void> animate(
    PhotoViewMove move, {
    Duration duration = defaultMoveDuration,
    Curve curve = defaultMoveCurve,
  }) async {
    _requests++;
    if (move.changesScale) _heldPoint = null;
    if (!_changesNothing(move)) {
      await _run(move, duration: duration, curve: curve);
    }
  }

  /// Whether an animation to where [move] goes can be left out.
  ///
  /// Then the fingers keep the content. If it is only going back to the limits,
  /// that goes on.
  bool _changesNothing(PhotoViewMove move) {
    final now = _stopped;
    if (_resolve(move, now) != now) return false;
    final running = _moving?.move;
    if (_heldPoint == null || !_isPastLimits(now)) return running == null;
    // On the way back, the position would not stay as it is.
    return move.position == null &&
        running?.position == null &&
        running?.rotation == null;
  }

  Future<void> _run(
    PhotoViewMove request, {
    Duration duration = defaultMoveDuration,
    Curve curve = defaultMoveCurve,
  }) async {
    var move = request;
    var from = _stopped;
    // If this stops an animation that would have ended within the limits, the
    // content still has to get there.
    final wasGoingWithin = _moving != null && !_isPastLimits(destination!);
    final heldPoint =
        _heldPoint ?? (wasGoingWithin ? from.grab(from.anchor) : null);
    _takeOver();
    // Whatever the content does, it goes back to the limits on the way.
    if (heldPoint != null && !move.changesScale && _isPastLimits(from)) {
      move = move.backToLimits(
        scale: from.scale,
        focalPoint: from.find(heldPoint),
        endsAtInitialScale: from.clampScale(from.scale) == from.initialScale,
      );
    }
    // Any number of full turns looks the same. Take the short way back.
    if (request case PhotoViewMove(scaleState: _?, :final rotation?)) {
      from = from.copyWith(
        rotation: rotation + wrapAngle(from.rotation - rotation),
      );
    }
    final target = _resolve(move, from);
    if (target == from) return update(target);

    // Tell where this goes before going there. The animation controller calls
    // back as soon as it starts, and any callback may want to go elsewhere.
    final takeover = _takeovers;
    _moving = (move: move, from: from);
    update(
      from.copyWith(scaleState: target.scaleState),
      targetScale: target.scale,
    );
    if (_isDisposed || takeover != _takeovers || _metrics == null) return;

    _curve = curve;
    _animation.duration = duration;
    try {
      await _animation.forward(from: 0).orCancel;
    } on TickerCanceled {
      // Something else moves the content now.
    }
  }

  /// Animates the scale back to its limits if there is a [heldPoint], unless
  /// the content is still moving.
  ///
  /// Returns whether it does.
  bool goBackToLimits() {
    final now = _metrics;
    if (_isDisposed || now == null || _moving != null) return false;
    if (_heldPoint == null || !_isPastLimits(now)) {
      _heldPoint = null;
      return false;
    }
    unawaited(_run(const PhotoViewMove()));
    return true;
  }

  static bool _isPastLimits(PhotoViewMetrics metrics) {
    return metrics.clampScale(metrics.scale) != metrics.scale;
  }

  void _tick() {
    final now = _metrics;
    final moving = _moving;
    if (now == null || moving == null) return;
    final (:move, :from) = moving;

    if (_animation.value == _animation.upperBound) {
      _moving = null;
      update(_land(move, now, _constraints, from: from));
      goBackToLimits();
      return;
    }
    final target = _resolve(move, now, from: from);
    final t = _curve.transform(_animation.value);
    // Both ends are within the limits, but a step between them may not be. For
    // example, a content that gets smaller can leave a gap at one side before
    // it gets to the middle.
    update(
      bounded(
        now.copyWith(
          scale: move.changesScale
              ? lerpDouble(from.scale, target.scale, t)
              : null,
          rotation: lerpDouble(from.rotation, target.rotation, t),
          position: Offset.lerp(from.position, target.position, t),
        ),
      ),
    );
  }

  /// Takes the content from the fingers or the animation that has it.
  void _takeOver() {
    _takeovers++;
    _isDragging = false;
    _stopAnimation();
  }

  void _stopAnimation() {
    _moving = null;
    _animation.stop();
  }

  /// Lets the fingers have the content, and sends the notification that [cause]
  /// creates.
  ///
  /// Returns the [takeovers] at the start. A callback may already move the
  /// content, and then it is another number at the end.
  int startDragging({PhotoViewNotificationBuilder? cause}) {
    final now = _stopped;
    _takeOver();
    _heldPoint = null;
    _isDragging = true;
    final takeover = _takeovers;
    update(now, cause: cause);
    return takeover;
  }

  /// Takes the content from the fingers, which had it at [point], see
  /// [PhotoViewGeometry.grab].
  ///
  /// If they left the scale past the limits, [goBackToLimits] brings it back.
  void stopDragging(Offset? point) {
    _isDragging = false;
    final running = _moving?.move;
    // Something else is already choosing the scale.
    if (running?.changesScale ?? false) return;
    // Or the position, which stays the same around the alignment point.
    _heldPoint = running?.position == null ? point : Offset.zero;
  }

  /// How the content is shown if the current animation stops here.
  ///
  /// During an animation, the scale state is already the one at its end. If the
  /// content stops before that, its scale is not the one of that state.
  PhotoViewMetrics get _stopped {
    final now = _metrics!;
    final scaleState = now.scaleState;
    final isThere = !scaleState.isZooming &&
        now.looksTheSame(now.scale, now.scaleFor(scaleState));
    final isOnTheWay = _moving?.move.changesScale ?? false;
    return isOnTheWay && !isThere ? now.withPickedScale(now.scale) : now;
  }

  PhotoViewMetrics _resolve(
    PhotoViewMove move,
    PhotoViewMetrics now, {
    PhotoViewMetrics? from,
  }) {
    return bounded(move.resolve(now, from: from));
  }

  /// Where the content of a view in [constraints] is at the end of a [move].
  PhotoViewMetrics _land(
    PhotoViewMove move,
    PhotoViewMetrics now,
    BoxConstraints constraints, {
    PhotoViewMetrics? from,
  }) {
    final target = _resolve(move, now, from: from);
    if (move.focalPoint == null) return target;
    // With `shrinkWrap`, the view can change its size together with the
    // content. The focal point has to be right in the new size.
    final boxSize = _sizeOf(target, constraints);
    return _resolve(move, now.copyWith(boxSize: boxSize), from: from ?? now);
  }

  /// [metrics] without gaps around the content, unless they are allowed.
  PhotoViewMetrics bounded(PhotoViewMetrics metrics) {
    return _widget.unboundedPan ? metrics : metrics.withinBounds();
  }

  /// The scale state that a double tap goes to, if there is any other scale to
  /// go to.
  PhotoViewScaleState? get nextScaleState {
    final metrics = _metrics!;
    final current = metrics.scaleState;
    var next = current;
    // A cycle does not have to include every state, nor the current one.
    for (var i = 0; i < PhotoViewScaleState.values.length; i++) {
      final previous = next;
      next = _widget.scaleStateCycle(previous);
      if (next == current || next.isZooming) return null;
      final scale = metrics.scaleFor(next);
      if (current.isZooming ||
          !metrics.looksTheSame(scale, metrics.scaleFor(previous))) {
        // The limits may bring it back to where it started.
        return metrics.looksTheSame(scale, metrics.initialScale)
            ? PhotoViewScaleState.initial
            : next;
      }
    }
    return null;
  }

  // -------------------------------------------------------------------------
  // Telling everybody

  /// Shows the content as [next] says and tells everybody about it.
  ///
  /// The notification that [cause] creates is sent even if nothing changed.
  void update(
    PhotoViewMetrics next, {
    PhotoViewNotificationBuilder? cause,
    double? targetScale,
  }) {
    final previous = _metrics;
    final hasChanged = next != previous;
    // Something can move the content before anybody hears about it.
    _announcedScaleState ??= previous?.scaleState;
    if (hasChanged) {
      _needsLayout |= _isSizedByContent && next.scale != previous?.scale;
      _metrics = next;
      _announced = next;
      notifyListeners();
      _controller
        ..remember(this, next)
        ..announce(this);
    }
    if (cause != null) dispatch(cause, metrics: next);
    if (hasChanged) _dispatchChange(next, targetScale: targetScale);
  }

  /// Sends what [create] returns, with [metrics] or the current ones.
  void dispatch(
    PhotoViewNotificationBuilder create, {
    PhotoViewMetrics? metrics,
  }) {
    if (_isDisposed || !_isActive || !context.mounted) return;
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      // Building the view can end a gesture. For example, if doubleTapEnabled
      // becomes false, a tap that waits for a second one ends at once.
      // Callbacks may call setState, so they wait for the end of the frame.
      final current = metrics ?? _metrics;
      _afterFrame.add(() => dispatch(create, metrics: current));
      return _scheduleAnnouncement();
    }
    final notification = create(metrics ?? _metrics);
    // Whatever a listener does, the content has to go on.
    try {
      notification.dispatch(context);
    } catch (exception, stackTrace) {
      reportListenerError(notification, exception, stackTrace);
    }
  }

  /// The same as [dispatch], once the current frame is over.
  void dispatchAfterFrame(PhotoViewNotificationBuilder create) {
    _afterFrame.add(() => dispatch(create));
    _scheduleAnnouncement();
  }

  /// The page of a gallery that this is in.
  int? get pageIndex => PhotoViewPageScope.indexOf(context);

  void _dispatchChange(PhotoViewMetrics metrics, {double? targetScale}) {
    // Any callback may move the content. What it did has been told by then, so
    // the rest of this change is old news.
    bool isNews() => !_isDisposed && _metrics == metrics;

    if (!isNews()) return;
    final previousScaleState = _announcedScaleState;
    _announcedScaleState = metrics.scaleState;
    if (previousScaleState != null &&
        previousScaleState != metrics.scaleState) {
      _controller.countScaleState();
      dispatch(
        (_) => PhotoViewScaleStateNotification(
          context: context,
          controller: _controller,
          metrics: metrics,
          pageIndex: pageIndex,
          previousScaleState: previousScaleState,
          targetScale: targetScale ?? metrics.scale,
        ),
      );
    }
    if (isNews()) {
      dispatch(
        (_) => PhotoViewTransformNotification(
          context: context,
          controller: _controller,
          metrics: metrics,
          pageIndex: pageIndex,
        ),
      );
    }
  }

  void _scheduleAnnouncement() {
    if (_isAnnouncementScheduled) return;
    _isAnnouncementScheduled = true;
    SchedulerBinding.instance
      ..addPostFrameCallback((_) => _announce())
      ..ensureVisualUpdate();
  }

  void _announce() {
    _isAnnouncementScheduled = false;
    if (_isDisposed || !context.mounted) return;

    final metrics = _metrics;
    final hasChanged = metrics != null && metrics != _announced;
    if (hasChanged) {
      _announced = metrics;
      _controller.announce(this);
    }
    final callbacks = [..._afterFrame];
    _afterFrame.clear();
    for (final callback in callbacks) {
      callback();
    }
    if (hasChanged) _dispatchChange(metrics);
  }
}

/// The same angle between minus half a turn and half a turn, in radians.
double wrapAngle(double radians) {
  return radians - (radians / (2 * math.pi)).roundToDouble() * 2 * math.pi;
}

import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:photo_view/src/controller/photo_view_metrics.dart';
import 'package:photo_view/src/scale/photo_view_scale.dart';
import 'package:photo_view/src/scale/photo_view_scale_state.dart';

/// Differences below this, in logical pixels, come from rounding.
///
/// For example, an image that is fitted to the viewport can end up a tiny bit
/// wider than it. That does not mean that it can be dragged.
const _tolerance = 0.001;

/// All the maths about where the content of a `PhotoView` can be.
///
/// Laying out, gestures, animations and controllers go through here, so that
/// they always agree.
extension PhotoViewGeometry on PhotoViewMetrics {
  /// The point of the view that the content is attached to.
  Offset get anchor => alignment.alongSize(boxSize);

  /// Maps the child, laid out at its own size, to local coordinates.
  Matrix4 get transform {
    final target = anchor + position;
    final origin = alignment.alongSize(childSize);
    return Matrix4.translationValues(target.dx, target.dy, 0)
      ..multiply(Matrix4.rotationZ(rotation))
      ..multiply(Matrix4.diagonal3Values(scale, scale, 1))
      ..multiply(Matrix4.translationValues(-origin.dx, -origin.dy, 0));
  }

  /// The scale that a [state] stands for.
  ///
  /// [PhotoViewScaleState.zoomedIn] and [PhotoViewScaleState.zoomedOut] have no
  /// scale of their own, so for them it is the current [scale]. The result is
  /// always within the limits.
  double scaleFor(PhotoViewScaleState state) {
    final scale = switch (state) {
      PhotoViewScaleState.initial => initialScale,
      PhotoViewScaleState.covering => const PhotoViewScale.covered().resolve(
          viewportSize: viewportSize,
          childSize: childSize,
        ),
      PhotoViewScaleState.originalSize => 1.0,
      PhotoViewScaleState.zoomedIn ||
      PhotoViewScaleState.zoomedOut =>
        this.scale,
    };
    return clampScale(scale);
  }

  /// The scale closest to [scale] that respects the limits.
  double clampScale(double scale) => scale.clamp(minScale, maxScale);

  /// Whether nobody can tell the content at the scale [a] from the one at [b].
  bool looksTheSame(double a, double b) {
    return ((a - b) * childSize.longestSide).abs() < _tolerance;
  }

  /// These metrics at a [scale] that somebody picked, instead of at the one of
  /// a scale state.
  ///
  /// The [reference] is what counts as not being zoomed.
  PhotoViewMetrics withPickedScale(double scale, {double? reference}) {
    return copyWith(
      scale: scale,
      scaleState: switch (scale.compareTo(reference ?? initialScale)) {
        > 0 => PhotoViewScaleState.zoomedIn,
        < 0 => PhotoViewScaleState.zoomedOut,
        _ => PhotoViewScaleState.initial,
      },
    );
  }

  /// These metrics with the closest position that leaves no gap between the
  /// content and the viewport.
  PhotoViewMetrics withinBounds() => copyWith(position: clamp(position));

  /// The position closest to [position] that leaves no gap between the content
  /// and the viewport. If the content is smaller, there is only one.
  Offset clamp(Offset position) {
    final (horizontal, vertical) = _panRanges;
    return Offset(
      position.dx.clamp(horizontal.min, horizontal.max),
      position.dy.clamp(vertical.min, vertical.max),
    );
  }

  /// Whether the content can still be dragged in the direction of [vector].
  bool canMoveTowards(Offset vector) {
    if (vector.distance == 0) return false;
    final step = vector / vector.distance;
    final moved = clamp(position + step) - position;
    return moved.dx * step.dx + moved.dy * step.dy > _tolerance;
  }

  /// The point of the content at [localPosition], as a vector from the anchor.
  ///
  /// [dragTo] keeps that point under a finger.
  Offset grab(Offset localPosition) {
    if (scale == 0) return Offset.zero;
    return (localPosition - anchor - position).rotated(-rotation) / scale;
  }

  /// The position at which the point [grabbed] is at [localPosition].
  Offset dragTo(Offset localPosition, Offset grabbed) {
    return localPosition - anchor - (grabbed * scale).rotated(rotation);
  }

  /// Where the point [grabbed] is now.
  Offset find(Offset grabbed) {
    return anchor + position + (grabbed * scale).rotated(rotation);
  }

  /// How far the content can move on each axis.
  (_Range horizontal, _Range vertical) get _panRanges {
    // Both are relative to the anchor, at a position of zero.
    final origin = alignment.alongSize(childSize) * scale;
    final content = _boundsOfRotated(
      Rect.fromLTWH(
        -origin.dx,
        -origin.dy,
        childSize.width * scale,
        childSize.height * scale,
      ),
      rotation,
    );
    final viewport = alignment.alongSize(viewportSize);
    return (
      _panRange(
        start: content.left,
        end: content.right,
        viewportStart: -viewport.dx,
        viewportEnd: viewportSize.width - viewport.dx,
      ),
      _panRange(
        start: content.top,
        end: content.bottom,
        viewportStart: -viewport.dy,
        viewportEnd: viewportSize.height - viewport.dy,
      ),
    );
  }
}

typedef _Range = ({double min, double max});

_Range _panRange({
  required double start,
  required double end,
  required double viewportStart,
  required double viewportEnd,
}) {
  // The view grows with the content.
  if (!(viewportEnd - viewportStart).isFinite) return (min: 0, max: 0);

  final toStart = viewportStart - start;
  final toEnd = viewportEnd - end;
  if (toStart - toEnd > _tolerance) return (min: toEnd, max: toStart);

  // It fits, so it only moves if turning took it out of the viewport.
  final rest = clampDouble(
    0,
    math.min(toStart, toEnd),
    math.max(toStart, toEnd),
  );
  return (min: rest, max: rest);
}

Rect _boundsOfRotated(Rect rect, double radians) {
  if (radians == 0) return rect;
  final corners = [
    rect.topLeft,
    rect.topRight,
    rect.bottomRight,
    rect.bottomLeft,
  ].map((corner) => corner.rotated(radians));
  return Rect.fromLTRB(
    corners.map((corner) => corner.dx).reduce(math.min),
    corners.map((corner) => corner.dy).reduce(math.min),
    corners.map((corner) => corner.dx).reduce(math.max),
    corners.map((corner) => corner.dy).reduce(math.max),
  );
}

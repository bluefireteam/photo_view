import 'package:flutter/widgets.dart';
import 'package:photo_view/src/controller/photo_view_geometry.dart';
import 'package:photo_view/src/controller/photo_view_metrics.dart';
import 'package:photo_view/src/scale/photo_view_scale_state.dart';

/// A request to move the content of a `PhotoView`.
///
/// It says what somebody asked for instead of where that ends, because the
/// answer changes with the size of the view, even in the middle of an
/// animation.
@immutable
class PhotoViewMove {
  /// Asks for some values. The ones that are null stay as they are.
  const PhotoViewMove({
    this.position,
    this.scale,
    this.rotation,
    this.focalPoint,
    this.isScaleLimited = false,
  }) : scaleState = null;

  /// Asks for the scale of [scaleState], by default at the resting place.
  const PhotoViewMove.toScaleState(
    PhotoViewScaleState this.scaleState, {
    Offset this.position = Offset.zero,
    double this.rotation = 0,
  })  : scale = null,
        focalPoint = null,
        isScaleLimited = true;

  const PhotoViewMove._backToLimits({
    required this.position,
    required this.scale,
    required this.scaleState,
    required this.rotation,
    required this.focalPoint,
  }) : isScaleLimited = true;

  /// See [PhotoViewMetrics.position].
  final Offset? position;

  /// See [PhotoViewMetrics.scale].
  final double? scale;

  /// Whether [scale] stops at the limits, which may change on the way.
  final bool isScaleLimited;

  /// See [PhotoViewMetrics.rotation].
  final double? rotation;

  /// The point of the view, in local coordinates, whose content stays there.
  final Offset? focalPoint;

  /// See [PhotoViewMetrics.scaleState].
  final PhotoViewScaleState? scaleState;

  /// The same request, with a [scale] that is [factor] times as big.
  PhotoViewMove timesScale(double factor) {
    final scale = this.scale;
    if (scale == null) return this;
    return PhotoViewMove(
      position: position,
      scale: scale * factor,
      rotation: rotation,
      focalPoint: focalPoint,
      isScaleLimited: isScaleLimited,
    );
  }

  /// The same request, with a [position] that is [factor] times as far away.
  PhotoViewMove timesPosition(double factor) {
    final position = this.position;
    if (position == null || scaleState != null) return this;
    return PhotoViewMove(
      position: position * factor,
      scale: scale,
      rotation: rotation,
      isScaleLimited: isScaleLimited,
    );
  }

  /// The same request, with a scale that stops at the limits.
  PhotoViewMove withinScaleLimits() {
    if (isScaleLimited) return this;
    return PhotoViewMove(
      position: position,
      scale: scale,
      rotation: rotation,
      focalPoint: focalPoint,
      isScaleLimited: true,
    );
  }

  /// The same request, for a content at a [scale] past the limits that has to
  /// go back to them.
  ///
  /// What is at [focalPoint] stays there, unless this request already says
  /// something about the position.
  ///
  /// If [endsAtInitialScale], it still does if the limits change on the way.
  /// For example, an app bar can come back because the zoom ends.
  PhotoViewMove backToLimits({
    required double scale,
    required Offset focalPoint,
    required bool endsAtInitialScale,
  }) {
    return PhotoViewMove._backToLimits(
      position: position,
      scale: endsAtInitialScale ? null : scale,
      scaleState: endsAtInitialScale ? PhotoViewScaleState.initial : null,
      rotation: rotation,
      focalPoint: position == null ? this.focalPoint ?? focalPoint : null,
    );
  }

  /// This request and then [next], as a single one.
  ///
  /// Null if that is not possible, because what is at a [focalPoint] depends on
  /// where the first one ends.
  PhotoViewMove? followedBy(PhotoViewMove next) {
    if (focalPoint != null || next.focalPoint != null) return null;
    final position = next.position ?? this.position;
    final rotation = next.rotation ?? this.rotation;
    final PhotoViewMove(:scale, :scaleState, :isScaleLimited) =
        next.changesScale ? next : this;
    if (scaleState != null) {
      return PhotoViewMove.toScaleState(
        scaleState,
        position: position!,
        rotation: rotation!,
      );
    }
    return PhotoViewMove(
      position: position,
      scale: scale,
      rotation: rotation,
      isScaleLimited: isScaleLimited,
    );
  }

  /// Whether this decides everything, whatever came before.
  bool get isComplete {
    return position != null && rotation != null && changesScale;
  }

  /// Whether this has a say in the scale.
  bool get changesScale => scale != null || scaleState != null;

  /// Where this goes for a content that was at [from] when it was asked for.
  ///
  /// By default, [from] is [now], which has the sizes and the limits of the
  /// scale. The limits of the position are up to the caller.
  PhotoViewMetrics resolve(PhotoViewMetrics now, {PhotoViewMetrics? from}) {
    final start = from ?? now;
    var next = now.copyWith(
      position: position ?? start.position,
      rotation: rotation ?? start.rotation,
    );
    if (scale case final scale?) {
      next = next.withPickedScale(
        isScaleLimited ? next.clampScale(scale) : scale,
      );
    }
    if (scaleState case final state?) {
      next = next.copyWith(scale: next.scaleFor(state), scaleState: state);
    }
    if (focalPoint case final point?) {
      next = next.copyWith(position: next.dragTo(point, start.grab(point)));
    }
    return next;
  }
}

/// @docImport 'package:photo_view/src/controller/photo_view_metrics.dart';
/// @docImport 'package:photo_view/src/photo_view.dart';
/// @docImport 'package:photo_view/src/scale/photo_view_scale_state.dart';
library;

import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/// How big the content of a [PhotoView] is.
///
/// [PhotoView.initialScale], [PhotoView.minScale] and [PhotoView.maxScale] are
/// of this type. There are three kinds of it, and you can create your own:
///
///  * [PhotoViewScale.contained] shows the whole content, as big as possible.
///  * [PhotoViewScale.covered] fills the whole view with the content.
///  * [PhotoViewScale.absolute] is a number. A scale of `1.0` shows the content
///    at its original size. For an image, that is the size that it has in an
///    [Image].
///
/// The first two take a multiplier. For example,
/// `PhotoViewScale.contained(0.8)` is 80% of the size at which the content is
/// contained.
///
/// By default the content starts contained, and it has no limits.
///
/// You can mix them. For example, this photo cannot stay smaller than what
/// fits, nor bigger than four times its original size:
///
/// ```dart
/// const PhotoView(
///   image: AssetImage('assets/pudim.jpg'),
///   minScale: PhotoViewScale.contained(),
///   maxScale: PhotoViewScale.absolute(4),
/// )
/// ```
///
/// If the two limits contradict each other, [PhotoView.minScale] wins.
///
/// The numbers behind the contained and the covered scale depend on the sizes.
/// For example, a content of 100x50 in a view of 400x300 is contained at a
/// scale of `4.0`, when it is as wide as the view. It covers the view at a
/// scale of `6.0`, when it is as tall as the view. The numbers change when the
/// view is resized, for example because the phone is turned. An absolute scale
/// does not change.
///
/// ## Creating your own
///
/// If none of them does what you need, extend this class and override
/// [resolve], which gets the sizes and returns the scale. For example, this one
/// makes the content as wide as the view, so it needs a parent that limits the
/// width:
///
/// ```dart
/// class FitWidth extends PhotoViewScale {
///   const FitWidth();
///
///   @override
///   double resolve({required Size viewportSize, required Size childSize}) {
///     return viewportSize.width / childSize.width;
///   }
/// }
/// ```
///
/// Then use it like any other one.
///
/// Sample using it, for a long comic that is read from top to bottom:
///
/// ```dart
/// const PhotoView(
///   image: AssetImage('assets/long-comic.jpg'),
///   initialScale: FitWidth(),
///   alignment: Alignment.topCenter,
/// )
/// ```
///
/// **Note:** A subclass that has fields must override [operator ==] and
/// [hashCode], otherwise the layout is computed again on every build. For
/// example, this one takes a margin:
///
/// ```dart
/// class FitWidthWithMargin extends PhotoViewScale {
///   const FitWidthWithMargin(this.margin);
///
///   final double margin;
///
///   @override
///   double resolve({required Size viewportSize, required Size childSize}) {
///     return math.max(0, viewportSize.width - 2 * margin) / childSize.width;
///   }
///
///   @override
///   bool operator ==(Object other) {
///     return other is FitWidthWithMargin && other.margin == margin;
///   }
///
///   @override
///   int get hashCode => Object.hash(FitWidthWithMargin, margin);
/// }
/// ```
///
/// See also:
///
///  * [PhotoViewMetrics.initialScale], [PhotoViewMetrics.minScale] and
///    [PhotoViewMetrics.maxScale], the numbers that these scales are for the
///    current sizes.
///  * [PhotoViewScaleState], the scales that a double tap goes to.
///  * [BoxFit], the same idea for an [Image].
@immutable
abstract class PhotoViewScale {
  /// Allows subclasses to be const.
  ///
  /// See also:
  ///
  ///  * [resolve], the method that a subclass has to override.
  const PhotoViewScale();

  /// Always the given [scale], whatever the sizes are.
  ///
  /// At `1.0` the content has its original size, and at `2.0` it is twice as
  /// big.
  ///
  /// For example, this photo starts at its original size, even if a part of it
  /// is outside of the view then:
  ///
  /// ```dart
  /// const PhotoView(
  ///   image: AssetImage('assets/pudim.jpg'),
  ///   initialScale: PhotoViewScale.absolute(1),
  /// )
  /// ```
  ///
  /// The [scale] cannot be negative. For a [PhotoView.maxScale] it can be
  /// [double.infinity], which is the default and means that there is no limit.
  ///
  /// See also:
  ///
  ///  * [PhotoViewMetrics.childSize], the size of the content at a scale of
  ///    `1.0`.
  const factory PhotoViewScale.absolute(double scale) = _AbsoluteScale;

  /// The biggest scale at which the whole content is visible, times
  /// [multiplier].
  ///
  /// The content touches the view on two sides, like [BoxFit.contain]. This is
  /// the default [PhotoView.initialScale].
  ///
  /// For example, this photo starts with a bit of space all around it:
  ///
  /// ```dart
  /// const PhotoView(
  ///   image: AssetImage('assets/pudim.jpg'),
  ///   initialScale: PhotoViewScale.contained(0.9),
  /// )
  /// ```
  ///
  /// By default the [multiplier] is `1.0`. It cannot be negative.
  ///
  /// A side that the parent of the [PhotoView] does not limit does not count.
  /// If there is no limit on any side, this is the original size of the
  /// content, times [multiplier]. The rotation of the content does not count
  /// either.
  ///
  /// See also:
  ///
  ///  * [PhotoViewScale.covered], which leaves no part of the view empty.
  const factory PhotoViewScale.contained([double multiplier]) = _ContainedScale;

  /// The smallest scale at which the content leaves no part of the view empty,
  /// times [multiplier].
  ///
  /// This is how [BoxFit.cover] behaves. Unless the content has the same
  /// proportions as the view, a part of it is outside, and the user can drag it
  /// to see the rest.
  ///
  /// For example, this photo can be zoomed until it fills the view, and it goes
  /// back to that if a pinch makes it bigger:
  ///
  /// ```dart
  /// const PhotoView(
  ///   image: AssetImage('assets/pudim.jpg'),
  ///   maxScale: PhotoViewScale.covered(),
  /// )
  /// ```
  ///
  /// By default the [multiplier] is `1.0`. It cannot be negative.
  ///
  /// What [PhotoViewScale.contained] says about a side without a limit, and
  /// about the rotation of the content, is also true here.
  ///
  /// See also:
  ///
  ///  * [PhotoViewScale.contained], which shows the whole content.
  ///  * [PhotoViewScaleState.covering], which a double tap goes to.
  const factory PhotoViewScale.covered([double multiplier]) = _CoveredScale;

  /// The scale for a content of [childSize] shown in a view of [viewportSize].
  ///
  /// Override it to create a scale of your own. The [PhotoView] calls it when
  /// it is laid out, so you do not have to.
  ///
  /// It can use another scale. For example, this one contains big photos, and
  /// shows the small ones at their original size, like [BoxFit.scaleDown]:
  ///
  /// ```dart
  /// class ScaleDown extends PhotoViewScale {
  ///   const ScaleDown();
  ///
  ///   @override
  ///   double resolve({required Size viewportSize, required Size childSize}) {
  ///     final contained = const PhotoViewScale.contained().resolve(
  ///       viewportSize: viewportSize,
  ///       childSize: childSize,
  ///     );
  ///     return math.min(1, contained);
  ///   }
  /// }
  /// ```
  ///
  /// Neither of the sizes is ever empty, but a side of [viewportSize] is
  /// infinite when the parent does not limit it. The result must not be
  /// negative. It also has to be finite, unless it is for [PhotoView.maxScale].
  ///
  /// See also:
  ///
  ///  * [PhotoViewMetrics.viewportSize] and [PhotoViewMetrics.childSize], which
  ///    are these two sizes.
  double resolve({required Size viewportSize, required Size childSize});
}

class _AbsoluteScale extends PhotoViewScale {
  const _AbsoluteScale(this.scale)
      : assert(scale >= 0, 'The scale cannot be negative.');

  final double scale;

  @override
  double resolve({required Size viewportSize, required Size childSize}) {
    return scale;
  }

  @override
  bool operator ==(Object other) {
    return other is _AbsoluteScale && other.scale == scale;
  }

  @override
  int get hashCode => Object.hash(_AbsoluteScale, scale);

  @override
  String toString() => 'PhotoViewScale.absolute($scale)';
}

class _ContainedScale extends PhotoViewScale {
  const _ContainedScale([this.multiplier = 1.0])
      : assert(multiplier >= 0, 'The multiplier cannot be negative.');

  final double multiplier;

  @override
  double resolve({required Size viewportSize, required Size childSize}) {
    return _fit(viewportSize, childSize, math.min) * multiplier;
  }

  @override
  bool operator ==(Object other) {
    return other is _ContainedScale && other.multiplier == multiplier;
  }

  @override
  int get hashCode => Object.hash(_ContainedScale, multiplier);

  @override
  String toString() => 'PhotoViewScale.contained($multiplier)';
}

class _CoveredScale extends PhotoViewScale {
  const _CoveredScale([this.multiplier = 1.0])
      : assert(multiplier >= 0, 'The multiplier cannot be negative.');

  final double multiplier;

  @override
  double resolve({required Size viewportSize, required Size childSize}) {
    return _fit(viewportSize, childSize, math.max) * multiplier;
  }

  @override
  bool operator ==(Object other) {
    return other is _CoveredScale && other.multiplier == multiplier;
  }

  @override
  int get hashCode => Object.hash(_CoveredScale, multiplier);

  @override
  String toString() => 'PhotoViewScale.covered($multiplier)';
}

/// Fits [child] in [viewport]. Sides without a limit do not count.
double _fit(
  Size viewport,
  Size child,
  double Function(double horizontal, double vertical) pick,
) {
  final horizontal = viewport.width / child.width;
  final vertical = viewport.height / child.height;
  return switch ((horizontal.isFinite, vertical.isFinite)) {
    (true, true) => pick(horizontal, vertical),
    (true, false) => horizontal,
    (false, true) => vertical,
    (false, false) => 1.0,
  };
}

/// A [PhotoViewScale] that is multiplied with an operator.
///
/// Use [PhotoViewScale] instead. This one is only here so that the code that
/// already uses it compiles, and it will be removed in the next breaking
/// version. For example, `PhotoViewComputedScale.contained * 0.8` gives the
/// same scale as `PhotoViewScale.contained(0.8)`.
///
/// See also:
///
///  * [PhotoViewScale.contained] and [PhotoViewScale.covered], which take the
///    multiplier as a parameter.
// Deprecated in the same version that replaces it.
// ignore: remove_deprecations_in_breaking_versions
@Deprecated(
  'Use PhotoViewScale.contained(0.8) instead of '
  'PhotoViewComputedScale.contained * 0.8. '
  'It will be removed in the next breaking version.',
)
@immutable
final class PhotoViewComputedScale extends PhotoViewScale {
  // The constructor is private, so it does not need the annotation.
  // ignore: deprecated_consistency
  const PhotoViewComputedScale._(this._scale, [this.multiplier = 1.0]);

  /// Use [PhotoViewScale.contained] instead.
  static const contained = PhotoViewComputedScale._(PhotoViewScale.contained());

  /// Use [PhotoViewScale.covered] instead.
  static const covered = PhotoViewComputedScale._(PhotoViewScale.covered());

  final PhotoViewScale _scale;

  /// What the contained or the covered scale is multiplied by.
  final double multiplier;

  /// This scale, [multiplier] times as big.
  PhotoViewComputedScale operator *(double multiplier) {
    return PhotoViewComputedScale._(_scale, this.multiplier * multiplier);
  }

  /// This scale, [divider] times smaller.
  PhotoViewComputedScale operator /(double divider) {
    return PhotoViewComputedScale._(_scale, multiplier / divider);
  }

  @override
  double resolve({required Size viewportSize, required Size childSize}) {
    return multiplier *
        _scale.resolve(viewportSize: viewportSize, childSize: childSize);
  }

  @override
  bool operator ==(Object other) {
    return other is PhotoViewComputedScale &&
        other._scale == _scale &&
        other.multiplier == multiplier;
  }

  @override
  int get hashCode => Object.hash(_scale, multiplier);

  @override
  String toString() => 'PhotoViewComputedScale($_scale * $multiplier)';
}

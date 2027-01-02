/// @docImport 'package:photo_view/src/controller/photo_view_controller.dart';
/// @docImport 'package:photo_view/src/notifications/photo_view_callbacks.dart';
/// @docImport 'package:photo_view/src/notifications/photo_view_notification.dart';
/// @docImport 'package:photo_view/src/photo_view.dart';
/// @docImport 'package:photo_view/src/scale/photo_view_scale.dart';
library;

import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:photo_view/src/controller/photo_view_geometry.dart';
import 'package:photo_view/src/scale/photo_view_scale_state.dart';

/// How a [PhotoView] shows its content at one moment.
///
/// You can read it from [PhotoViewController.value] or, if you do not have a
/// controller, from [PhotoViewNotification.metrics]. For example, this one
/// tells where the photo is on every movement:
///
/// ```dart
/// PhotoViewCallbacks(
///   onTransformChanged: (notification) {
///     final metrics = notification.metrics;
///     debugPrint('Scale: ${metrics.scale}, position: ${metrics.position}');
///   },
///   child: PhotoView(image: image),
/// )
/// ```
///
/// It is immutable, so every movement creates another one. To move the content,
/// use a [PhotoViewController].
///
/// ## Scale, position and rotation
///
/// These three say where the content is:
///
///  * [scale] is how big it is. At `1.0` it has its original size, which is the
///    [childSize]. At `2.0` it is twice as wide and twice as tall.
///  * [position] is how far it is from its resting place, in logical pixels. By
///    default that place is the center of the view. For example, at
///    `Offset(10, 0)` the content is 10 logical pixels further to the right.
///  * [rotation] is how much it is turned clockwise, in radians. For example,
///    `math.pi / 2` is a quarter of a turn.
///
/// The scale and the rotation are applied around the [alignment] point of the
/// content, which by default is its center. Then the content is moved by the
/// [position].
///
/// ## The points of the content
///
/// You can also find out which point of the content is under a finger, or where
/// one of its points is on the screen. Three coordinate systems are involved:
///
///  * Global coordinates, of the screen.
///  * Local coordinates, whose origin is the top left corner of the
///    [PhotoView]. For example, a tap has its
///    [PhotoViewPointerNotification.localPosition] in them, and the focal point
///    of [PhotoViewController.jumpTo] is in them too.
///  * Child coordinates, whose origin is the top left corner of the content, in
///    the units of [childSize]. For an image, they say which pixel it is, or
///    which group of them if its provider has a scale. A point of the content
///    keeps them when the content moves.
///
/// [localToChild] and [childToLocal] convert the last two into each other. For
/// example, this finds the point of the photo that is in the middle of the
/// view, and where the top left corner of the photo is:
///
/// ```dart
/// final middle = metrics.localToChild(metrics.boxSize.center(Offset.zero));
/// final corner = metrics.childToLocal(Offset.zero);
/// ```
///
/// To convert global coordinates into local ones, use the
/// [RenderBox.globalToLocal] of the [PhotoView].
///
/// ## The limits of the scale
///
/// [minScale], [initialScale] and [maxScale] are numbers, while the parameters
/// of the [PhotoView] with the same names are a [PhotoViewScale], which can
/// depend on the sizes. For example, this slider zooms the photo as far as it
/// is allowed to go. It needs a [PhotoView.maxScale], because without one there
/// is no limit:
///
/// ```dart
/// ValueListenableBuilder(
///   valueListenable: controller,
///   builder: (context, metrics, child) {
///     // The image is still loading.
///     if (metrics == null) return const SizedBox();
///     final PhotoViewMetrics(:scale, :minScale, :maxScale) = metrics;
///     return Slider(
///       min: minScale,
///       max: maxScale,
///       // The fingers can go past the limits.
///       value: scale.clamp(minScale, maxScale),
///       onChanged: (scale) => controller.jumpTo(scale: scale),
///     );
///   },
/// )
/// ```
///
/// See also:
///
///  * [PhotoViewController], which has the current metrics and can change them.
///  * [PhotoViewNotification], which has the metrics of the moment in which
///    something happened.
///  * [ScrollMetrics], the same idea for a scrollable widget.
@immutable
class PhotoViewMetrics {
  /// Creates the metrics of a [PhotoView].
  ///
  /// Your app gets these from a [PhotoView], so you only need to create one in
  /// tests. For example, this is a photo of 400x300 that fills the width of a
  /// phone and is not zoomed:
  ///
  /// ```dart
  /// const metrics = PhotoViewMetrics(
  ///   position: Offset.zero,
  ///   scale: 1,
  ///   rotation: 0,
  ///   scaleState: PhotoViewScaleState.initial,
  ///   initialScale: 1,
  ///   minScale: 0.5,
  ///   maxScale: 4,
  ///   childSize: Size(400, 300),
  ///   viewportSize: Size(400, 800),
  /// );
  /// ```
  ///
  /// If you leave [boxSize] out, it is the same as [viewportSize].
  ///
  /// See also:
  ///
  ///  * [copyWith], to create one that is only a bit different.
  ///  * [PhotoViewController.value], where the real ones come from.
  const PhotoViewMetrics({
    required this.position,
    required this.scale,
    required this.rotation,
    required this.scaleState,
    required this.initialScale,
    required this.minScale,
    required this.maxScale,
    required this.childSize,
    required this.viewportSize,
    this.alignment = Alignment.center,
    Size? boxSize,
  }) : boxSize = boxSize ?? viewportSize;

  /// How far the content is from its resting place, in logical pixels.
  ///
  /// At [Offset.zero], the [alignment] point of the content is on the
  /// [alignment] point of the view. By default that means that the content is
  /// centered.
  ///
  /// Positive values move the content to the right and down, which shows more
  /// of its left side and of its top. For example, at `Offset(40, 0)` the
  /// content is 40 logical pixels further to the right. It is the same distance
  /// on the screen at any [scale].
  ///
  /// See also:
  ///
  ///  * [PhotoViewController.jumpTo], to change it.
  ///  * [localToChild], to know which part of the content is on the screen.
  final Offset position;

  /// How many logical pixels one unit of the [childSize] takes.
  ///
  /// At `1.0` the content has its original size, and at `2.0` it is twice as
  /// big. For example, this is the size of the content on the screen, before it
  /// is rotated:
  ///
  /// ```dart
  /// final size = metrics.childSize * metrics.scale;
  /// ```
  ///
  /// To know how much the user has zoomed, compare it to [initialScale],
  /// because most photos do not start at `1.0`. For example, this is `200%` for
  /// a photo that is twice as big as at the start:
  ///
  /// ```dart
  /// final zoom = metrics.scale / metrics.initialScale;
  /// final label = '${(zoom * 100).round()}%';
  /// ```
  ///
  /// See also:
  ///
  ///  * [isZoomedIn], if you only need to know whether it is bigger.
  ///  * [PhotoViewController.jumpTo], to change it.
  final double scale;

  /// The clockwise rotation, in radians.
  ///
  /// For example, at `math.pi / 2` the content has a quarter of a turn, and
  /// what was at its top is at the right.
  ///
  /// Use it to turn a widget together with the content. For example, this arrow
  /// always points to the top of a map:
  ///
  /// ```dart
  /// Transform.rotate(angle: metrics.rotation, child: const Icon(Icons.north))
  /// ```
  ///
  /// It can be more than a full turn. The fingers only change it if
  /// [PhotoView.rotateEnabled] is `true`.
  ///
  /// See also:
  ///
  ///  * [PhotoViewController.initialRotation], the rotation that the content
  ///    starts at.
  final double rotation;

  /// Where the [scale] comes from.
  ///
  /// It says whether the content is at one of the scales that a double tap goes
  /// to, or at one that was picked by the fingers or by a controller.
  ///
  /// During an animation, it is already the state that the content is going to.
  ///
  /// See also:
  ///
  ///  * [PhotoViewScaleState], which explains each of the states.
  ///  * [PhotoViewCallbacks.onScaleStateChanged], to know when it changes.
  final PhotoViewScaleState scaleState;

  /// What [PhotoView.initialScale] is for these sizes, between [minScale] and
  /// [maxScale].
  ///
  /// A photo at this scale is not zoomed. For example, this zooms to three
  /// times the size that the photo has at the start, whatever that is:
  ///
  /// ```dart
  /// controller.animateTo(scale: metrics.initialScale * 3);
  /// ```
  final double initialScale;

  /// What [PhotoView.minScale] is for these sizes.
  ///
  /// By default it is zero, because a [PhotoView] has no limits unless you set
  /// them.
  ///
  /// The [scale] can be smaller while the fingers are pinching, unless
  /// [PhotoView.strictScale] is `true`, or after a call to
  /// [PhotoViewController.jumpTo] or [PhotoViewController.animateTo].
  final double minScale;

  /// What [PhotoView.maxScale] is for these sizes, never below [minScale].
  ///
  /// By default it is [double.infinity], because a [PhotoView] has no limits
  /// unless you set them.
  ///
  /// The [scale] can be bigger while the fingers are pinching, unless
  /// [PhotoView.strictScale] is `true`, or after a call to
  /// [PhotoViewController.jumpTo] or [PhotoViewController.animateTo]. The docs
  /// of [PhotoViewController.jumpTo] have a sample that stays within the
  /// limits.
  final double maxScale;

  /// The original size of the content, before it is scaled.
  ///
  /// It is the size of the image or, for a [PhotoView.customChild], the one
  /// that the child is laid out with, see [PhotoView.childSize]. It does not
  /// change when the content is zoomed.
  ///
  /// The size of an image is its pixels divided by the scale of its provider,
  /// the same as in an [Image]. For example, an asset in a `3.0x` folder has
  /// three pixels for each unit.
  final Size childSize;

  /// The size that the content is fitted in.
  ///
  /// The content cannot be dragged out of it, unless [PhotoView.unboundedPan]
  /// is `true`.
  ///
  /// By default it is all the space that the [PhotoView] has, see
  /// [PhotoView.viewportSize]. The scales of a [PhotoViewScale] are computed
  /// for this size.
  ///
  /// A side is infinite when the parent of the [PhotoView] does not limit it.
  final Size viewportSize;

  /// The size of the [PhotoView] itself.
  ///
  /// It is the same as [viewportSize], unless [PhotoView.viewportSize] or
  /// [PhotoView.shrinkWrap] are used, or the parent does not limit a side.
  ///
  /// Use this one, and not [viewportSize], for anything in local coordinates.
  /// For example, `metrics.boxSize.center(Offset.zero)` is the point in the
  /// middle of the view.
  final Size boxSize;

  /// Whether the content is bigger than it was initially.
  ///
  /// During an animation, this is about the scale that the content is going to.
  ///
  /// Useful to change what is around a photo while it is zoomed. For example,
  /// this button zooms in, or goes back if the photo is already zoomed:
  ///
  /// ```dart
  /// ValueListenableBuilder(
  ///   valueListenable: controller,
  ///   builder: (context, metrics, child) {
  ///     // The image is still loading.
  ///     if (metrics == null) return const SizedBox();
  ///     return IconButton(
  ///       icon: Icon(metrics.isZoomedIn ? Icons.zoom_out : Icons.zoom_in),
  ///       onPressed: () => metrics.isZoomedIn
  ///           ? controller.animateToScaleState(PhotoViewScaleState.initial)
  ///           : controller.animateTo(scale: metrics.initialScale * 2),
  ///     );
  ///   },
  /// )
  /// ```
  ///
  /// See also:
  ///
  ///  * [scaleState], which tells more about the scale.
  ///  * [PhotoViewCallbacks.onScaleStateChanged], for a sample with an app bar
  ///    that goes away while the photo is zoomed.
  ///  * [PhotoViewCallbacks.onTransformChanged], which is also called when a
  ///    photo appears that was already zoomed, such as a page of a gallery that
  ///    comes back.
  bool get isZoomedIn => switch (scaleState) {
        PhotoViewScaleState.zoomedIn => true,
        PhotoViewScaleState.initial || PhotoViewScaleState.zoomedOut => false,
        PhotoViewScaleState.covering ||
        PhotoViewScaleState.originalSize =>
          scaleFor(scaleState) > initialScale,
      };

  /// What [PhotoView.alignment] is for the current [Directionality].
  ///
  /// By default it is [Alignment.center]. It is the point where the content
  /// rests, and that it is scaled and rotated around while nothing else, such
  /// as the fingers, says otherwise.
  final Alignment alignment;

  /// The point of the content that is at [localPosition].
  ///
  /// Use it to know what the user is pointing at. For example, this tells which
  /// pixel of a photo is under the mouse:
  ///
  /// ```dart
  /// MouseRegion(
  ///   onHover: (event) {
  ///     final metrics = controller.value;
  ///     if (metrics == null) return; // The image is still loading.
  ///     final pixel = metrics.localToChild(event.localPosition);
  ///     if (metrics.childSize.contains(pixel)) debugPrint('$pixel');
  ///   },
  ///   child: PhotoView(image: image, controller: controller),
  /// )
  /// ```
  ///
  /// The result is outside of [childSize] when [localPosition] is not on the
  /// content.
  ///
  /// It can also tell which part of the content is on the screen. For example,
  /// for a photo that is not rotated:
  ///
  /// ```dart
  /// final visiblePart = Rect.fromPoints(
  ///   metrics.localToChild(Offset.zero),
  ///   metrics.localToChild(metrics.boxSize.bottomRight(Offset.zero)),
  /// ).intersect(Offset.zero & metrics.childSize);
  /// ```
  ///
  /// See also:
  ///
  ///  * [childToLocal], which does the opposite.
  ///  * [PhotoViewPointerNotification.childPosition], which has the result of
  ///    this for a tap or a double tap.
  Offset localToChild(Offset localPosition) {
    final arm = localPosition - alignment.alongSize(boxSize) - position;
    final scale = this.scale == 0 ? double.minPositive : this.scale;
    return arm.rotated(-rotation) / scale + alignment.alongSize(childSize);
  }

  /// Where [childPosition], a point of the content, is in the view.
  ///
  /// Use it to put a widget on a point of the content. The widget follows that
  /// point, but it does not get bigger when the content is zoomed. For example,
  /// this pin stays at its place of a map:
  ///
  /// ```dart
  /// Stack(
  ///   children: [
  ///     PhotoView(image: map, controller: controller),
  ///     ValueListenableBuilder(
  ///       valueListenable: controller,
  ///       builder: (context, metrics, child) {
  ///         // The image is still loading.
  ///         if (metrics == null) return const SizedBox();
  ///         final pin = metrics.childToLocal(const Offset(1200, 800));
  ///         return Positioned(
  ///           left: pin.dx,
  ///           top: pin.dy,
  ///           // Puts the tip of the pin there, instead of its corner.
  ///           child: const FractionalTranslation(
  ///             translation: Offset(-0.5, -1),
  ///             child: Icon(Icons.location_pin),
  ///           ),
  ///         );
  ///       },
  ///     ),
  ///   ],
  /// )
  /// ```
  ///
  /// The result is outside of the view when that point is not visible.
  ///
  /// See also:
  ///
  ///  * [localToChild], which does the opposite.
  ///  * [PhotoView.customChild], for widgets that are zoomed together with the
  ///    rest of the content.
  Offset childToLocal(Offset childPosition) {
    final arm = childPosition - alignment.alongSize(childSize);
    return alignment.alongSize(boxSize) +
        position +
        (arm * scale).rotated(rotation);
  }

  /// Creates a copy with some of the values replaced.
  ///
  /// This does not move anything on the screen. Useful to compute how the
  /// content would be somewhere else. For example, this is where a point of the
  /// photo would be if the photo was twice as big:
  ///
  /// ```dart
  /// final next = metrics.copyWith(scale: metrics.scale * 2);
  /// final position = next.childToLocal(const Offset(120, 80));
  /// ```
  ///
  /// **Note:** No limits are applied, and the other values stay as they are.
  /// For example, another [scale] does not change the [scaleState].
  ///
  /// See also:
  ///
  ///  * [PhotoViewController.jumpTo], which moves the content of a [PhotoView].
  PhotoViewMetrics copyWith({
    Offset? position,
    double? scale,
    double? rotation,
    PhotoViewScaleState? scaleState,
    double? initialScale,
    double? minScale,
    double? maxScale,
    Size? childSize,
    Size? viewportSize,
    Size? boxSize,
    Alignment? alignment,
  }) {
    return PhotoViewMetrics(
      position: position ?? this.position,
      scale: scale ?? this.scale,
      rotation: rotation ?? this.rotation,
      scaleState: scaleState ?? this.scaleState,
      initialScale: initialScale ?? this.initialScale,
      minScale: minScale ?? this.minScale,
      maxScale: maxScale ?? this.maxScale,
      childSize: childSize ?? this.childSize,
      viewportSize: viewportSize ?? this.viewportSize,
      boxSize: boxSize ?? this.boxSize,
      alignment: alignment ?? this.alignment,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is PhotoViewMetrics &&
        other.position == position &&
        other.scale == scale &&
        other.rotation == rotation &&
        other.scaleState == scaleState &&
        other.initialScale == initialScale &&
        other.minScale == minScale &&
        other.maxScale == maxScale &&
        other.childSize == childSize &&
        other.viewportSize == viewportSize &&
        other.boxSize == boxSize &&
        other.alignment == alignment;
  }

  @override
  int get hashCode => Object.hash(
        position,
        scale,
        rotation,
        scaleState,
        initialScale,
        minScale,
        maxScale,
        childSize,
        viewportSize,
        boxSize,
        alignment,
      );

  @override
  String toString() {
    return 'PhotoViewMetrics('
        'position: $position, '
        'scale: $scale, '
        'rotation: $rotation, '
        'scaleState: ${scaleState.name}, '
        'initialScale: $initialScale, '
        'minScale: $minScale, '
        'maxScale: $maxScale, '
        'childSize: $childSize, '
        'viewportSize: $viewportSize, '
        'boxSize: $boxSize, '
        'alignment: $alignment)';
  }
}

/// Turns vectors.
extension RotatedOffset on Offset {
  /// This vector, turned clockwise by [radians] around the origin.
  Offset rotated(double radians) {
    // Keeps the common case free of rounding errors.
    if (radians == 0) return this;
    final sin = math.sin(radians);
    final cos = math.cos(radians);
    return Offset(dx * cos - dy * sin, dx * sin + dy * cos);
  }
}

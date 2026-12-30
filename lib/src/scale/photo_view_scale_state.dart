/// @docImport 'package:flutter/widgets.dart';
/// @docImport 'package:photo_view/src/controller/photo_view_controller.dart';
/// @docImport 'package:photo_view/src/controller/photo_view_metrics.dart';
/// @docImport 'package:photo_view/src/notifications/photo_view_callbacks.dart';
/// @docImport 'package:photo_view/src/photo_view.dart';
/// @docImport 'package:photo_view/src/scale/photo_view_scale.dart';
library;

/// Where the scale of a [PhotoView] comes from.
///
/// You can see it as the step of the double tap cycle in which the [PhotoView]
/// is. There are two kinds of states:
///
///  * [initial], [covering] and [originalSize] are the ones that a double tap
///    goes to. When the view is resized, the scale follows. For example, a
///    photo that covers the view still covers it after the phone is turned.
///  * [zoomedIn] and [zoomedOut] mean that the scale was picked by the user,
///    with the fingers or with the wheel of a mouse, or by a
///    [PhotoViewController], so it stays as it is.
///
/// You can read the current one from [PhotoViewMetrics.scaleState]. For
/// example, this text says what a double tap did:
///
/// ```dart
/// ValueListenableBuilder(
///   valueListenable: controller,
///   builder: (context, metrics, child) {
///     return Text(switch (metrics?.scaleState) {
///       PhotoViewScaleState.initial => 'The whole photo',
///       PhotoViewScaleState.covering => 'No empty space',
///       PhotoViewScaleState.originalSize => 'Original size',
///       _ => '',
///     });
///   },
/// )
/// ```
///
/// To go to one of the first three from your own code, use
/// [PhotoViewController.animateToScaleState]. For example, this one shows the
/// photo at its original size:
///
/// ```dart
/// controller.animateToScaleState(PhotoViewScaleState.originalSize);
/// ```
///
/// See also:
///
///  * [PhotoViewCallbacks.onScaleStateChanged], to know when it changes.
///  * [PhotoView.scaleStateCycle], which chooses the state that comes after a
///    double tap.
///  * [PhotoViewMetrics.isZoomedIn], to know whether the content is bigger than
///    it was initially, whatever the state is.
///  * [PhotoViewScale], which says how big the content is.
enum PhotoViewScaleState {
  /// At [PhotoView.initialScale].
  ///
  /// This is where every [PhotoView] starts, unless its [PhotoViewController]
  /// says something else.
  initial,

  /// Leaves no part of the view empty, unless [PhotoView.maxScale] does not
  /// allow it.
  ///
  /// It has the scale of [PhotoViewScale.covered].
  covering,

  /// At the original size of the content, or at the closest one if
  /// [PhotoView.minScale] or [PhotoView.maxScale] do not allow it.
  ///
  /// It has a scale of `1.0`. For an image, that is the size that it has in an
  /// [Image].
  originalSize,

  /// Bigger than [PhotoView.initialScale], by a gesture or by a controller.
  ///
  /// A photo that a double tap made bigger also gets this state when the
  /// fingers drag it, because then it stays the way they leave it.
  zoomedIn,

  /// Smaller than [PhotoView.initialScale], by a gesture or by a controller.
  zoomedOut;

  /// Whether the scale was picked by a gesture or by a controller, which is the
  /// case for [zoomedIn] and [zoomedOut].
  ///
  /// These two have no scale of their own, so they cannot be used with
  /// [PhotoViewController.animateToScaleState].
  ///
  /// **Note:** This is not the same as being bigger than at the start. For
  /// example, it is also `true` for a photo that was pinched until it is very
  /// small. To know whether it is bigger, use [PhotoViewMetrics.isZoomedIn].
  bool get isZooming => switch (this) {
        zoomedIn || zoomedOut => true,
        initial || covering || originalSize => false,
      };
}

/// Picks the scale state that a double tap goes to from the [current] one.
///
/// You can create your own and pass it to [PhotoView.scaleStateCycle]. For
/// example, this one goes to the original size before it covers the view:
///
/// ```dart
/// PhotoViewScaleState originalSizeFirst(PhotoViewScaleState current) {
///   return switch (current) {
///     PhotoViewScaleState.initial => PhotoViewScaleState.originalSize,
///     PhotoViewScaleState.originalSize => PhotoViewScaleState.covering,
///     _ => PhotoViewScaleState.initial,
///   };
/// }
/// ```
///
/// Sample using that cycle:
///
/// ```dart
/// const PhotoView(
///   image: AssetImage('assets/pudim.jpg'),
///   scaleStateCycle: originalSizeFirst,
/// )
/// ```
///
/// If the state that it returns looks the same as the current one, the
/// [PhotoView] calls it again with that state, to find one that makes a
/// difference. For example, a photo with the same proportions as the view
/// covers it from the start, so the default cycle goes on to the next state.
///
/// [PhotoViewScaleState.zoomedIn] and [PhotoViewScaleState.zoomedOut] have no
/// scale of their own, so a double tap does nothing if it returns one of them.
///
/// See also:
///
///  * [PhotoView.scaleStateCycle], the parameter that takes it.
///  * [defaultScaleStateCycle], the default one.
///  * [PhotoView.doubleTapEnabled], to turn the double tap off.
///  * [PhotoViewCallbacks.onDoubleTap], to do something else with a double tap,
///    such as a zoom at the point that was tapped.
typedef PhotoViewScaleStateCycle = PhotoViewScaleState Function(
  PhotoViewScaleState current,
);

/// Goes from [PhotoViewScaleState.initial] to [PhotoViewScaleState.covering],
/// to [PhotoViewScaleState.originalSize] and back.
///
/// If a gesture or a controller changed the scale, it goes to
/// [PhotoViewScaleState.initial].
///
/// This is the default [PhotoView.scaleStateCycle]. You can also use it as a
/// part of your own. For example, this one only does something else after a
/// pinch, which is to cover the view:
///
/// ```dart
/// PhotoViewScaleState coverAfterPinch(PhotoViewScaleState current) {
///   return current.isZooming
///       ? PhotoViewScaleState.covering
///       : defaultScaleStateCycle(current);
/// }
/// ```
///
/// See also:
///
///  * [PhotoViewScaleStateCycle], which explains how to create your own.
///  * [PhotoViewScaleState], which explains each of the states.
PhotoViewScaleState defaultScaleStateCycle(PhotoViewScaleState current) {
  return switch (current) {
    PhotoViewScaleState.initial => PhotoViewScaleState.covering,
    PhotoViewScaleState.covering => PhotoViewScaleState.originalSize,
    PhotoViewScaleState.originalSize ||
    PhotoViewScaleState.zoomedIn ||
    PhotoViewScaleState.zoomedOut =>
      PhotoViewScaleState.initial,
  };
}

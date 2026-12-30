/// @docImport 'package:flutter/widgets.dart';
/// @docImport 'package:photo_view/src/controller/photo_view_controller.dart';
/// @docImport 'package:photo_view/src/controller/photo_view_metrics.dart';
/// @docImport 'package:photo_view/src/gallery/photo_view_gallery.dart';
/// @docImport 'package:photo_view/src/gestures/photo_view_gesture_detector_scope.dart';
/// @docImport 'package:photo_view/src/notifications/photo_view_callbacks.dart';
/// @docImport 'package:photo_view/src/notifications/photo_view_notification.dart';
/// @docImport 'package:photo_view/src/photo_view.dart';
/// @docImport 'package:photo_view/src/photo_view_hero_attributes.dart';
/// @docImport 'package:photo_view/src/scale/photo_view_scale.dart';
/// @docImport 'package:photo_view/src/scale/photo_view_scale_state.dart';
///
/// Shows images, and any other widget, that can be zoomed, panned and rotated
/// with gestures.
///
/// To use it, import `package:photo_view/photo_view.dart` and give an image to
/// a [PhotoView]. For example, this is a whole screen with a photo:
///
/// ```dart
/// import 'package:flutter/widgets.dart';
/// import 'package:photo_view/photo_view.dart';
///
/// class PhotoScreen extends StatelessWidget {
///   const PhotoScreen({super.key});
///
///   @override
///   Widget build(BuildContext context) {
///     return const PhotoView(image: AssetImage('assets/pudim.jpg'));
///   }
/// }
/// ```
///
/// The user can pinch or turn the wheel of a mouse to zoom, drag to pan, and
/// double tap to go through a few scales. The docs of [PhotoView] go through
/// all the options, so they are the best place to go from here.
///
/// ## What is in this library
///
/// These are the widgets:
///
///  * [PhotoView] shows one image, or any other widget with
///    [PhotoView.customChild].
///  * [PhotoViewGallery] swipes through several of them.
///  * [PhotoViewCallbacks] tells you what happens to any [PhotoView] below it,
///    for example that it was tapped or zoomed, or that its image loaded.
///  * [PhotoViewGestureDetectorScope] lets a [PhotoView] share its drags with a
///    widget around it, such as a [PageView] or a [Dismissible].
///
/// These are the objects that you use with them:
///
///  * [PhotoViewScale] says how big the content is, which is the image or the
///    other widget, and how big and how small it can get.
///  * [PhotoViewController] moves the content from your own code.
///  * [PhotoViewHeroAttributes] makes the content fly from one screen to
///    another.
///
/// And these tell you how the content is shown:
///
///  * [PhotoViewMetrics] has its position, its scale, its rotation and the
///    sizes.
///  * [PhotoViewScaleState] says where the scale comes from, for example from a
///    double tap or from a pinch.
///  * [PhotoViewNotification] is what every callback receives.
///
/// ## All together
///
/// Sample using a gallery, with limits for the scale and a tap that closes the
/// screen:
///
/// ```dart
/// PhotoViewCallbacks(
///   onTapUp: (notification) => Navigator.pop(context),
///   child: PhotoViewGallery.builder(
///     itemCount: images.length,
///     itemBuilder: (context, index) => PhotoView(
///       image: images[index],
///       minScale: const PhotoViewScale.contained(0.8),
///       maxScale: const PhotoViewScale.covered(2),
///     ),
///   ),
/// )
/// ```
///
/// See also:
///
///  * [The example app](https://github.com/bluefireteam/photo_view/tree/main/example/lib),
///    which has a screen for most of the use cases.
///  * [InteractiveViewer], a widget of Flutter that also pans and zooms its
///    child.
library;

export 'src/controller/photo_view_controller.dart' show PhotoViewController;
export 'src/controller/photo_view_metrics.dart' show PhotoViewMetrics;
export 'src/gallery/photo_view_gallery.dart';
export 'src/gestures/photo_view_gesture_detector_scope.dart'
    show PhotoViewGestureDetectorScope;
export 'src/notifications/photo_view_callbacks.dart';
export 'src/notifications/photo_view_notification.dart';
export 'src/photo_view.dart';
export 'src/photo_view_hero_attributes.dart';
export 'src/scale/photo_view_scale.dart';
export 'src/scale/photo_view_scale_state.dart';

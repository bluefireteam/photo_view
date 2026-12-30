/// @docImport 'package:flutter/material.dart';
/// @docImport 'package:photo_view/src/controller/photo_view_metrics.dart';
/// @docImport 'package:photo_view/src/gallery/photo_view_gallery.dart';
/// @docImport 'package:photo_view/src/notifications/photo_view_callbacks.dart';
library;

import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:photo_view/src/controller/photo_view_controller.dart';
import 'package:photo_view/src/controller/photo_view_geometry.dart';
import 'package:photo_view/src/gestures/photo_view_gesture_detector_scope.dart';
import 'package:photo_view/src/gestures/photo_view_gesture_recognizer.dart';
import 'package:photo_view/src/gestures/photo_view_zoom_signal.dart';
import 'package:photo_view/src/image/photo_view_image.dart';
import 'package:photo_view/src/image/photo_view_image_loader.dart';
import 'package:photo_view/src/notifications/photo_view_interest.dart';
import 'package:photo_view/src/notifications/photo_view_notification.dart';
import 'package:photo_view/src/photo_view_hero_attributes.dart';
import 'package:photo_view/src/scale/photo_view_scale.dart';
import 'package:photo_view/src/scale/photo_view_scale_state.dart';
import 'package:photo_view/src/view/photo_view_background.dart';
import 'package:photo_view/src/view/photo_view_drag.dart';
import 'package:photo_view/src/view/photo_view_placeholders.dart';
import 'package:photo_view/src/view/photo_view_position.dart';
import 'package:photo_view/src/view/photo_view_viewport.dart';

/// Builds what a [PhotoView] shows while its image loads.
///
/// The [loadingProgress] tells how much of the image has arrived. It is null
/// until the first part of the image arrives, and also if the [ImageProvider]
/// does not tell anything about it.
///
/// For example, this one counts the bytes:
///
/// ```dart
/// PhotoView(
///   image: const NetworkImage('https://example.com/pudim.jpg'),
///   loadingBuilder: (context, loadingProgress) {
///     final loaded = loadingProgress?.cumulativeBytesLoaded ?? 0;
///     return Center(child: Text('$loaded bytes so far'));
///   },
/// )
/// ```
///
/// See also:
///
///  * [PhotoView.loadingBuilder], the parameter that takes it.
///  * [ImageChunkEvent.expectedTotalBytes], to know how much is missing.
///  * [ImageLoadingBuilder], the one of an [Image].
typedef PhotoViewLoadingBuilder = Widget Function(
  BuildContext context,
  ImageChunkEvent? loadingProgress,
);

/// Shows an image, or any other widget, that can be zoomed, panned and rotated
/// with gestures.
///
/// Pinch to zoom, drag to pan, and double tap to go through a few scales. The
/// wheel of a mouse zooms too.
///
/// Sample code to show an image:
///
/// ```dart
/// const PhotoView(image: AssetImage('assets/pudim.jpg'))
/// ```
///
/// The [image] is an [ImageProvider], the same as the one of an [Image]. For
/// example, use an [AssetImage] for a file of your app, or a [NetworkImage] for
/// a photo from the internet.
///
/// There are many other options, and none of them is required. Sample using
/// some of them:
///
/// ```dart
/// const PhotoView(
///   image: AssetImage('assets/pudim.jpg'),
///   semanticLabel: 'A pudim on a plate',
///   backgroundDecoration: BoxDecoration(color: Colors.white),
///   gaplessPlayback: true,
///   rotateEnabled: true,
/// )
/// ```
///
/// A [PhotoView] takes all the space it can. It can be a whole screen, or a
/// part of one if you put it in a widget with a size, such as a [SizedBox]. If
/// the parent does not limit one of the sides, that side is as big as the
/// content. This is what happens to the height in a [Column], for example. To
/// make the [PhotoView] only as big as its content, see [shrinkWrap].
///
/// ## Custom child
///
/// You can also show a custom child instead of an image, such as a [Text], a
/// chart or an SVG. Use [PhotoView.customChild] and tell it the size of the
/// child:
///
/// ```dart
/// const PhotoView.customChild(
///   childSize: Size(220, 250),
///   child: Text('Hello there, this is a text'),
/// )
/// ```
///
/// Everything below works in the same way for an image and for a custom child,
/// except for what is about loading an image. That is why these docs call both
/// of them the content, and the view is the [PhotoView] that shows it.
///
/// ## Scales
///
/// The [initialScale], [minScale] and [maxScale] options take a
/// [PhotoViewScale], which can depend on the size of the content and on the
/// size of the view:
///
///  * [PhotoViewScale.contained] shows the whole content, like
///    [BoxFit.contain].
///  * [PhotoViewScale.covered] leaves no part of the view empty, like
///    [BoxFit.cover].
///  * [PhotoViewScale.absolute] does not depend on any size. For example, at
///    `PhotoViewScale.absolute(1)` the content has its original size.
///
/// The first two take a number to multiply them by. Sample using
/// [initialScale], [minScale] and [maxScale]:
///
/// ```dart
/// const PhotoView(
///   image: AssetImage('assets/pudim.jpg'),
///   // The whole photo.
///   initialScale: PhotoViewScale.contained(),
///   // A bit smaller than that.
///   minScale: PhotoViewScale.contained(0.8),
///   // Twice as big as what covers the view.
///   maxScale: PhotoViewScale.covered(2),
/// )
/// ```
///
/// The content starts at [initialScale]. If a pinch takes it beyond [minScale]
/// or [maxScale], it goes back to that limit when the fingers leave. Set
/// [strictScale] to `true` if the pinch should stop there instead.
///
/// **Note:** By default there are no limits, so a pinch can make the content so
/// small that nobody can see it. Most apps want to set a [minScale].
///
/// A double tap goes from the [initialScale] to the scale that covers the view,
/// then to the original size of the content, and then back. You can create your
/// own cycle with [scaleStateCycle].
///
/// ## Gestures
///
/// You can turn each of the gestures on and off:
///
///  * [panEnabled], for the drag that moves the content.
///  * [scaleEnabled], for the pinch that zooms.
///  * [scrollWheelEnabled], for the wheel of a mouse, which zooms at the
///    pointer.
///  * [doubleTapEnabled], for the double tap that zooms.
///  * [rotateEnabled], for the twist of two fingers that rotates. It is the
///    only one that is `false` by default.
///
/// Sample using some of them, for a photo that only answers to pinches and
/// twists:
///
/// ```dart
/// const PhotoView(
///   image: AssetImage('assets/pudim.jpg'),
///   rotateEnabled: true,
///   panEnabled: false,
///   doubleTapEnabled: false,
/// )
/// ```
///
/// ## Loading and errors
///
/// While the [image] loads, there is a small progress indicator. If it cannot
/// be loaded, there is a drawing of a broken image. You can replace them with
/// widgets of your own.
///
/// Sample using [loadingBuilder] and [errorBuilder]:
///
/// ```dart
/// PhotoView(
///   image: const NetworkImage('https://example.com/pudim.jpg'),
///   loadingBuilder: (context, loadingProgress) {
///     final loaded = loadingProgress?.cumulativeBytesLoaded;
///     final total = loadingProgress?.expectedTotalBytes;
///     return Center(
///       child: CircularProgressIndicator(
///         value: loaded == null || total == null ? null : loaded / total,
///       ),
///     );
///   },
///   errorBuilder: (context, error, stackTrace) {
///     return const Center(child: Text('This photo could not be loaded'));
///   },
/// )
/// ```
///
/// The [backgroundDecoration] is behind the default widgets, but not behind
/// yours, so they have to bring their own background.
///
/// The argument [gaplessPlayback] is used to continue showing the old image
/// (`true`), or to show the loading widget (`false`), when the [image] changes.
///
/// ## Hero animations
///
/// To make the content fly from one screen to another, specify [heroAttributes]
/// with the same tag as the [Hero] of the other screen.
///
/// Sample using a hero animation:
///
/// ```dart
/// // screen1
/// Hero(
///   tag: 'someTag',
///   child: Image.asset('assets/pudim.jpg', width: 150),
/// )
///
/// // screen2
/// const PhotoView(
///   image: AssetImage('assets/pudim.jpg'),
///   heroAttributes: PhotoViewHeroAttributes(tag: 'someTag'),
/// )
/// ```
///
/// **Note:** There is no hero until the [image] loads. If `screen2` shows
/// another image than `screen1`, load it before you push the screen, otherwise
/// nothing flies when it opens. [PhotoViewHeroAttributes] has a sample of that.
///
/// ## Callbacks
///
/// To know when the content is tapped, zoomed, loaded and so on, put a
/// [PhotoViewCallbacks] anywhere above the [PhotoView]. For example, a tap on
/// this photo closes its screen:
///
/// ```dart
/// PhotoViewCallbacks(
///   onTapUp: (notification) => Navigator.pop(context),
///   onScaleStateChanged: (notification) {
///     debugPrint('The photo is ${notification.scaleState.name} now');
///   },
///   child: const PhotoView(image: AssetImage('assets/pudim.jpg')),
/// )
/// ```
///
/// Every callback receives a [PhotoViewNotification], which tells how the
/// content is shown and has a controller to move it. For any other gesture,
/// such as a long press, put a [GestureDetector] around the [PhotoView].
///
/// ## Controllers
///
/// A [PhotoViewController], when specified to a [PhotoView], enables the author
/// (you) to listen to every change of the position, the scale and the rotation
/// of the content, and to change them from your own code.
///
/// To use it, pass an instance on [controller]. Since it follows the standard
/// controller pattern found in widgets like [PageView] and [ListView], whoever
/// instantiates it should call [PhotoViewController.dispose] afterwards. Use
/// one controller for each [PhotoView].
///
/// Sample using a [controller], with a text that shows the scale and a button
/// that changes it:
///
/// ```dart
/// class ExampleWidget extends StatefulWidget {
///   const ExampleWidget({super.key});
///
///   @override
///   State<ExampleWidget> createState() => _ExampleWidgetState();
/// }
///
/// class _ExampleWidgetState extends State<ExampleWidget> {
///   late final PhotoViewController controller;
///
///   @override
///   void initState() {
///     super.initState();
///     controller = PhotoViewController();
///   }
///
///   @override
///   void dispose() {
///     controller.dispose();
///     super.dispose();
///   }
///
///   void goToOriginalSize() {
///     controller.animateToScaleState(PhotoViewScaleState.originalSize);
///   }
///
///   @override
///   Widget build(BuildContext context) {
///     return Column(
///       children: [
///         Expanded(
///           child: PhotoView(
///             image: const AssetImage('assets/pudim.jpg'),
///             controller: controller,
///           ),
///         ),
///         ValueListenableBuilder(
///           valueListenable: controller,
///           builder: (context, metrics, child) {
///             // It is null until the image loads.
///             return Text('Scale applied: ${metrics?.scale}');
///           },
///         ),
///         TextButton(
///           onPressed: goToOriginalSize,
///           child: const Text('Go to original size'),
///         ),
///       ],
///     );
///   }
/// }
/// ```
///
/// ## Galleries
///
/// To let the user swipe through several photos, put them in a
/// [PhotoViewGallery].
///
/// Sample using a gallery:
///
/// ```dart
/// PhotoViewGallery.builder(
///   itemCount: images.length,
///   itemBuilder: (context, index) => PhotoView(image: images[index]),
/// )
/// ```
///
/// ## Inside of other gesture widgets
///
/// When you place a [PhotoView] inside of something that the user drags, such
/// as a [PageView], a [Dismissible] or a bottom sheet, both of them want the
/// same drags. Put a [PhotoViewGestureDetectorScope] around the [PhotoView],
/// with the axis of the widget that is dragged. For example, a swipe up or down
/// closes this screen:
///
/// ```dart
/// Dismissible(
///   key: const ValueKey('pudim'),
///   direction: DismissDirection.vertical,
///   onDismissed: (direction) => Navigator.pop(context),
///   child: const PhotoViewGestureDetectorScope(
///     axis: Axis.vertical,
///     child: PhotoView(image: AssetImage('assets/pudim.jpg')),
///   ),
/// )
/// ```
///
/// While the content can move in the direction of a drag, the [PhotoView] gets
/// it. If the content is already at its edge when the drag starts, the widget
/// around it does.
///
/// **Note:** Without the scope, most of the drags along that axis go to the
/// widget around, even while the content is zoomed. A [PhotoViewGallery]
/// already has a scope for its own axis.
///
/// See also:
///
///  * [PhotoViewScale], to choose how big the content is.
///  * [PhotoViewCallbacks], to know what happens to the content.
///  * [PhotoViewController], to move the content from your own code.
///  * [PhotoViewGallery], to swipe through several photos.
///  * [PhotoViewHeroAttributes], for the options of a hero animation.
///  * [PhotoViewGestureDetectorScope], to put it inside of a widget that is
///    dragged, such as a [PageView] or a [Dismissible].
///  * [Image], the widget of Flutter for an image that does not need gestures.
class PhotoView extends StatefulWidget {
  /// Creates a widget that shows an image that can be zoomed, panned and
  /// rotated.
  ///
  /// To show an image from the network or from an asset bundle, use their
  /// respective image providers, such as [NetworkImage] or [AssetImage]. For
  /// example, this photo comes from the network:
  ///
  /// ```dart
  /// const PhotoView(image: NetworkImage('https://example.com/pudim.jpg'))
  /// ```
  ///
  /// See also:
  ///
  ///  * [PhotoView.customChild], to show something that is not an image.
  ///  * [PhotoViewGallery], to show several images.
  const PhotoView({
    required ImageProvider this.image,
    this.loadingBuilder,
    this.errorBuilder,
    this.semanticLabel,
    this.gaplessPlayback = false,
    this.filterQuality = FilterQuality.medium,
    this.controller,
    this.initialScale = const PhotoViewScale.contained(),
    this.minScale = const PhotoViewScale.absolute(0),
    this.maxScale = const PhotoViewScale.absolute(double.infinity),
    this.strictScale = false,
    this.scaleStateCycle = defaultScaleStateCycle,
    this.panEnabled = true,
    this.scaleEnabled = true,
    this.scrollWheelEnabled = true,
    this.rotateEnabled = false,
    this.doubleTapEnabled = true,
    this.unboundedPan = false,
    this.hitTestBehavior = HitTestBehavior.opaque,
    this.alignment = Alignment.center,
    this.viewportSize,
    this.shrinkWrap = false,
    this.clipBehavior = Clip.hardEdge,
    this.backgroundDecoration = const BoxDecoration(color: Color(0xFF000000)),
    this.heroAttributes,
    this.wantKeepAlive = false,
    super.key,
  })  : child = null,
        childSize = null;

  /// Creates a widget that shows a [child] that can be zoomed, panned and
  /// rotated.
  ///
  /// It does the same as [PhotoView] with a widget that is not an image, such
  /// as a [Text], a chart or an SVG. Instead of an [image], this constructor
  /// receives a [child] and a [childSize].
  ///
  /// The [child] is always laid out with [childSize], and then scaled. Its
  /// gestures work as usual, so there can be buttons in it. For example, this
  /// one answers at once, because there is no double tap to wait for:
  ///
  /// ```dart
  /// PhotoView.customChild(
  ///   childSize: const Size(300, 200),
  ///   doubleTapEnabled: false,
  ///   child: Center(
  ///     child: TextButton(
  ///       onPressed: () => debugPrint('Pressed'),
  ///       child: const Text('Press me'),
  ///     ),
  ///   ),
  /// )
  /// ```
  ///
  /// See also:
  ///
  ///  * [PhotoView.new], to show an image.
  ///  * [InteractiveViewer], a widget of Flutter that also pans and zooms its
  ///    child.
  const PhotoView.customChild({
    required Widget this.child,
    this.childSize,
    this.controller,
    this.initialScale = const PhotoViewScale.contained(),
    this.minScale = const PhotoViewScale.absolute(0),
    this.maxScale = const PhotoViewScale.absolute(double.infinity),
    this.strictScale = false,
    this.scaleStateCycle = defaultScaleStateCycle,
    this.panEnabled = true,
    this.scaleEnabled = true,
    this.scrollWheelEnabled = true,
    this.rotateEnabled = false,
    this.doubleTapEnabled = true,
    this.unboundedPan = false,
    this.hitTestBehavior = HitTestBehavior.opaque,
    this.alignment = Alignment.center,
    this.viewportSize,
    this.shrinkWrap = false,
    this.clipBehavior = Clip.hardEdge,
    this.backgroundDecoration = const BoxDecoration(color: Color(0xFF000000)),
    this.heroAttributes,
    this.wantKeepAlive = false,
    super.key,
  })  : image = null,
        loadingBuilder = null,
        errorBuilder = null,
        semanticLabel = null,
        gaplessPlayback = false,
        filterQuality = FilterQuality.medium;

  /// The image to show.
  ///
  /// It is an [ImageProvider], such as an [AssetImage] or a [NetworkImage]. It
  /// is null for a [PhotoView.customChild].
  ///
  /// When it changes, a zoomed photo stays as it is, within the limits of the
  /// new image: it is as big on the screen, at the same place and with the same
  /// rotation. Useful to replace a photo with a better version of itself. For
  /// example, this one is a small preview until the user zooms in:
  ///
  /// ```dart
  /// PhotoViewCallbacks(
  ///   onScaleStateChanged: (notification) {
  ///     setState(() => isZoomedIn = notification.isZoomedIn);
  ///   },
  ///   child: PhotoView(
  ///     image: isZoomedIn ? original : preview,
  ///     gaplessPlayback: true,
  ///   ),
  /// )
  /// ```
  ///
  /// To show another photo, change the [key] as well, so that it does not start
  /// zoomed. For example, the [image] itself can be the key:
  ///
  /// ```dart
  /// PhotoView(key: ValueKey(image), image: image)
  /// ```
  ///
  /// **Note:** A [controller] remembers how the content was, even if the [key]
  /// changes. For another photo, use another controller or call
  /// [PhotoViewController.reset].
  ///
  /// See also:
  ///
  ///  * [gaplessPlayback], to keep the old image until the new one loads.
  ///  * [precacheImage], to load an image before it is shown.
  final ImageProvider? image;

  /// Builds what is shown while the [image] loads.
  ///
  /// By default it is a small progress indicator on the [backgroundDecoration].
  /// Any other widget has to bring its own background. For example, this text
  /// is on a white one:
  ///
  /// ```dart
  /// PhotoView(
  ///   image: const NetworkImage('https://example.com/pudim.jpg'),
  ///   loadingBuilder: (context, loadingProgress) => const ColoredBox(
  ///     color: Colors.white,
  ///     child: Center(child: Text('Loading')),
  ///   ),
  /// )
  /// ```
  ///
  /// See also:
  ///
  ///  * [PhotoViewLoadingBuilder], to know how much of the image has arrived.
  ///  * [errorBuilder], for an image that cannot be loaded.
  ///  * [PhotoViewCallbacks.onImageLoaded], which is called when it loads.
  final PhotoViewLoadingBuilder? loadingBuilder;

  /// Builds what is shown if the [image] cannot be loaded.
  ///
  /// By default it is a drawing of a broken image on the
  /// [backgroundDecoration]. Any other widget has to bring its own background,
  /// if it needs one. For example, this one is another image, which comes with
  /// the app:
  ///
  /// ```dart
  /// PhotoView(
  ///   image: const NetworkImage('https://example.com/pudim.jpg'),
  ///   errorBuilder: (context, error, stackTrace) {
  ///     return Image.asset('assets/no-connection.jpg');
  ///   },
  /// )
  /// ```
  ///
  /// Without an [errorBuilder], the error is also reported to
  /// [FlutterError.onError] in debug mode, unless there is a
  /// [PhotoViewCallbacks.onImageError].
  ///
  /// See also:
  ///
  ///  * [PhotoViewCallbacks.onImageError], to do something else with the error,
  ///    for example to log it.
  ///  * [Image.errorBuilder], which has the same type.
  final ImageErrorWidgetBuilder? errorBuilder;

  /// A description of the [image] for screen readers.
  ///
  /// It is what TalkBack on Android and VoiceOver on iOS say about the image.
  /// By default there is none. A [child] has to bring its own description, for
  /// example with a [Semantics].
  final String? semanticLabel;

  /// Whether to continue showing the old image, instead of the
  /// [loadingBuilder], when the [image] changes and until the new one loads.
  ///
  /// By default it is set to `false`. Useful to replace a photo with a better
  /// version of itself, as in the sample of [image].
  ///
  /// See also:
  ///
  ///  * [Image.gaplessPlayback], which does the same for an [Image].
  final bool gaplessPlayback;

  /// The quality of the [image] at any scale that is not its original size.
  ///
  /// By default it is [FilterQuality.medium], which is good for photos. With
  /// [FilterQuality.none], the pixels are shown as they are. That is good for
  /// pixel art, for example, but it makes photos look jagged.
  final FilterQuality filterQuality;

  /// The custom child to show instead of an [image].
  ///
  /// It is null unless this is a [PhotoView.customChild].
  final Widget? child;

  /// The size that the [child] has before it is scaled.
  ///
  /// The [PhotoView] uses it to lay out the [child], and to compute its scales.
  /// For example, a child of `Size(200, 100)` takes 400 by 200 logical pixels
  /// at a scale of `2.0`.
  ///
  /// By default it is the [viewportSize]. If there is none, it is the space
  /// that the [PhotoView] has. The [child] fills the view then, so a double tap
  /// has nothing to zoom to, unless [initialScale] is another scale.
  ///
  /// **Note:** The default needs a parent that limits both sides. If there is
  /// no limit for one of them, as for the height in a [Column], specify a size.
  final Size? childSize;

  /// A way to move the content from your own code, and to listen to it.
  ///
  /// Leave this property undefined if you do not need it. The [PhotoView]
  /// creates one for itself then.
  ///
  /// Whoever instantiates it should call [PhotoViewController.dispose]
  /// afterwards. The docs of [PhotoView] have a sample with a whole [State].
  ///
  /// See also:
  ///
  ///  * [PhotoViewController], for all that it can do.
  ///  * [PhotoViewNotification.controller], to move the content in a callback
  ///    without creating a controller.
  final PhotoViewController? controller;

  /// The scale that the content starts at.
  ///
  /// By default it is [PhotoViewScale.contained], which shows the whole
  /// content. A double tap goes back to it. It is kept between [minScale] and
  /// [maxScale].
  ///
  /// For example, this photo covers the whole view from the start:
  ///
  /// ```dart
  /// const PhotoView(
  ///   image: AssetImage('assets/pudim.jpg'),
  ///   initialScale: PhotoViewScale.covered(),
  /// )
  /// ```
  ///
  /// See also:
  ///
  ///  * [PhotoViewController.initialPosition] and
  ///    [PhotoViewController.initialRotation], for the rest of how the content
  ///    starts.
  ///  * [alignment], to choose which part of the content is shown.
  final PhotoViewScale initialScale;

  /// The smallest scale that the content stays at after a gesture.
  ///
  /// By default there is no limit, and a pinch or the wheel of a mouse can make
  /// the content so small that nobody can see it. For example, this photo is
  /// never left smaller than 80% of what fits in the view, which is good for
  /// most apps:
  ///
  /// ```dart
  /// const PhotoView(
  ///   image: AssetImage('assets/pudim.jpg'),
  ///   minScale: PhotoViewScale.contained(0.8),
  /// )
  /// ```
  ///
  /// See also:
  ///
  ///  * [strictScale], to not let a gesture go past it.
  ///  * [PhotoViewMetrics.minScale], to know it as a number.
  final PhotoViewScale minScale;

  /// The biggest scale that the content stays at after a gesture.
  ///
  /// By default there is no limit. For example, this photo can be twice as big
  /// as what covers the view:
  ///
  /// ```dart
  /// const PhotoView(
  ///   image: AssetImage('assets/pudim.jpg'),
  ///   maxScale: PhotoViewScale.covered(2),
  /// )
  /// ```
  ///
  /// See also:
  ///
  ///  * [strictScale], to not let a gesture go past it.
  ///  * [PhotoViewMetrics.maxScale], to know it as a number.
  final PhotoViewScale maxScale;

  /// Whether a pinch stops at [minScale] and [maxScale], instead of going
  /// further and coming back.
  ///
  /// By default it is set to `false`. Useful when the content should not go
  /// past a limit, not even for a moment. For example, no pinch can make this
  /// photo smaller than the view, so its background never shows:
  ///
  /// ```dart
  /// const PhotoView(
  ///   image: AssetImage('assets/pudim.jpg'),
  ///   minScale: PhotoViewScale.covered(),
  ///   strictScale: true,
  /// )
  /// ```
  final bool strictScale;

  /// Decides what a double tap does.
  ///
  /// It receives the [PhotoViewScaleState] that the content is in, and returns
  /// the one to go to. By default it is [defaultScaleStateCycle], which goes
  /// from the [initialScale] to the scale that covers the view, then to the
  /// original size, and then back. After a pinch, it goes to the
  /// [initialScale].
  ///
  /// You can create your own. For example, this one leaves the original size
  /// out:
  ///
  /// ```dart
  /// PhotoView(
  ///   image: const AssetImage('assets/pudim.jpg'),
  ///   scaleStateCycle: (current) => current == PhotoViewScaleState.initial
  ///       ? PhotoViewScaleState.covering
  ///       : PhotoViewScaleState.initial,
  /// )
  /// ```
  ///
  /// A double tap skips the states that would not change the scale, see
  /// [PhotoViewScaleStateCycle].
  ///
  /// See also:
  ///
  ///  * [doubleTapEnabled], to turn the double tap off.
  ///  * [PhotoViewCallbacks.onDoubleTap], to do something else instead, such as
  ///    to zoom at the finger.
  ///  * [PhotoViewController.animateToScaleState], to go to a state from your
  ///    own code.
  final PhotoViewScaleStateCycle scaleStateCycle;

  /// Whether a drag moves the content.
  ///
  /// By default it is set to `true`. If it is `false`, the drags are for the
  /// widgets around the [PhotoView]. For example, a drag on one of these photos
  /// scrolls the list, and a pinch still zooms:
  ///
  /// ```dart
  /// ListView(
  ///   children: [
  ///     for (final image in images)
  ///       SizedBox(
  ///         height: 300,
  ///         child: PhotoView(image: image, panEnabled: false),
  ///       ),
  ///   ],
  /// )
  /// ```
  ///
  /// See also:
  ///
  ///  * [PhotoViewGestureDetectorScope], to share the drags with the widgets
  ///    around, instead of leaving all of them to those widgets.
  ///  * [unboundedPan], to drag the content without limits.
  final bool panEnabled;

  /// Whether a pinch zooms.
  ///
  /// By default it is set to `true`. If it is `false`, the wheel of a mouse
  /// does not zoom either, whatever [scrollWheelEnabled] says. The double tap
  /// has its own [doubleTapEnabled]. For example, this panorama can only be
  /// panned:
  ///
  /// ```dart
  /// const PhotoView(
  ///   image: AssetImage('assets/panorama.jpg'),
  ///   initialScale: PhotoViewScale.covered(),
  ///   scaleEnabled: false,
  ///   doubleTapEnabled: false,
  /// )
  /// ```
  final bool scaleEnabled;

  /// Whether the wheel of a mouse zooms.
  ///
  /// By default it is set to `true`. What is under the pointer stays there, and
  /// the zoom stops at [minScale] and [maxScale]. For example, the wheel does
  /// nothing on this photo:
  ///
  /// ```dart
  /// const PhotoView(
  ///   image: AssetImage('assets/pudim.jpg'),
  ///   scrollWheelEnabled: false,
  /// )
  /// ```
  ///
  /// ## Within a scroll view
  ///
  /// If the [PhotoView] is in something that the wheel scrolls, such as a
  /// [ListView], a [GridView] or a vertical [PhotoViewGallery], the wheel is
  /// for the scroll view. To zoom there, the user holds the Ctrl or the Cmd key
  /// while turning the wheel. If everything in the scroll view fits on the
  /// screen, there is nothing to scroll, and the wheel zooms.
  ///
  /// With the Shift key, the wheel scrolls sideways and never zooms. For
  /// example, that is how it goes through the pages of a horizontal
  /// [PhotoViewGallery].
  ///
  /// ## In a browser
  ///
  /// A pinch on a trackpad and the wheel together with the Ctrl key are the
  /// same event in a browser. That is why both of them zoom even if this is
  /// `false`, unless [scaleEnabled] is `false` too. Two fingers that scroll on
  /// a trackpad do not zoom, except in Firefox, which does not tell them from a
  /// wheel.
  ///
  /// See also:
  ///
  ///  * [scaleEnabled], for the pinch.
  ///  * [PhotoViewCallbacks.onScaleStateChanged] and
  ///    [PhotoViewCallbacks.onTransformChanged], to know when the wheel zooms.
  final bool scrollWheelEnabled;

  /// Whether a twist of two fingers rotates the content.
  ///
  /// By default it is set to `false`.
  ///
  /// A double tap that zooms also undoes the rotation. If there is no other
  /// scale to go to, it does nothing, and the content stays rotated. This
  /// happens, for example, when [minScale] and [maxScale] are the same.
  ///
  /// See also:
  ///
  ///  * [PhotoViewController.initialRotation], to start with another rotation,
  ///    which is also the one that a double tap goes back to.
  final bool rotateEnabled;

  /// Whether a double tap zooms.
  ///
  /// By default it is set to `true`. While it is, every tap waits a moment to
  /// know that it is not the first of two, including the ones on the [child]. A
  /// [PhotoViewCallbacks.onDoubleTap] makes them wait too, even if this is
  /// `false`.
  ///
  /// Set it to `false` if the taps should not wait, or if a double tap has to
  /// do something else in your app, for example to like the photo.
  ///
  /// See also:
  ///
  ///  * [PhotoViewDoubleTapNotification], for a sample with a double tap that
  ///    does something else.
  ///  * [scaleStateCycle], to choose the scales that a double tap goes to.
  final bool doubleTapEnabled;

  /// Whether the content can be dragged anywhere, even out of sight.
  ///
  /// By default it is set to `false`, so the content stops at its edges, and it
  /// does not move if it is smaller than the view. Useful when you want to drag
  /// a widget without restrictions. For example, this logo can be dragged to
  /// any corner:
  ///
  /// ```dart
  /// const PhotoView.customChild(
  ///   childSize: Size(100, 100),
  ///   initialScale: PhotoViewScale.absolute(1),
  ///   unboundedPan: true,
  ///   child: FlutterLogo(),
  /// )
  /// ```
  final bool unboundedPan;

  /// What happens to the touches next to the content.
  ///
  /// By default it is [HitTestBehavior.opaque], and they are for the
  /// [PhotoView]. With [HitTestBehavior.deferToChild], they are for what is
  /// behind it. For example, a tap next to this photo closes the screen, and a
  /// tap on the photo does not:
  ///
  /// ```dart
  /// Stack(
  ///   fit: StackFit.expand,
  ///   children: [
  ///     GestureDetector(
  ///       behavior: HitTestBehavior.opaque,
  ///       onTap: () => Navigator.pop(context),
  ///     ),
  ///     const PhotoView(
  ///       image: AssetImage('assets/pudim.jpg'),
  ///       hitTestBehavior: HitTestBehavior.deferToChild,
  ///     ),
  ///   ],
  /// )
  /// ```
  ///
  /// See also:
  ///
  ///  * [GestureDetector.behavior], which works in the same way.
  final HitTestBehavior hitTestBehavior;

  /// The resting place of the content, when it is smaller or bigger than the
  /// view.
  ///
  /// By default it is [Alignment.center]. A double tap zooms around this point,
  /// and so does the [controller] if it gets no focal point.
  ///
  /// For example, this long screenshot starts at its top:
  ///
  /// ```dart
  /// const PhotoView(
  ///   image: AssetImage('assets/long-screenshot.jpg'),
  ///   initialScale: PhotoViewScale.covered(),
  ///   alignment: Alignment.topCenter,
  /// )
  /// ```
  ///
  /// See also:
  ///
  ///  * [PhotoViewMetrics.position], which says how far the content is from its
  ///    resting place.
  ///  * [AlignmentDirectional], which follows the direction of the text.
  final AlignmentGeometry alignment;

  /// The size to fit the content in, if it is not the one of the [PhotoView].
  ///
  /// This argument is rarely used. By default it is the size that the
  /// [PhotoView] has. For example, `MediaQuery.sizeOf(context)` fits the
  /// content in the screen, even if the [PhotoView] is only a part of it.
  final Size? viewportSize;

  /// Whether the [PhotoView] is only as big as its content.
  ///
  /// By default it is set to `false`, and the [PhotoView] takes all the space
  /// it can. Useful inside of a [Dialog]. For example, this one is as big as
  /// its photo:
  ///
  /// ```dart
  /// const Dialog(
  ///   child: PhotoView(
  ///     image: AssetImage('assets/pudim.jpg'),
  ///     shrinkWrap: true,
  ///   ),
  /// )
  /// ```
  ///
  /// The size changes when the content is zoomed, up to all the space that
  /// there is.
  final bool shrinkWrap;

  /// Whether to hide the content that is outside of the [PhotoView].
  ///
  /// By default it is [Clip.hardEdge], which hides it. With [Clip.none], a
  /// zoomed photo is also painted outside of the [PhotoView], for example on
  /// the margins around it.
  final Clip clipBehavior;

  /// What to paint behind the content.
  ///
  /// By default it is black. For example, this photo has no background, so what
  /// is behind the [PhotoView] shows:
  ///
  /// ```dart
  /// const PhotoView(
  ///   image: AssetImage('assets/pudim.jpg'),
  ///   backgroundDecoration: BoxDecoration(),
  /// )
  /// ```
  ///
  /// It is also behind the default widgets for an image that loads or fails,
  /// but not behind the ones of [loadingBuilder] and [errorBuilder].
  final Decoration backgroundDecoration;

  /// The attributes of the [Hero] that makes the content fly from one screen to
  /// another.
  ///
  /// Leave this property undefined if you do not want a hero animation.
  ///
  /// See also:
  ///
  ///  * [PhotoViewHeroAttributes], for a sample with a hero for each photo of a
  ///    gallery.
  final PhotoViewHeroAttributes? heroAttributes;

  /// Whether the content stays as it is when it goes out of the screen.
  ///
  /// By default it is set to `false`, so a zoomed photo starts again when it
  /// comes back. Useful for a page of a [PhotoViewGallery] or a [PageView], or
  /// for an item of a [ListView].
  ///
  /// A [controller] is another way to keep it, without keeping the image in
  /// memory.
  ///
  /// See also:
  ///
  ///  * [PhotoViewGallery], for a sample with pages that stay as they are.
  ///  * [AutomaticKeepAliveClientMixin.wantKeepAlive], which it sets.
  final bool wantKeepAlive;

  @override
  State<PhotoView> createState() => _PhotoViewState();
}

class _PhotoViewState extends State<PhotoView>
    with SingleTickerProviderStateMixin, AutomaticKeepAliveClientMixin {
  late final _imageLoader = PhotoViewImageLoader()
    ..onLoaded = _handleImageLoaded
    ..onError = _handleImageError
    ..addListener(_handleImageChange);
  late final PhotoViewPosition _position;

  /// Used when the app does not give any.
  PhotoViewController? _ownController;
  PhotoViewInterest _interest = const PhotoViewInterest();
  Set<Axis> _sharedAxes = const {};
  PhotoViewDrag? _drag;

  /// The [PhotoViewDrag.touches] of the last drag, and what
  /// [PhotoViewPosition.takeovers] was at its end, or null if its fingers had
  /// lost the content.
  ///
  /// If a finger stays after a drag and moves without touching the content
  /// again, it only has it if nothing else took it since then.
  ({int touches, int? takeovers})? _lastDrag;
  late TapDownDetails _secondTap;

  bool get _hasContent =>
      widget.child != null ||
      _imageLoader.info != null && _imageLoader.error == null;

  @override
  bool get wantKeepAlive => widget.wantKeepAlive;

  @override
  void initState() {
    super.initState();
    _position = PhotoViewPosition(
      context: context,
      widget: widget,
      controller: _effectiveController,
      vsync: this,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _interest = PhotoViewInterestScope.of(context);
    _sharedAxes = PhotoViewDragScope.axesOf(context);
    _position.textDirection = Directionality.maybeOf(context);
    _loadImage();
    _imageLoader.isPaused =
        // The replacement of TickerMode.of needs Flutter 3.35.
        // ignore: deprecated_member_use
        !TickerMode.of(context) ||
            (MediaQuery.maybeDisableAnimationsOf(context) ?? false);
  }

  @override
  void didUpdateWidget(PhotoView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) _replaceController();
    _position.widget = widget;
    if (oldWidget.image != widget.image) _loadImage();
    if (oldWidget.errorBuilder != widget.errorBuilder) _updateErrorHandling();
    if ((oldWidget.child == null) != (widget.child == null)) _position.hide();
    if (oldWidget.wantKeepAlive != widget.wantKeepAlive) updateKeepAlive();
    if (!_isMovable) _endDrag();
  }

  @override
  void reassemble() {
    super.reassemble();
    // The image may be another one after a hot reload.
    _loadImage(isReload: true);
  }

  @override
  void deactivate() {
    _position.deactivate();
    super.deactivate();
  }

  @override
  void activate() {
    super.activate();
    _position.activate();
  }

  @override
  void dispose() {
    _imageLoader.dispose();
    _position.dispose();
    _ownController?.dispose();
    super.dispose();
  }

  PhotoViewController get _effectiveController {
    return widget.controller ?? (_ownController ??= PhotoViewController());
  }

  void _replaceController() {
    _forgetDrag();
    _position.rememberDestination();
    final old = _position.controller;
    if (widget.controller == null) {
      // The content stays as it is, or ends where it was going.
      _ownController = old.duplicate(shown: _position.destination);
    }
    _position.controller = _effectiveController;
    if (widget.controller != null) {
      _ownController?.dispose();
      _ownController = null;
    }
  }

  // -------------------------------------------------------------------------
  // Image

  void _loadImage({bool isReload = false}) {
    _updateErrorHandling();
    final image = widget.image;
    if (image == null) return _imageLoader.clear();
    _imageLoader.load(
      image,
      createLocalImageConfiguration(context),
      keepPrevious: widget.gaplessPlayback,
      isReload: isReload,
    );
  }

  void _updateErrorHandling() {
    _imageLoader.areErrorsHandled =
        widget.errorBuilder != null || _interest.imageError;
  }

  void _handleImageChange() {
    final isDisplaying = _position.isDisplaying;
    if (_hasContent) {
      _position.imageSize = _imageLoader.size;
    } else {
      _forgetDrag();
      _position.hide();
    }
    // The next frames of an animated image are up to [PhotoViewImage].
    if (!_hasContent || !isDisplaying) setState(() {});
  }

  void _handleImageLoaded() {
    final image = widget.image!;
    final imageSize = _imageLoader.size!;
    _position.dispatchAfterFrame(
      (metrics) => PhotoViewImageLoadedNotification(
        context: context,
        controller: _position.controller,
        metrics: metrics,
        pageIndex: _position.pageIndex,
        image: image,
        imageSize: imageSize,
      ),
    );
  }

  void _handleImageError() {
    final image = widget.image!;
    final error = _imageLoader.error!;
    final stackTrace = _imageLoader.stackTrace;
    _position.dispatchAfterFrame(
      (metrics) => PhotoViewImageErrorNotification(
        context: context,
        controller: _position.controller,
        pageIndex: _position.pageIndex,
        image: image,
        error: error,
        stackTrace: stackTrace,
      ),
    );
  }

  // -------------------------------------------------------------------------
  // Gestures

  bool get _isMovable {
    return widget.panEnabled || widget.scaleEnabled || widget.rotateEnabled;
  }

  /// Ends the current drag now, without waiting for the fingers to leave.
  ///
  /// What the recognizer tells about the rest of that gesture is ignored.
  void _forgetDrag() {
    final drag = _drag;
    _drag = null;
    _lastDrag = null;
    if (drag == null) return;
    _position
      ..stopDragging(drag.heldPoint)
      ..dispatch(
        (metrics) => PhotoViewScaleEndNotification(
          context: context,
          controller: _position.controller,
          metrics: metrics!,
          pageIndex: _position.pageIndex,
          details: ScaleEndDetails(),
        ),
        metrics: _position.lastMetrics,
      );
  }

  /// Ends the drag of a view whose gestures were turned off.
  void _endDrag() {
    _forgetDrag();
    if (_position.heldPoint == null) return;
    // The callbacks are called after the frame, and may move the content.
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (mounted) _position.goBackToLimits();
    });
  }

  void _handleTapDown(TapDownDetails details) {
    _position.dispatch(
      (metrics) => PhotoViewTapDownNotification(
        context: context,
        controller: _position.controller,
        metrics: metrics,
        pageIndex: _position.pageIndex,
        details: details,
      ),
    );
  }

  void _handleTapUp(TapUpDetails details) {
    _position.dispatch(
      (metrics) => PhotoViewTapUpNotification(
        context: context,
        controller: _position.controller,
        metrics: metrics,
        pageIndex: _position.pageIndex,
        details: details,
      ),
    );
  }

  void _handleTapCancel() {
    _position.dispatch(
      (metrics) => PhotoViewTapCancelNotification(
        context: context,
        controller: _position.controller,
        metrics: metrics,
        pageIndex: _position.pageIndex,
      ),
    );
  }

  void _handleDoubleTap() {
    final details = _secondTap;
    final request = _position.requests;
    _position.dispatch(
      (metrics) => PhotoViewDoubleTapNotification(
        context: context,
        controller: _position.controller,
        metrics: metrics,
        pageIndex: _position.pageIndex,
        details: details,
      ),
    );
    if (!mounted ||
        !widget.doubleTapEnabled ||
        !_position.isDisplaying ||
        request != _position.requests) {
      return;
    }
    if (_position.nextScaleState case final scaleState?) {
      unawaited(_position.animate(_position.controller.wayTo(scaleState)));
    }
  }

  void _handleScaleStart(ScaleStartDetails details, int touches) {
    if (!_position.isDisplaying) return;
    final last = _lastDrag;
    _drag = PhotoViewDrag(
      _position,
      details,
      touches: touches,
      isLost: last != null &&
          touches == last.touches &&
          _position.takeovers != last.takeovers,
    );
  }

  void _handleScaleUpdate(ScaleUpdateDetails details) {
    _drag?.update(details);
  }

  void _handleScaleEnd(ScaleEndDetails details) {
    final drag = _drag;
    if (drag == null) return;
    _drag = null;
    final hasLost = drag.end(details);
    _lastDrag = (
      touches: drag.touches,
      takeovers: hasLost ? null : _position.takeovers,
    );
  }

  void _handlePointerSignal(PointerSignalEvent event) {
    if (!widget.scaleEnabled) return;
    final factor = zoomFactorOf(
      event,
      context: context,
      isWheelEnabled: widget.scrollWheelEnabled,
    );
    if (factor == null || _position.scaleTimes(factor) == null) return;
    // Everything under the pointer gets the event, but only the first one to
    // register reacts to it.
    GestureBinding.instance.pointerSignalResolver.register(event, (_) {
      void zoom() => _position.zoom(factor, focalPoint: event.localPosition);

      // Otherwise, a browser may scroll the page around the app as well.
      event.respond(allowPlatformDefault: false);
      final drag = _drag;
      drag == null ? zoom() : drag.zoomWith(zoom);
    });
  }

  /// Whether a drag is for the content, instead of for something around it.
  bool _movesContent(Offset start, Offset current, double slop) {
    final metrics = _position.metrics;
    final scope = PhotoViewDragScope.boxOf(context);
    if (metrics == null || scope == null || !widget.panEnabled) return false;

    // What is around sees the drag in its own coordinates, and the content in
    // others if one of them is rotated.
    final box = context.findRenderObject()! as RenderBox;
    final from = scope.globalToLocal(start);
    final drag = scope.globalToLocal(current) - from;
    bool isFarEnough(Offset vector) {
      return (scope.localToGlobal(from + vector) - start).distance > slop;
    }

    bool canMove(Offset vector) {
      final to = scope.localToGlobal(from + vector);
      return metrics.canMoveTowards(
        box.globalToLocal(to) - box.globalToLocal(start),
      );
    }

    for (final axis in _sharedAxes) {
      final (along, across) = switch (axis) {
        Axis.horizontal => (Offset(drag.dx, 0), Offset(0, drag.dy)),
        Axis.vertical => (Offset(0, drag.dy), Offset(drag.dx, 0)),
      };
      // A shorter drag can still be a tap, and nothing around accepts it yet.
      if (isFarEnough(along) && canMove(along)) return true;
      // The drag is mostly across the axis, and the content can move that way.
      if (across.distance > along.distance &&
          isFarEnough(across) &&
          canMove(across)) {
        return true;
      }
    }
    return false;
  }

  Map<Type, GestureRecognizerFactory> get _gestures {
    final settings = MediaQuery.maybeGestureSettingsOf(context);
    return {
      if (_interest.tap)
        TapGestureRecognizer:
            GestureRecognizerFactoryWithHandlers<TapGestureRecognizer>(
          () => TapGestureRecognizer(debugOwner: this),
          (recognizer) => recognizer
            ..onTapDown = _handleTapDown
            ..onTapUp = _handleTapUp
            ..onTapCancel = _handleTapCancel
            ..gestureSettings = settings,
        ),
      if (_interest.doubleTap || _hasContent && widget.doubleTapEnabled)
        DoubleTapGestureRecognizer:
            GestureRecognizerFactoryWithHandlers<DoubleTapGestureRecognizer>(
          () => DoubleTapGestureRecognizer(debugOwner: this),
          (recognizer) => recognizer
            ..onDoubleTapDown = ((details) => _secondTap = details)
            ..onDoubleTap = _handleDoubleTap
            ..gestureSettings = settings,
        ),
      if (_hasContent && _isMovable)
        PhotoViewGestureRecognizer:
            GestureRecognizerFactoryWithHandlers<PhotoViewGestureRecognizer>(
          () => PhotoViewGestureRecognizer(debugOwner: this),
          (recognizer) => recognizer
            ..onStart = ((details) {
              _handleScaleStart(details, recognizer.touches);
            })
            ..onUpdate = _handleScaleUpdate
            ..onEnd = _handleScaleEnd
            ..isPanEnabled = widget.panEnabled
            ..isRotationEnabled = widget.rotateEnabled
            ..movesContent = _sharedAxes.isEmpty ? null : _movesContent
            ..gestureSettings = settings,
        ),
    };
  }

  // -------------------------------------------------------------------------
  // Widgets

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return Listener(
      behavior: widget.hitTestBehavior,
      onPointerSignal: _handlePointerSignal,
      child: RawGestureDetector(
        behavior: widget.hitTestBehavior,
        gestures: _gestures,
        child: _hasContent
            ? PhotoViewBackground(
                decoration: widget.backgroundDecoration,
                child: PhotoViewViewport(
                  position: _position,
                  clipBehavior: widget.clipBehavior,
                  child: _buildContent(),
                ),
              )
            : _buildPlaceholder(context),
      ),
    );
  }

  Widget _buildContent() {
    final content = widget.child ??
        PhotoViewImage(
          loader: _imageLoader,
          filterQuality: widget.filterQuality,
          semanticLabel: widget.semanticLabel,
        );
    // Panning paints the content at another place, but it is the same.
    final child = RepaintBoundary(child: content);
    final hero = widget.heroAttributes;
    if (hero == null) return child;
    return Hero(
      tag: hero.tag,
      createRectTween: hero.createRectTween,
      flightShuttleBuilder: hero.flightShuttleBuilder,
      placeholderBuilder: hero.placeholderBuilder,
      transitionOnUserGestures: hero.transitionOnUserGestures,
      child: child,
    );
  }

  Widget _buildPlaceholder(BuildContext context) {
    if (_imageLoader.error case final error?) {
      return widget.errorBuilder?.call(
            context,
            error,
            _imageLoader.stackTrace,
          ) ??
          PhotoViewBackground(
            decoration: widget.backgroundDecoration,
            child: const PhotoViewBrokenImage(),
          );
    }
    final progress = _imageLoader.progress;
    if (widget.loadingBuilder case final builder?) {
      return builder(context, progress);
    }
    return PhotoViewBackground(
      decoration: widget.backgroundDecoration,
      child: PhotoViewLoadingIndicator(
        progress: switch (progress) {
          ImageChunkEvent(:final expectedTotalBytes?)
              when expectedTotalBytes > 0 =>
            progress.cumulativeBytesLoaded / expectedTotalBytes,
          _ => null,
        },
      ),
    );
  }
}

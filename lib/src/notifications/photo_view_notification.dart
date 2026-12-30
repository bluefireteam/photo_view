/// @docImport 'package:photo_view/src/gallery/photo_view_gallery.dart';
/// @docImport 'package:photo_view/src/notifications/photo_view_callbacks.dart';
/// @docImport 'package:photo_view/src/photo_view.dart';
library;

import 'package:flutter/widgets.dart';
import 'package:photo_view/src/controller/photo_view_controller.dart';
import 'package:photo_view/src/controller/photo_view_metrics.dart';
import 'package:photo_view/src/scale/photo_view_scale_state.dart';

/// Something that happened in a [PhotoView].
///
/// Notifications bubble up the widget tree, in the same way as a
/// [ScrollNotification]. Any widget above the [PhotoView] can listen to them,
/// such as the one that holds a whole gallery.
///
/// Most apps want a [PhotoViewCallbacks], which has a callback for each kind of
/// notification. For anything else, you can use the [NotificationListener] of
/// Flutter.
///
/// Sample using a [NotificationListener], which is told about every change of
/// the scale state:
///
/// ```dart
/// NotificationListener<PhotoViewScaleStateNotification>(
///   onNotification: (notification) {
///     debugPrint('${notification.pageIndex}: ${notification.scaleState}');
///     return false;
///   },
///   child: PhotoViewGallery(children: pages),
/// )
/// ```
///
/// It returns `false` to let the notification go on to the widgets further up.
/// If you return `true`, it stops there.
///
/// You can also listen to this class, to handle several kinds in one place.
///
/// Sample using a `switch` to tell them apart:
///
/// ```dart
/// NotificationListener<PhotoViewNotification>(
///   onNotification: (notification) {
///     switch (notification) {
///       case PhotoViewImageLoadedNotification(:final imageSize):
///         debugPrint('Loaded an image of $imageSize');
///       case PhotoViewImageErrorNotification(:final error):
///         debugPrint('Could not load an image: $error');
///     }
///     return false;
///   },
///   child: PhotoView(image: image),
/// )
/// ```
///
/// **Note:** Taps are only sent when a [PhotoViewCallbacks] asks for them, see
/// [PhotoViewTapUpNotification].
///
/// ## What they tell
///
/// These are caused by the fingers:
///
///  * [PhotoViewTapDownNotification], [PhotoViewTapUpNotification] and
///    [PhotoViewTapCancelNotification].
///  * [PhotoViewDoubleTapNotification].
///  * [PhotoViewScaleStartNotification], [PhotoViewScaleUpdateNotification] and
///    [PhotoViewScaleEndNotification], for pans, pinches and twists.
///
/// These can have any cause, for example an animation, a controller or the
/// wheel of a mouse:
///
///  * [PhotoViewScaleStateNotification], when it zooms in or out.
///  * [PhotoViewTransformNotification], on every movement.
///
/// These are about the image:
///
///  * [PhotoViewImageLoadedNotification].
///  * [PhotoViewImageErrorNotification].
///
/// ## When they are sent
///
/// The ones caused by gestures, animations, controllers and the wheel of a
/// mouse are sent right away. A single movement can cause several, always in
/// the same order: the listeners of the controller, the notification of the
/// gesture, the one of the scale state and the one of the transform. Only a
/// [PhotoViewDoubleTapNotification] and a [PhotoViewScaleEndNotification] are
/// sent before the movement that comes after them.
///
/// The ones caused by an image that loads or by a change of size are sent after
/// the frame. So it is always safe to call [State.setState].
///
/// If a callback moves the content, for example with the [controller], that
/// wins over what the [PhotoView] was about to do.
///
/// See also:
///
///  * [PhotoViewCallbacks], which has a callback for each of them, with a
///    sample.
///  * [PhotoViewController], to listen to only one [PhotoView], and to move it.
///  * [Notification], which explains how they go up the widget tree.
abstract class PhotoViewNotification extends Notification {
  /// Allows subclasses to be const.
  ///
  /// See also:
  ///
  ///  * [PhotoViewPointerNotification], the subclass for what happens at one
  ///    point.
  const PhotoViewNotification({
    required this.context,
    required this.controller,
    this.metrics,
    this.pageIndex,
  });

  /// The context of the [PhotoView].
  ///
  /// Useful to find out more about it, for example its place on the screen with
  /// [BuildContext.findRenderObject]. It is the counterpart of
  /// [ScrollNotification.context].
  final BuildContext context;

  /// The controller of the [PhotoView]: [PhotoView.controller] or, if there is
  /// none, one of its own.
  ///
  /// Use it to move the content in a callback. For example, this tap zooms out:
  ///
  /// ```dart
  /// PhotoViewCallbacks(
  ///   onTapUp: (notification) => notification.controller.reset(),
  ///   child: PhotoView(image: image),
  /// )
  /// ```
  ///
  /// **Note:** Do not keep it for later, because a [PhotoView] disposes of the
  /// one that it created. If you need a controller at any other time, create a
  /// [PhotoViewController] of your own.
  final PhotoViewController controller;

  /// How the content was shown when this happened.
  ///
  /// It is null while there is no content: the image is loading, it failed, or
  /// there is no space for it. The notifications about something that moves the
  /// content, such as [PhotoViewScaleStartNotification], always have it.
  final PhotoViewMetrics? metrics;

  /// The index of the [PhotoViewGallery] page that the [PhotoView] is in, or
  /// null outside of a gallery.
  ///
  /// Useful with a [PhotoViewCallbacks] around the gallery, to know which photo
  /// it is about. For example, this one opens the photo that was tapped:
  ///
  /// ```dart
  /// PhotoViewCallbacks(
  ///   onTapUp: (notification) => _open(images[notification.pageIndex!]),
  ///   child: PhotoViewGallery(
  ///     children: [
  ///       for (final image in images) PhotoView(image: image),
  ///     ],
  ///   ),
  /// )
  /// ```
  final int? pageIndex;

  @override
  void debugFillDescription(List<String> description) {
    super.debugFillDescription(description);
    if (pageIndex case final page?) description.add('page: $page');
    if (metrics case final metrics?) description.add('$metrics');
  }
}

/// Something that happened at one point of a [PhotoView].
///
/// It says where the finger is in three ways: on the screen with
/// [globalPosition], in the [PhotoView] with [localPosition], and on the
/// content with [childPosition].
///
/// Useful to do the same for several kinds of notifications. For example, these
/// two callbacks share a method:
///
/// ```dart
/// void _showPoint(PhotoViewPointerNotification notification) {
///   final point = notification.childPosition;
///   setState(() => _label = point == null ? 'Next to it' : '$point');
/// }
///
/// @override
/// Widget build(BuildContext context) {
///   return PhotoViewCallbacks(
///     onTapUp: _showPoint,
///     onDoubleTap: _showPoint,
///     child: PhotoView(image: image),
///   );
/// }
/// ```
///
/// See also:
///
///  * [PhotoViewTapDownNotification], [PhotoViewTapUpNotification] and
///    [PhotoViewDoubleTapNotification], which are of this type.
///  * [PhotoViewMetrics.localToChild], to find the point of the content for any
///    other gesture, for example a long press.
abstract class PhotoViewPointerNotification extends PhotoViewNotification {
  /// Allows subclasses to be const.
  ///
  /// See also:
  ///
  ///  * [PhotoViewNotification], the parent of all the notifications.
  const PhotoViewPointerNotification({
    required super.context,
    required super.controller,
    super.metrics,
    super.pageIndex,
  });

  /// Where it happened, in the coordinates of the screen.
  ///
  /// Useful to place something that is not in the [PhotoView], for example a
  /// menu in an [Overlay].
  Offset get globalPosition;

  /// Where it happened, in the coordinates of the [PhotoView].
  ///
  /// This is what the `focalPoint` of [PhotoViewController.animateTo] needs,
  /// for example to zoom at the finger. [PhotoViewCallbacks.onDoubleTap] has a
  /// sample.
  Offset get localPosition;

  /// Which point of the content is there, in the units of
  /// [PhotoViewMetrics.childSize].
  ///
  /// On an image, that is a pixel, or a group of them if its provider has a
  /// scale. It does not matter how the photo is zoomed, panned or rotated. It
  /// is null when it did not happen on the content.
  ///
  /// Useful to remember a point of a photo. [PhotoViewTapUpNotification] has a
  /// sample. To find out where such a point is in the [PhotoView] later, use
  /// [PhotoViewMetrics.childToLocal].
  Offset? get childPosition {
    final metrics = this.metrics;
    if (metrics == null || metrics.scale == 0) return null;
    final position = metrics.localToChild(localPosition);
    return metrics.childSize.contains(position) ? position : null;
  }

  @override
  void debugFillDescription(List<String> description) {
    super.debugFillDescription(description);
    description.add('localPosition: $localPosition');
  }
}

/// A finger touched a [PhotoView], and it may become a tap.
///
/// It is followed by a [PhotoViewTapUpNotification], by a
/// [PhotoViewTapCancelNotification] or, if it is the first tap of two, by a
/// [PhotoViewDoubleTapNotification].
///
/// For example, this one keeps the place of the finger, to show a circle there:
///
/// ```dart
/// PhotoViewCallbacks(
///   onTapDown: (notification) {
///     setState(() => _circleCenter = notification.localPosition);
///   },
///   child: PhotoView(image: image),
/// )
/// ```
///
/// {@template photo_view.notifications.on_request}
/// **Note:** It is only sent when there is a [PhotoViewCallbacks] above the
/// [PhotoView] that asks for it. A [NotificationListener] alone is not enough,
/// because listening to this gesture takes it from the widgets around the
/// [PhotoView].
/// {@endtemplate}
///
/// See also:
///
///  * [PhotoViewCallbacks.onTapDown], which receives it.
class PhotoViewTapDownNotification extends PhotoViewPointerNotification {
  /// Creates a notification of a finger that touched a [PhotoView].
  ///
  /// {@template photo_view.notifications.constructor}
  /// A [PhotoView] does this for you. You only need it in tests, for example to
  /// call one of your callbacks.
  /// {@endtemplate}
  ///
  /// See also:
  ///
  ///  * [PhotoViewCallbacks.onTapDown], which receives it.
  const PhotoViewTapDownNotification({
    required super.context,
    required super.controller,
    required this.details,
    super.metrics,
    super.pageIndex,
  });

  /// What the gesture detector knows about it, as in
  /// [GestureDetector.onTapDown].
  final TapDownDetails details;

  @override
  Offset get globalPosition => details.globalPosition;

  @override
  Offset get localPosition => details.localPosition;
}

/// A [PhotoView] was tapped.
///
/// If a double tap does something, this waits to know that it is not one.
///
/// For example, this one puts a pin on the point of the photo that was tapped:
///
/// ```dart
/// PhotoViewCallbacks(
///   onTapUp: (notification) {
///     final pin = notification.childPosition;
///     if (pin == null) return; // Next to the photo.
///     setState(() => _pins.add(pin));
///   },
///   child: PhotoView(image: image),
/// )
/// ```
///
/// {@macro photo_view.notifications.on_request}
///
/// See also:
///
///  * [PhotoViewCallbacks.onTapUp], which receives it.
///  * [PhotoView.doubleTapEnabled], to have no double tap to wait for.
class PhotoViewTapUpNotification extends PhotoViewPointerNotification {
  /// Creates a notification of a tap on a [PhotoView].
  ///
  /// {@macro photo_view.notifications.constructor}
  ///
  /// See also:
  ///
  ///  * [PhotoViewCallbacks.onTapUp], which receives it.
  const PhotoViewTapUpNotification({
    required super.context,
    required super.controller,
    required this.details,
    super.metrics,
    super.pageIndex,
  });

  /// What the gesture detector knows about it, as in [GestureDetector.onTapUp].
  final TapUpDetails details;

  @override
  Offset get globalPosition => details.globalPosition;

  @override
  Offset get localPosition => details.localPosition;
}

/// What a [PhotoViewTapDownNotification] told about did not become a tap.
///
/// This happens, for example, when the finger moves, or when it was on a button
/// of a custom child.
///
/// Useful to undo what you did when the finger touched the photo. For example,
/// this one is a bit smaller for as long as it is pressed:
///
/// ```dart
/// PhotoViewCallbacks(
///   onTapDown: (notification) => setState(() => _isPressed = true),
///   onTapUp: (notification) => setState(() => _isPressed = false),
///   onTapCancel: (notification) => setState(() => _isPressed = false),
///   child: AnimatedScale(
///     scale: _isPressed ? 0.95 : 1,
///     duration: const Duration(milliseconds: 100),
///     // Otherwise, a double tap could come after onTapDown.
///     child: PhotoView(image: image, doubleTapEnabled: false),
///   ),
/// )
/// ```
///
/// {@macro photo_view.notifications.on_request}
///
/// See also:
///
///  * [PhotoViewCallbacks.onTapCancel], which receives it.
class PhotoViewTapCancelNotification extends PhotoViewNotification {
  /// Creates a notification of something that is not a tap after all.
  ///
  /// {@macro photo_view.notifications.constructor}
  ///
  /// See also:
  ///
  ///  * [PhotoViewCallbacks.onTapCancel], which receives it.
  const PhotoViewTapCancelNotification({
    required super.context,
    required super.controller,
    super.metrics,
    super.pageIndex,
  });
}

/// A [PhotoView] was tapped twice.
///
/// It is sent before the [PhotoView] zooms. To do something else instead, set
/// [PhotoView.doubleTapEnabled] to `false`, or move the content in the
/// callback.
///
/// For example, a double tap likes a photo of this gallery, and does not zoom:
///
/// ```dart
/// PhotoViewCallbacks(
///   onDoubleTap: (notification) {
///     setState(() => _likedPages.add(notification.pageIndex!));
///   },
///   child: PhotoViewGallery(
///     children: [
///       for (final image in images)
///         PhotoView(image: image, doubleTapEnabled: false),
///     ],
///   ),
/// )
/// ```
///
/// It is always sent when [PhotoView.doubleTapEnabled] is `true` and there is
/// content. Otherwise, it is only sent when there is a [PhotoViewCallbacks]
/// above the [PhotoView] that asks for it.
///
/// See also:
///
///  * [PhotoViewCallbacks.onDoubleTap], which receives it, and has a sample
///    that zooms at the finger.
///  * [PhotoView.scaleStateCycle], to choose the scales that a double tap goes
///    through.
class PhotoViewDoubleTapNotification extends PhotoViewPointerNotification {
  /// Creates a notification of a double tap on a [PhotoView].
  ///
  /// {@macro photo_view.notifications.constructor}
  ///
  /// See also:
  ///
  ///  * [PhotoViewCallbacks.onDoubleTap], which receives it.
  const PhotoViewDoubleTapNotification({
    required super.context,
    required super.controller,
    required this.details,
    super.metrics,
    super.pageIndex,
  });

  /// What the gesture detector knows about the second tap, as in
  /// [GestureDetector.onDoubleTapDown].
  final TapDownDetails details;

  @override
  Offset get globalPosition => details.globalPosition;

  @override
  Offset get localPosition => details.localPosition;
}

/// Something that only happens to a [PhotoView] that is showing its content.
abstract class _DisplayedNotification extends PhotoViewNotification {
  const _DisplayedNotification({
    required super.context,
    required super.controller,
    required PhotoViewMetrics super.metrics,
    super.pageIndex,
  });

  /// How the content was shown when this happened.
  @override
  PhotoViewMetrics get metrics => super.metrics!;
}

/// Some fingers are about to pan, scale or rotate the content.
///
/// Adding or lifting a finger starts another gesture. The
/// [ScaleStartDetails.pointerCount] of the [details] says how many there are.
///
/// For example, this hint goes away once somebody has pinched the photo:
///
/// ```dart
/// PhotoViewCallbacks(
///   onScaleStart: (notification) {
///     // One finger only pans.
///     if (notification.details.pointerCount < 2) return;
///     setState(() => _isHintVisible = false);
///   },
///   child: PhotoView(image: image),
/// )
/// ```
///
/// See also:
///
///  * [PhotoViewCallbacks.onScaleStart], which receives it.
///  * [PhotoViewScaleUpdateNotification] and [PhotoViewScaleEndNotification],
///    which come after it.
///  * [PhotoView.panEnabled], [PhotoView.scaleEnabled] and
///    [PhotoView.rotateEnabled], to choose what the fingers can do.
///  * [PhotoViewScaleStateNotification] and [PhotoViewTransformNotification],
///    which are also sent when the wheel of a mouse zooms.
class PhotoViewScaleStartNotification extends _DisplayedNotification {
  /// Creates a notification of a gesture that starts.
  ///
  /// {@macro photo_view.notifications.constructor}
  ///
  /// See also:
  ///
  ///  * [PhotoViewCallbacks.onScaleStart], which receives it.
  const PhotoViewScaleStartNotification({
    required super.context,
    required super.controller,
    required super.metrics,
    required this.details,
    super.pageIndex,
  });

  /// What the gesture detector knows about it, as in
  /// [GestureDetector.onScaleStart].
  final ScaleStartDetails details;
}

/// Some fingers moved on a [PhotoView].
///
/// It is sent even when the content cannot move any further. To know about all
/// the movements of the content, see [PhotoViewTransformNotification].
///
/// The [details] are about the fingers, and the [PhotoViewNotification.metrics]
/// say how they left the content. For example, this one logs both of them:
///
/// ```dart
/// PhotoViewCallbacks(
///   onScaleUpdate: (notification) {
///     debugPrint('${notification.details.pointerCount} fingers');
///     debugPrint('The scale is ${notification.metrics.scale}');
///   },
///   child: PhotoView(image: image),
/// )
/// ```
///
/// See also:
///
///  * [PhotoViewCallbacks.onScaleUpdate], which receives it.
///  * [PhotoViewScaleStartNotification] and [PhotoViewScaleEndNotification],
///    which come before and after it.
class PhotoViewScaleUpdateNotification extends _DisplayedNotification {
  /// Creates a notification of a gesture that goes on.
  ///
  /// {@macro photo_view.notifications.constructor}
  ///
  /// See also:
  ///
  ///  * [PhotoViewCallbacks.onScaleUpdate], which receives it.
  const PhotoViewScaleUpdateNotification({
    required super.context,
    required super.controller,
    required super.metrics,
    required this.details,
    super.pageIndex,
  });

  /// What the gesture detector knows about it, as in
  /// [GestureDetector.onScaleUpdate].
  final ScaleUpdateDetails details;
}

/// The fingers that were moving the content left the screen.
///
/// It is also sent when one of them comes or leaves while others stay, and then
/// another gesture starts when they move again. The
/// [ScaleEndDetails.pointerCount] of the [details] is not zero in that case.
///
/// ## What the content does next
///
/// The content may keep moving: after a fling, or to go back within
/// [PhotoView.minScale] and [PhotoView.maxScale]. To prevent that, call
/// [PhotoViewController.jumpTo] in the callback, which works without any value
/// too. For example, this photo stays where the fingers leave it:
///
/// ```dart
/// PhotoViewCallbacks(
///   onScaleEnd: (notification) => notification.controller.jumpTo(),
///   child: PhotoView(image: image),
/// )
/// ```
///
/// A [PhotoViewController.animateTo] replaces a fling. If it says nothing about
/// the scale, the content still goes back within its limits. For example, this
/// one straightens the photo:
///
/// ```dart
/// PhotoViewCallbacks(
///   onScaleEnd: (notification) {
///     notification.controller.animateTo(rotation: 0);
///   },
///   child: PhotoView(image: image, rotateEnabled: true),
/// )
/// ```
///
/// See also:
///
///  * [PhotoViewCallbacks.onScaleEnd], which receives it.
///  * [PhotoView.strictScale], to not let a pinch go beyond the limits at all.
///  * [ScaleEndDetails.velocity], to know how fast the fingers were.
class PhotoViewScaleEndNotification extends _DisplayedNotification {
  /// Creates a notification of a gesture that ends.
  ///
  /// {@macro photo_view.notifications.constructor}
  ///
  /// See also:
  ///
  ///  * [PhotoViewCallbacks.onScaleEnd], which receives it.
  const PhotoViewScaleEndNotification({
    required super.context,
    required super.controller,
    required super.metrics,
    required this.details,
    super.pageIndex,
  });

  /// What the gesture detector knows about it, as in
  /// [GestureDetector.onScaleEnd].
  final ScaleEndDetails details;
}

/// The scale state of a [PhotoView] changed.
///
/// It is sent as soon as the content starts to go to another scale, unlike
/// [PhotoViewTransformNotification], which is sent all the way there.
///
/// For example, this one tells where the photo comes from and where it goes:
///
/// ```dart
/// PhotoViewCallbacks(
///   onScaleStateChanged: (notification) {
///     final from = notification.previousScaleState.name;
///     final to = notification.scaleState.name;
///     debugPrint('From $from to $to, which is ${notification.targetScale}');
///   },
///   child: PhotoView(image: image),
/// )
/// ```
///
/// **Note:** It is not sent when a [PhotoView] appears, not even if its
/// controller remembers that it was zoomed. A [PhotoViewTransformNotification]
/// is.
///
/// See also:
///
///  * [PhotoViewCallbacks.onScaleStateChanged], which receives it.
///  * [PhotoViewScaleState], which explains each of the states.
///  * [PhotoViewController.animateToScaleState], to go to one of them.
class PhotoViewScaleStateNotification extends _DisplayedNotification {
  /// Creates a notification of a scale state that changed.
  ///
  /// {@macro photo_view.notifications.constructor}
  ///
  /// See also:
  ///
  ///  * [PhotoViewCallbacks.onScaleStateChanged], which receives it.
  const PhotoViewScaleStateNotification({
    required super.context,
    required super.controller,
    required super.metrics,
    required this.previousScaleState,
    required this.targetScale,
    super.pageIndex,
  });

  /// What [scaleState] was before.
  final PhotoViewScaleState previousScaleState;

  /// The scale that the content is going to.
  ///
  /// It is different from the scale of the [PhotoViewNotification.metrics] when
  /// there is an animation, for example after a double tap.
  final double targetScale;

  /// The scale state that the [PhotoView] is in now.
  ///
  /// During an animation, it is already the one that the content is going to.
  PhotoViewScaleState get scaleState => metrics.scaleState;

  /// Whether the content is going to be bigger than it was initially.
  ///
  /// Useful, for example, to hide an app bar while the photo is zoomed.
  /// [PhotoViewCallbacks.onScaleStateChanged] has a sample of that.
  bool get isZoomedIn => metrics.isZoomedIn;

  @override
  void debugFillDescription(List<String> description) {
    super.debugFillDescription(description);
    description.add('previousScaleState: ${previousScaleState.name}');
  }
}

/// The content of a [PhotoView] moved, for any reason.
///
/// The reason can be, for example, a gesture, an animation, a controller or a
/// change of size. It is also sent when the content appears.
///
/// For example, this one knows whether the photo was panned away from its
/// resting place, to show a button that takes it back:
///
/// ```dart
/// PhotoViewCallbacks(
///   onTransformChanged: (notification) {
///     final isPanned = notification.metrics.position != Offset.zero;
///     if (isPanned == _isPanned) return;
///     setState(() => _isPanned = isPanned);
///   },
///   child: PhotoView(image: image),
/// )
/// ```
///
/// **Note:** It is sent for every step of a movement, so its callback should be
/// fast. That is why the sample only calls [State.setState] when it has to.
///
/// See also:
///
///  * [PhotoViewCallbacks.onTransformChanged], which receives it.
///  * [PhotoViewScaleStateNotification], which is sent only once for each zoom.
///  * [PhotoViewController], which tells its listeners about the same
///    movements.
class PhotoViewTransformNotification extends _DisplayedNotification {
  /// Creates a notification of a content that moved.
  ///
  /// {@macro photo_view.notifications.constructor}
  ///
  /// See also:
  ///
  ///  * [PhotoViewCallbacks.onTransformChanged], which receives it.
  const PhotoViewTransformNotification({
    required super.context,
    required super.controller,
    required super.metrics,
    super.pageIndex,
  });
}

/// The image of a [PhotoView] loaded.
///
/// It is sent once for each image, even when it has many frames.
///
/// For example, this photo fills the view little by little once it is there:
///
/// ```dart
/// PhotoViewCallbacks(
///   onImageLoaded: (notification) {
///     final controller = notification.controller;
///     controller.animateToScaleState(PhotoViewScaleState.covering);
///   },
///   child: PhotoView(image: image),
/// )
/// ```
///
/// See also:
///
///  * [PhotoViewCallbacks.onImageLoaded], which receives it.
///  * [PhotoView.loadingBuilder], to choose what is shown until then.
///  * [PhotoViewImageErrorNotification], which is sent if it does not load.
class PhotoViewImageLoadedNotification extends PhotoViewNotification {
  /// Creates a notification of an image that loaded.
  ///
  /// {@macro photo_view.notifications.constructor}
  ///
  /// See also:
  ///
  ///  * [PhotoViewCallbacks.onImageLoaded], which receives it.
  const PhotoViewImageLoadedNotification({
    required super.context,
    required super.controller,
    required this.image,
    required this.imageSize,
    super.metrics,
    super.pageIndex,
  });

  /// The image that loaded, which is [PhotoView.image].
  final ImageProvider image;

  /// The size of the image, which is the same as [PhotoViewMetrics.childSize].
  final Size imageSize;
}

/// The image of a [PhotoView] could not be loaded.
///
/// There is no content to show, so its [metrics] are null.
///
/// For example, this one reports the error, with the page that it is about:
///
/// ```dart
/// PhotoViewCallbacks(
///   onImageError: (notification) {
///     final PhotoViewImageErrorNotification(:error, :stackTrace) =
///         notification;
///     _report('Photo ${notification.pageIndex}', error, stackTrace);
///   },
///   child: PhotoViewGallery(children: pages),
/// )
/// ```
///
/// See also:
///
///  * [PhotoViewCallbacks.onImageError], which receives it, and says what
///    happens to the error without it.
///  * [PhotoView.errorBuilder], to choose what is shown instead of the image.
///  * [PhotoViewImageLoadedNotification], which is sent if it loads.
class PhotoViewImageErrorNotification extends PhotoViewNotification {
  /// Creates a notification of an image that failed.
  ///
  /// {@macro photo_view.notifications.constructor}
  ///
  /// See also:
  ///
  ///  * [PhotoViewCallbacks.onImageError], which receives it.
  const PhotoViewImageErrorNotification({
    required super.context,
    required super.controller,
    required this.image,
    required this.error,
    this.stackTrace,
    super.pageIndex,
  });

  /// The image that failed, which is [PhotoView.image].
  final ImageProvider image;

  /// What went wrong, for example a [NetworkImageLoadException].
  final Object error;

  /// Where [error] comes from, if that is known.
  final StackTrace? stackTrace;

  @override
  void debugFillDescription(List<String> description) {
    super.debugFillDescription(description);
    description.add('error: $error');
  }
}

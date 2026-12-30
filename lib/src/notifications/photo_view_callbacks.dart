/// @docImport 'package:flutter/foundation.dart';
/// @docImport 'package:photo_view/src/gallery/photo_view_gallery.dart';
/// @docImport 'package:photo_view/src/photo_view.dart';
library;

import 'package:flutter/widgets.dart';
import 'package:photo_view/src/controller/photo_view_controller.dart';
import 'package:photo_view/src/notifications/photo_view_interest.dart';
import 'package:photo_view/src/notifications/photo_view_notification.dart';

/// Calls you back when something happens in any [PhotoView] below it.
///
/// Put it around a [PhotoView], and give it a callback for each thing that you
/// want to know about. All of them are optional.
///
/// Sample code to use around one photo:
///
/// ```dart
/// PhotoViewCallbacks(
///   onImageLoaded: (notification) => debugPrint('Here is the pudim'),
///   onScaleStateChanged: (notification) {
///     debugPrint(notification.isZoomedIn ? 'Closer' : 'Not that close');
///   },
///   child: const PhotoView(image: AssetImage('assets/pudim.jpg')),
/// )
/// ```
///
/// You can also put it around a whole [PhotoViewGallery]. One is enough for all
/// of its photos, because [PhotoViewNotification.pageIndex] tells them apart.
///
/// Sample code to use around a gallery, in which a tap closes the screen and
/// tells the previous one which photo it was:
///
/// ```dart
/// PhotoViewCallbacks(
///   onTapUp: (notification) => Navigator.pop(context, notification.pageIndex),
///   onImageError: (notification) {
///     debugPrint('Photo ${notification.pageIndex}: ${notification.error}');
///   },
///   child: PhotoViewGallery(
///     children: [
///       for (final image in images) PhotoView(image: image),
///     ],
///   ),
/// )
/// ```
///
/// ## What a callback receives
///
/// Each callback receives a [PhotoViewNotification], which has everything that
/// is known about the event. For example, it has the
/// [PhotoViewNotification.metrics], which say how the content is shown. The
/// ones of [onTapDown], [onTapUp] and [onDoubleTap] also say where the finger
/// is, see [PhotoViewPointerNotification].
///
/// It has the [PhotoViewNotification.controller] of the photo too, so you can
/// move the content from a callback without creating a [PhotoViewController].
/// What the callback does wins over what the [PhotoView] was about to do. There
/// is a sample of this in [onDoubleTap].
///
/// ## More than one of them
///
/// This widget listens to the notifications that every [PhotoView] sends, in
/// the same way as a [NotificationListener] does. They keep bubbling up, so you
/// can have one [PhotoViewCallbacks] around the gallery and another one around
/// a page. The closest one to the [PhotoView] is called first. If it moves the
/// content, the others hear about that movement instead of the one before.
///
/// An exception in a callback is reported to [FlutterError.onError], and
/// everything else goes on. For example, if [onDoubleTap] throws, the photo
/// still zooms, and an [onDoubleTap] further up is still called.
///
/// ## Taps
///
/// A [PhotoView] only listens to taps if there is a callback for them, which is
/// one of [onTapDown], [onTapUp] and [onTapCancel]. This has two consequences:
///
///  * Without these callbacks, a [GestureDetector] around a [PhotoView] gets
///    the taps.
///  * With them, it does not. A tap belongs to the innermost widget that wants
///    it, which is the [PhotoView].
///
/// For any other gesture, put a [GestureDetector] around the [PhotoView]. For
/// example, this one opens a menu on a long press:
///
/// ```dart
/// GestureDetector(
///   onLongPress: _openMenu,
///   child: PhotoViewCallbacks(
///     onTapUp: (notification) => Navigator.pop(context),
///     child: PhotoView(image: image),
///   ),
/// )
/// ```
///
/// See also:
///
///  * [PhotoViewNotification], which lists everything that there is to listen
///    to, and explains when it is sent.
///  * [PhotoViewController], to move one [PhotoView] from your own code, or to
///    listen only to that one.
///  * [PhotoViewGallery], for a sample with a callback that knows which pages
///    are zoomed.
///  * [NotificationListener], the widget of Flutter that works in the same way
///    for any kind of [Notification].
class PhotoViewCallbacks extends StatelessWidget {
  /// Creates a widget that calls you back when something happens in [child].
  ///
  /// Leave out the callbacks that you do not need. This matters for the ones
  /// for taps, because they take the taps from the widgets around the
  /// [PhotoView].
  ///
  /// See also:
  ///
  ///  * [PhotoView], the widget that the callbacks are about.
  ///  * [PhotoViewGallery], to have several of them with the same callbacks.
  const PhotoViewCallbacks({
    required this.child,
    this.onTapDown,
    this.onTapUp,
    this.onTapCancel,
    this.onDoubleTap,
    this.onScaleStart,
    this.onScaleUpdate,
    this.onScaleEnd,
    this.onScaleStateChanged,
    this.onTransformChanged,
    this.onImageLoaded,
    this.onImageError,
    super.key,
  });

  /// Called when a finger touches a [PhotoView], and it may become a tap.
  ///
  /// It is called a moment after the touch, so a finger that drags the photo at
  /// once does not cause it. It is followed by [onTapUp], by [onTapCancel] or,
  /// if it was the first tap of two, by [onDoubleTap].
  ///
  /// Useful to do something for as long as the finger is there. For example,
  /// this slide show stops while the user holds a finger on the photo:
  ///
  /// ```dart
  /// PhotoViewCallbacks(
  ///   onTapDown: (notification) => _pause(),
  ///   onTapUp: (notification) => _resume(),
  ///   onTapCancel: (notification) => _resume(),
  ///   // Otherwise, a double tap could come after onTapDown.
  ///   child: PhotoView(image: image, doubleTapEnabled: false),
  /// )
  /// ```
  ///
  /// {@template photo_view.callbacks.taps}
  /// **Note:** This callback makes the [PhotoView] take the taps from the
  /// widgets around it, such as a [GestureDetector]. See the section about taps
  /// of [PhotoViewCallbacks].
  /// {@endtemplate}
  final ValueChanged<PhotoViewTapDownNotification>? onTapDown;

  /// Called when a [PhotoView] is tapped.
  ///
  /// For example, this tap shows and hides the buttons that are on the photo:
  ///
  /// ```dart
  /// PhotoViewCallbacks(
  ///   onTapUp: (notification) {
  ///     setState(() => _areButtonsVisible = !_areButtonsVisible);
  ///   },
  ///   child: PhotoView(image: image),
  /// )
  /// ```
  ///
  /// It also works while the image is loading and after it failed. To know
  /// which point of the photo was tapped, use
  /// [PhotoViewPointerNotification.childPosition].
  ///
  /// If a double tap does something, because of [PhotoView.doubleTapEnabled] or
  /// of [onDoubleTap], there is a short delay to know that it is not one.
  ///
  /// {@macro photo_view.callbacks.taps}
  final ValueChanged<PhotoViewTapUpNotification>? onTapUp;

  /// Called when what [onTapDown] told about is not a tap after all.
  ///
  /// It is called, for example, when the finger starts to pan the photo. Useful
  /// to undo what you did in [onTapDown], which has a sample with both of them.
  ///
  /// {@macro photo_view.callbacks.taps}
  final ValueChanged<PhotoViewTapCancelNotification>? onTapCancel;

  /// Called when a [PhotoView] is tapped twice, before it zooms.
  ///
  /// If the callback moves the content, that replaces the zoom. For example,
  /// this double tap zooms at the finger, and the next one goes back:
  ///
  /// ```dart
  /// PhotoViewCallbacks(
  ///   onDoubleTap: (notification) {
  ///     final controller = notification.controller;
  ///     final metrics = notification.metrics;
  ///     if (metrics == null) return; // The image is still loading.
  ///     if (metrics.isZoomedIn) {
  ///       controller.animateToScaleState(PhotoViewScaleState.initial);
  ///     } else {
  ///       controller.animateTo(
  ///         scale: metrics.initialScale * 3,
  ///         focalPoint: notification.localPosition,
  ///       );
  ///     }
  ///   },
  ///   child: PhotoView(image: image),
  /// )
  /// ```
  ///
  /// It is also called when [PhotoView.doubleTapEnabled] is `false`. Useful
  /// when a double tap does something else in your app, as in the sample of
  /// [PhotoViewDoubleTapNotification].
  final ValueChanged<PhotoViewDoubleTapNotification>? onDoubleTap;

  /// Called when fingers are about to pan, scale or rotate the content.
  ///
  /// Together with [onScaleEnd], it tells whether the user is moving the photo.
  /// For example, this caption goes away in the meantime:
  ///
  /// ```dart
  /// PhotoViewCallbacks(
  ///   onScaleStart: (notification) => setState(() => _isMoving = true),
  ///   onScaleEnd: (notification) => setState(() => _isMoving = false),
  ///   child: Stack(
  ///     children: [
  ///       PhotoView(image: image),
  ///       AnimatedOpacity(
  ///         opacity: _isMoving ? 0 : 1,
  ///         duration: const Duration(milliseconds: 200),
  ///         child: const Text('A pudim'),
  ///       ),
  ///     ],
  ///   ),
  /// )
  /// ```
  final ValueChanged<PhotoViewScaleStartNotification>? onScaleStart;

  /// Called when the fingers that pan, scale or rotate the content move.
  ///
  /// For example, this label shows how much a pinch zooms:
  ///
  /// ```dart
  /// PhotoViewCallbacks(
  ///   onScaleUpdate: (notification) {
  ///     // One finger only pans.
  ///     if (notification.details.pointerCount < 2) return;
  ///     final PhotoViewMetrics(:scale, :initialScale) = notification.metrics;
  ///     final zoom = (scale / initialScale).toStringAsFixed(1);
  ///     setState(() => _label = '$zoom x');
  ///   },
  ///   child: PhotoView(image: image),
  /// )
  /// ```
  ///
  /// It is only about the fingers. To know about every movement, for example
  /// the one after a double tap or the one of the wheel of a mouse, use
  /// [onTransformChanged].
  final ValueChanged<PhotoViewScaleUpdateNotification>? onScaleUpdate;

  /// Called when the fingers that move the content leave the screen.
  ///
  /// It is also called when one of them comes or leaves while others stay. Then
  /// another gesture starts when they move again.
  ///
  /// Useful to decide where the content goes next. For example, this photo goes
  /// back to its initial scale when the user lets it go, as in a feed:
  ///
  /// ```dart
  /// PhotoViewCallbacks(
  ///   onScaleEnd: (notification) {
  ///     final controller = notification.controller;
  ///     controller.animateToScaleState(PhotoViewScaleState.initial);
  ///   },
  ///   child: PhotoView(
  ///     image: image,
  ///     panEnabled: false,
  ///     doubleTapEnabled: false,
  ///   ),
  /// )
  /// ```
  ///
  /// See [PhotoViewScaleEndNotification] for what happens if you do nothing.
  final ValueChanged<PhotoViewScaleEndNotification>? onScaleEnd;

  /// Called when the content starts to go to another scale state.
  ///
  /// Useful to change the screen when the photo is zoomed. For example, this
  /// app bar goes away:
  ///
  /// ```dart
  /// Scaffold(
  ///   // The photo does not move when the app bar goes away.
  ///   extendBodyBehindAppBar: true,
  ///   appBar: _isZoomedIn ? null : AppBar(),
  ///   body: PhotoViewCallbacks(
  ///     onScaleStateChanged: (notification) {
  ///       setState(() => _isZoomedIn = notification.isZoomedIn);
  ///     },
  ///     child: PhotoView(image: image),
  ///   ),
  /// )
  /// ```
  ///
  /// **Note:** Put that app bar on top of the photo, as above. If the photo
  /// gets the space of the app bar instead, its scales change, and it may not
  /// count as zoomed anymore.
  ///
  /// In a gallery, each page has its own scale state. [PhotoViewGallery] has a
  /// sample with an app bar for all of the pages.
  final ValueChanged<PhotoViewScaleStateNotification>? onScaleStateChanged;

  /// Called on every movement of the content, whatever caused it.
  ///
  /// An animation calls it at every step, so do as little as possible here. For
  /// example, this one only changes a [ValueNotifier], and the only widget that
  /// is built again is the [ValueListenableBuilder] that listens to it:
  ///
  /// ```dart
  /// PhotoViewCallbacks(
  ///   onTransformChanged: (notification) {
  ///     _scale.value = notification.metrics.scale;
  ///   },
  ///   child: PhotoView(image: image),
  /// )
  /// ```
  ///
  /// If you already have a [PhotoViewController], you can listen to it instead,
  /// because it is a [ValueListenable] too.
  final ValueChanged<PhotoViewTransformNotification>? onTransformChanged;

  /// Called when an image loads.
  ///
  /// For example, this one keeps the size of the image, to show it somewhere
  /// else:
  ///
  /// ```dart
  /// PhotoViewCallbacks(
  ///   onImageLoaded: (notification) {
  ///     setState(() => _imageSize = notification.imageSize);
  ///   },
  ///   child: PhotoView(image: image),
  /// )
  /// ```
  ///
  /// To show something until then, use [PhotoView.loadingBuilder].
  final ValueChanged<PhotoViewImageLoadedNotification>? onImageLoaded;

  /// Called when an image cannot be loaded.
  ///
  /// Useful to log the error, or to change the rest of the screen. For example,
  /// this one hides the button that shares the photo:
  ///
  /// ```dart
  /// PhotoViewCallbacks(
  ///   onImageError: (notification) => setState(() => _canShare = false),
  ///   child: PhotoView(image: image),
  /// )
  /// ```
  ///
  /// With this callback, the error is considered to be taken care of, and it is
  /// not reported to [FlutterError.onError]. Without it, and without a
  /// [PhotoView.errorBuilder], it is reported there in debug mode.
  ///
  /// To choose what is shown instead of the image, use
  /// [PhotoView.errorBuilder].
  final ValueChanged<PhotoViewImageErrorNotification>? onImageError;

  /// The widget below this one, with the [PhotoView]s.
  ///
  /// It can be one [PhotoView], a [PhotoViewGallery], or any other widget that
  /// has them somewhere inside of it.
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final interest = PhotoViewInterest(
      tap: onTapDown != null || onTapUp != null || onTapCancel != null,
      doubleTap: onDoubleTap != null,
      imageError: onImageError != null,
    );
    return PhotoViewInterestScope(
      interest: interest.union(PhotoViewInterestScope.of(context)),
      child: NotificationListener<PhotoViewNotification>(
        onNotification: (notification) {
          return _handleNotification(context, notification);
        },
        child: child,
      ),
    );
  }

  bool _handleNotification(
    BuildContext context,
    PhotoViewNotification notification,
  ) {
    if (_isOldNews(notification)) return true;
    final count = notification.controller.scaleStateCount;
    // The callbacks further up have to be called even if this one fails.
    try {
      _call(notification);
    } catch (exception, stackTrace) {
      reportListenerError(notification, exception, stackTrace);
    }
    if (_isOldNews(notification)) return true;
    if (notification is! PhotoViewScaleStateNotification) return false;
    // The callback changed the scale state and then changed it back. The
    // callbacks further up have already heard about both.
    if (count != notification.controller.scaleStateCount) return true;
    return _sendUpdate(context, notification);
  }

  /// Replaces [old] if the callback that got it moved the content without
  /// changing the scale state.
  ///
  /// The callbacks further up then hear about the new scale instead. Returns
  /// whether it did that.
  bool _sendUpdate(BuildContext context, PhotoViewScaleStateNotification old) {
    final controller = old.controller;
    if (controller.isDisposed || !context.mounted) return false;
    final metrics = controller.value;
    final targetScale = controller.targetScale;
    if (metrics == null || targetScale == null) return false;
    if (metrics == old.metrics && targetScale == old.targetScale) return false;
    PhotoViewScaleStateNotification(
      context: old.context,
      controller: controller,
      metrics: metrics,
      pageIndex: old.pageIndex,
      previousScaleState: old.previousScaleState,
      targetScale: targetScale,
    ).dispatch(context);
    return true;
  }

  /// Whether a callback, of this widget or of one below it, already moved the
  /// content somewhere else.
  ///
  /// Everybody has been told about that by now, so nobody else should hear
  /// about the movement before it.
  bool _isOldNews(PhotoViewNotification notification) {
    // A disposed controller has no current value to compare it with.
    if (notification.controller.isDisposed) return false;
    final now = notification.controller.value;
    return switch (notification) {
      PhotoViewScaleStateNotification(:final scaleState) =>
        now?.scaleState != scaleState,
      PhotoViewTransformNotification(:final metrics) => now != metrics,
      _ => false,
    };
  }

  void _call(PhotoViewNotification notification) {
    switch (notification) {
      case PhotoViewTapDownNotification():
        onTapDown?.call(notification);
      case PhotoViewTapUpNotification():
        onTapUp?.call(notification);
      case PhotoViewTapCancelNotification():
        onTapCancel?.call(notification);
      case PhotoViewDoubleTapNotification():
        onDoubleTap?.call(notification);
      case PhotoViewScaleStartNotification():
        onScaleStart?.call(notification);
      case PhotoViewScaleUpdateNotification():
        onScaleUpdate?.call(notification);
      case PhotoViewScaleEndNotification():
        onScaleEnd?.call(notification);
      case PhotoViewScaleStateNotification():
        onScaleStateChanged?.call(notification);
      case PhotoViewTransformNotification():
        onTransformChanged?.call(notification);
      case PhotoViewImageLoadedNotification():
        onImageLoaded?.call(notification);
      case PhotoViewImageErrorNotification():
        onImageError?.call(notification);
    }
  }
}

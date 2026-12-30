/// @docImport 'package:photo_view/src/controller/photo_view_controller.dart';
/// @docImport 'package:photo_view/src/notifications/photo_view_callbacks.dart';
/// @docImport 'package:photo_view/src/notifications/photo_view_notification.dart';
/// @docImport 'package:photo_view/src/photo_view.dart';
library;

import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';
import 'package:photo_view/src/gallery/photo_view_page_scope.dart';
import 'package:photo_view/src/gestures/photo_view_gesture_detector_scope.dart';

/// Shows several [PhotoView]s as pages that can be swiped.
///
/// It is made of a [PageView], and most of its parameters go straight to it.
/// What it adds is that it knows who a drag is for. While a photo is zoomed, a
/// drag pans it. Once the photo is at its edge, the next drag changes the page.
///
/// A page is any widget. The options of a photo, such as [PhotoView.maxScale]
/// or [PhotoView.heroAttributes], are the ones of its own [PhotoView], so they
/// can be different on each page.
///
/// Sample using a list of pages:
///
/// ```dart
/// const PhotoViewGallery(
///   children: [
///     PhotoView(
///       image: AssetImage('assets/gallery1.jpg'),
///       heroAttributes: PhotoViewHeroAttributes(tag: 'tag1'),
///     ),
///     PhotoView(
///       image: AssetImage('assets/gallery2.jpg'),
///       heroAttributes: PhotoViewHeroAttributes(tag: 'tag2'),
///       minScale: PhotoViewScale.contained(0.8),
///       maxScale: PhotoViewScale.covered(1.1),
///     ),
///     PhotoView.customChild(
///       childSize: Size(220, 250),
///       child: Text('Hello there, this is a text'),
///     ),
///   ],
/// )
/// ```
///
/// Sample using the builder pattern:
///
/// ```dart
/// PhotoViewGallery.builder(
///   physics: const BouncingScrollPhysics(),
///   itemCount: images.length,
///   itemBuilder: (context, index) => PhotoView(
///     image: images[index],
///     minScale: const PhotoViewScale.contained(0.8),
///     maxScale: const PhotoViewScale.covered(1.1),
///     heroAttributes: PhotoViewHeroAttributes(tag: index),
///   ),
/// )
/// ```
///
/// Each photo has a loading indicator of its own. To replace it, use the
/// [PhotoView.loadingBuilder] of each page.
///
/// ## Something on top of a page
///
/// To show something on top of a photo, put a [Stack] around its [PhotoView].
/// What you add moves along with the page, and it does not zoom with the photo.
///
/// Sample using captions, where `photos` is a list of objects of your app:
///
/// ```dart
/// PhotoViewGallery.builder(
///   itemCount: photos.length,
///   itemBuilder: (context, index) => Stack(
///     children: [
///       PhotoView(image: photos[index].image),
///       Text(photos[index].caption),
///     ],
///   ),
/// )
/// ```
///
/// For something that stays in its place while the pages move, put the [Stack]
/// around the whole gallery instead, as in the sample of [onPageChanged].
///
/// ## Callbacks
///
/// To know what happens to the photos, put a [PhotoViewCallbacks] around the
/// gallery. One is enough for all of them, because
/// [PhotoViewNotification.pageIndex] tells them apart.
///
/// Sample using it, with an app bar that goes away while the photo on the
/// screen is zoomed:
///
/// ```dart
/// class _ExampleGalleryState extends State<ExampleGallery> {
///   final _zoomedPages = <int>{};
///   int _page = 0;
///
///   void _onTransformChanged(PhotoViewTransformNotification notification) {
///     final page = notification.pageIndex!;
///     final isZoomedIn = notification.metrics.isZoomedIn;
///     if (isZoomedIn == _zoomedPages.contains(page)) return;
///     setState(() {
///       isZoomedIn ? _zoomedPages.add(page) : _zoomedPages.remove(page);
///     });
///   }
///
///   @override
///   Widget build(BuildContext context) {
///     return Scaffold(
///       // The photo does not move when the app bar goes away.
///       extendBodyBehindAppBar: true,
///       appBar: _zoomedPages.contains(_page) ? null : AppBar(),
///       body: PhotoViewCallbacks(
///         onTransformChanged: _onTransformChanged,
///         child: PhotoViewGallery(
///           onPageChanged: (index) => setState(() => _page = index),
///           children: [
///             for (final image in widget.images) PhotoView(image: image),
///           ],
///         ),
///       ),
///     );
///   }
/// }
/// ```
///
/// ## Pages that are not on the screen
///
/// The pages that leave the screen are disposed of, and start again when they
/// come back. To keep a photo as it was, set [PhotoView.wantKeepAlive], or give
/// it a [PhotoViewController] that lives longer than the page.
///
/// Sample using [PhotoView.wantKeepAlive], for photos that are still zoomed
/// when they come back:
///
/// ```dart
/// PhotoViewGallery(
///   children: [
///     for (final image in images)
///       PhotoView(image: image, wantKeepAlive: true),
///   ],
/// )
/// ```
///
/// **Note:** If you use a [PhotoViewController], create one for each page. It
/// cannot be shared. The docs of [PhotoViewController] have a sample of that.
///
/// See also:
///
///  * [PhotoView], for all the options of a page with a photo.
///  * [PageView], the widget that the gallery is made of.
///  * [PhotoViewCallbacks], which has a sample for each of the callbacks.
///  * [PhotoViewGestureDetectorScope], to put the gallery in a widget that is
///    dragged in the other direction, such as a [Dismissible].
class PhotoViewGallery extends StatelessWidget {
  /// Creates a gallery from a list of pages.
  ///
  /// Useful when there are only a few of them. If you add or remove pages
  /// later, give each of them a [Widget.key], so that the others keep their
  /// state.
  ///
  /// See also:
  ///
  ///  * [PhotoViewGallery.builder], for many pages, or if you do not know how
  ///    many there are.
  ///  * [PageView.new], the constructor of Flutter that works in the same way.
  const PhotoViewGallery({
    required List<Widget> this.children,
    this.scrollDirection = Axis.horizontal,
    this.reverse = false,
    this.controller,
    this.physics,
    this.pageSnapping = true,
    this.onPageChanged,
    this.dragStartBehavior = DragStartBehavior.start,
    this.allowImplicitScrolling = false,
    this.restorationId,
    this.clipBehavior = Clip.hardEdge,
    this.hitTestBehavior = HitTestBehavior.opaque,
    this.scrollBehavior,
    this.padEnds = true,
    super.key,
  })  : itemBuilder = null,
        findChildIndexCallback = null,
        itemCount = null;

  /// Creates a gallery with pages that are built when they are needed.
  ///
  /// Useful when there are many of them. If you add or remove pages later, see
  /// [findChildIndexCallback].
  ///
  /// See also:
  ///
  ///  * [PhotoViewGallery.new], for a list of pages.
  ///  * [PageView.builder], the constructor of Flutter that works in the same
  ///    way.
  const PhotoViewGallery.builder({
    required NullableIndexedWidgetBuilder this.itemBuilder,
    this.findChildIndexCallback,
    this.itemCount,
    this.scrollDirection = Axis.horizontal,
    this.reverse = false,
    this.controller,
    this.physics,
    this.pageSnapping = true,
    this.onPageChanged,
    this.dragStartBehavior = DragStartBehavior.start,
    this.allowImplicitScrolling = false,
    this.restorationId,
    this.clipBehavior = Clip.hardEdge,
    this.hitTestBehavior = HitTestBehavior.opaque,
    this.scrollBehavior,
    this.padEnds = true,
    super.key,
  }) : children = null;

  /// All the pages.
  ///
  /// Usually each of them is a [PhotoView], but it can be any widget. It is
  /// null for a [PhotoViewGallery.builder].
  final List<Widget>? children;

  /// Builds the page at an index.
  ///
  /// It is null unless this is a [PhotoViewGallery.builder].
  ///
  /// Return null to say that there are no more pages, when that is not known in
  /// advance. For example, this gallery grows while its list does:
  ///
  /// ```dart
  /// PhotoViewGallery.builder(
  ///   itemBuilder: (context, index) {
  ///     if (index >= images.length) return null;
  ///     return PhotoView(image: images[index]);
  ///   },
  /// )
  /// ```
  final NullableIndexedWidgetBuilder? itemBuilder;

  /// Tells at which index the page with a key is now.
  ///
  /// Mirror to [SliverChildBuilderDelegate.findChildIndexCallback].
  ///
  /// Without it, the pages of a [PhotoViewGallery.builder] start again when
  /// others are added or removed before them. The ones of a [PhotoViewGallery]
  /// only need a key.
  ///
  /// Sample using it, for photos that have an id:
  ///
  /// ```dart
  /// PhotoViewGallery.builder(
  ///   itemCount: photos.length,
  ///   itemBuilder: (context, index) => PhotoView(
  ///     key: ValueKey(photos[index].id),
  ///     image: photos[index].image,
  ///   ),
  ///   findChildIndexCallback: (key) {
  ///     final index = photos.indexWhere((photo) => ValueKey(photo.id) == key);
  ///     return index < 0 ? null : index;
  ///   },
  /// )
  /// ```
  final ChildIndexGetter? findChildIndexCallback;

  /// How many pages there are, only used by a [PhotoViewGallery.builder].
  ///
  /// By default it is null, and there are pages until [itemBuilder] returns
  /// null. If that never happens, the gallery has no end. For example, this one
  /// starts again after the last photo:
  ///
  /// ```dart
  /// PhotoViewGallery.builder(
  ///   itemBuilder: (context, index) {
  ///     return PhotoView(image: images[index % images.length]);
  ///   },
  /// )
  /// ```
  final int? itemCount;

  /// The axis along which the pages are swiped.
  ///
  /// Mirror to [PageView.scrollDirection]. By default it is [Axis.horizontal].
  /// With [Axis.vertical], the user swipes up to get to the next photo, and the
  /// wheel of a mouse scrolls the pages instead of zooming, see
  /// [PhotoView.scrollWheelEnabled].
  final Axis scrollDirection;

  /// Whether the pages go in the opposite direction.
  ///
  /// Mirror to [PageView.reverse]. By default it is set to `false`. Useful, for
  /// example, for the pages of a manga, which go from right to left.
  final bool reverse;

  /// A way to change the page from your own code, and to know which one is on
  /// the screen.
  ///
  /// Mirror to [PageView.controller]. By default the [PageView] uses one of its
  /// own. Whoever instantiates it should call [PageController.dispose]
  /// afterwards.
  ///
  /// Sample using a [controller], for a gallery that starts at the second page
  /// and has a button that goes to the next one:
  ///
  /// ```dart
  /// class _ExampleGalleryState extends State<ExampleGallery> {
  ///   final _pageController = PageController(initialPage: 1);
  ///
  ///   @override
  ///   void dispose() {
  ///     _pageController.dispose();
  ///     super.dispose();
  ///   }
  ///
  ///   void _goToNextPage() {
  ///     _pageController.nextPage(
  ///       duration: const Duration(milliseconds: 300),
  ///       curve: Curves.ease,
  ///     );
  ///   }
  ///
  ///   @override
  ///   Widget build(BuildContext context) {
  ///     return Stack(
  ///       children: [
  ///         PhotoViewGallery(
  ///           controller: _pageController,
  ///           children: [
  ///             for (final image in widget.images) PhotoView(image: image),
  ///           ],
  ///         ),
  ///         TextButton(onPressed: _goToNextPage, child: const Text('Next')),
  ///       ],
  ///     );
  ///   }
  /// }
  /// ```
  ///
  /// **Note:** This one moves the pages. To move a photo, give a
  /// [PhotoViewController] to its [PhotoView].
  final PageController? controller;

  /// How the pages respond to the fingers.
  ///
  /// Mirror to [PageView.physics]. By default it depends on the platform. For
  /// example, with a [NeverScrollableScrollPhysics] only the [controller]
  /// changes the page, and the photos can still be zoomed and panned.
  final ScrollPhysics? physics;

  /// Whether the gallery always stops at a page, and never between two of them.
  ///
  /// Mirror to [PageView.pageSnapping]. By default it is set to `true`.
  final bool pageSnapping;

  /// Called with the index of the page when another one gets to the center.
  ///
  /// Mirror to [PageView.onPageChanged].
  ///
  /// For example, this gallery tells which photo it shows:
  ///
  /// ```dart
  /// Stack(
  ///   children: [
  ///     PhotoViewGallery(
  ///       onPageChanged: (index) => setState(() => _page = index),
  ///       children: pages,
  ///     ),
  ///     Text('Photo ${_page + 1} of ${pages.length}'),
  ///   ],
  /// )
  /// ```
  final ValueChanged<int>? onPageChanged;

  /// Where a swipe between the pages starts to count.
  ///
  /// This argument is rarely used. Mirror to [PageView.dragStartBehavior]. By
  /// default it is [DragStartBehavior.start].
  final DragStartBehavior dragStartBehavior;

  /// Whether a screen reader goes on to the next page after the end of this
  /// one.
  ///
  /// Mirror to [PageView.allowImplicitScrolling]. By default it is set to
  /// `false`.
  ///
  /// It also builds the pages next to the one on the screen. Useful to load
  /// their images before the user swipes to them.
  final bool allowImplicitScrolling;

  /// The id to save the current page with, to come back to it after the system
  /// closes the app.
  ///
  /// Mirror to [PageView.restorationId]. By default there is none, so the page
  /// is not saved.
  final String? restorationId;

  /// Whether to hide what is outside of the gallery.
  ///
  /// Mirror to [PageView.clipBehavior]. By default it is [Clip.hardEdge].
  final Clip clipBehavior;

  /// What happens to the touches where a page has nothing to touch.
  ///
  /// Mirror to [PageView.hitTestBehavior]. By default it is
  /// [HitTestBehavior.opaque], so they are for the gallery.
  final HitTestBehavior hitTestBehavior;

  /// How the gallery scrolls on each kind of device.
  ///
  /// Mirror to [PageView.scrollBehavior]. By default it is the one of the
  /// [ScrollConfiguration] around it. Unless your app changes that one, a mouse
  /// cannot drag the pages.
  ///
  /// For example, this gallery can also be swiped with a mouse:
  ///
  /// ```dart
  /// PhotoViewGallery(
  ///   scrollBehavior: const MaterialScrollBehavior().copyWith(
  ///     dragDevices: PointerDeviceKind.values.toSet(),
  ///   ),
  ///   children: pages,
  /// )
  /// ```
  final ScrollBehavior? scrollBehavior;

  /// Whether the first and the last page can be in the center of the gallery.
  ///
  /// Mirror to [PageView.padEnds]. By default it is set to `true`. It only
  /// matters if the [PageController.viewportFraction] is less than 1.
  final bool padEnds;

  /// The key of a page belongs to the [PhotoViewPageScope] around it too.
  static ValueKey<Key>? _keyFor(Widget page) {
    return switch (page.key) {
      final key? => ValueKey(key),
      null => null,
    };
  }

  int? _findIndex(Key key) {
    if (children case final children?) {
      final index = children.indexWhere((page) => _keyFor(page) == key);
      return index < 0 ? null : index;
    }
    return key is ValueKey<Key>
        ? findChildIndexCallback?.call(key.value)
        : null;
  }

  @override
  Widget build(BuildContext context) {
    return PhotoViewGestureDetectorScope(
      axis: scrollDirection,
      child: PageView.builder(
        scrollDirection: scrollDirection,
        reverse: reverse,
        controller: controller,
        physics: physics,
        pageSnapping: pageSnapping,
        onPageChanged: onPageChanged,
        dragStartBehavior: dragStartBehavior,
        allowImplicitScrolling: allowImplicitScrolling,
        restorationId: restorationId,
        clipBehavior: clipBehavior,
        hitTestBehavior: hitTestBehavior,
        scrollBehavior: scrollBehavior,
        padEnds: padEnds,
        findChildIndexCallback: _findIndex,
        itemCount: children?.length ?? itemCount,
        itemBuilder: (context, index) {
          final page = children?[index] ?? itemBuilder?.call(context, index);
          if (page == null) return null;
          return PhotoViewPageScope(
            key: _keyFor(page),
            index: index,
            child: page,
          );
        },
      ),
    );
  }
}

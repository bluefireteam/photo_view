import 'dart:math' as math;
import 'dart:math' show exp, min, pi;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:photo_view/photo_view.dart';

import 'helpers/pump.dart';
import 'helpers/test_image_provider.dart';

const center = Offset(200, 200);

typedef Photo = ({ImageProvider image, String caption});

Widget captionGallery(List<Photo> photos) {
  return PhotoViewGallery.builder(
    itemCount: photos.length,
    itemBuilder: (context, index) => Stack(
      children: [
        PhotoView(
          image: photos[index].image,
          maxScale: const PhotoViewScale.covered(2),
          loadingBuilder: (context, progress) {
            return const Center(child: Text('Loading'));
          },
        ),
        Text(photos[index].caption),
      ],
    ),
  );
}

Widget dismissibleGallery(
  BuildContext context, {
  required List<Widget> photos,
}) {
  return PhotoViewGestureDetectorScope(
    axis: Axis.vertical,
    child: Dismissible(
      key: const ValueKey('gallery'),
      direction: DismissDirection.vertical,
      onDismissed: (_) => Navigator.pop(context),
      child: PhotoViewGallery(children: photos),
    ),
  );
}

PhotoViewCallbacks zoomAtFinger(ImageProvider image) {
  return PhotoViewCallbacks(
    onDoubleTap: (notification) {
      final controller = notification.controller;
      final metrics = notification.metrics;
      if (metrics == null) return; // Still loading.
      if (metrics.isZoomedIn) {
        controller.animateToScaleState(PhotoViewScaleState.initial);
      } else {
        controller.animateTo(
          scale: min(metrics.initialScale * 3, metrics.maxScale),
          focalPoint: notification.localPosition,
        );
      }
    },
    child: PhotoView(image: image),
  );
}

Widget feedPhoto(ImageProvider image) {
  return PhotoViewCallbacks(
    onScaleEnd: (notification) {
      notification.controller.animateToScaleState(PhotoViewScaleState.initial);
    },
    child: PhotoView(
      image: image,
      panEnabled: false,
      doubleTapEnabled: false,
    ),
  );
}

const gap = 20.0;

Widget galleryWithGap(List<ImageProvider> images) {
  return LayoutBuilder(
    builder: (context, constraints) => OverflowBox(
      maxWidth: constraints.maxWidth + gap,
      child: PhotoViewGallery.builder(
        itemCount: images.length,
        itemBuilder: (context, index) => Padding(
          padding: const EdgeInsets.symmetric(horizontal: gap / 2),
          child: PhotoView(image: images[index]),
        ),
      ),
    ),
  );
}

Widget scaledDown(ImageProvider image) {
  return PhotoView(
    image: image,
    initialScale: const ScaleDown(),
    minScale: const ScaleDown(),
  );
}

/// What the constructor of a [PageView] can change.
List<Object?> parametersOf(PageView view) => [
      view.scrollDirection,
      view.reverse,
      view.controller,
      view.physics,
      view.pageSnapping,
      view.onPageChanged,
      view.dragStartBehavior,
      view.allowImplicitScrolling,
      view.restorationId,
      view.clipBehavior,
      view.hitTestBehavior,
      view.scrollBehavior,
      view.padEnds,
    ];

/// Where the photo is on the screen. Only one can be there.
Rect photoRect(WidgetTester tester) => tester.getRect(find.byType(RawImage));

/// Which point of the photo is painted at [position] of the screen.
Offset pixelAt(WidgetTester tester, Offset position) {
  final photo = tester.renderObject<RenderBox>(find.byType(RawImage));
  return photo.globalToLocal(position);
}

void main() {
  group('PhotoViewGallery', () {
    testWidgets('passes its parameters to a PageView', (tester) async {
      final controller = PageController(viewportFraction: 0.5);
      addTearDown(controller.dispose);
      const physics = BouncingScrollPhysics();
      const behavior = MaterialScrollBehavior();
      void onPageChanged(int page) {}
      const pages = [Text('a'), Text('b')];

      final view = PageView(
        scrollDirection: Axis.vertical,
        reverse: true,
        controller: controller,
        physics: physics,
        pageSnapping: false,
        onPageChanged: onPageChanged,
        dragStartBehavior: DragStartBehavior.down,
        allowImplicitScrolling: true,
        restorationId: 'gallery',
        clipBehavior: Clip.none,
        hitTestBehavior: HitTestBehavior.translucent,
        scrollBehavior: behavior,
        padEnds: false,
        children: pages,
      );
      final galleries = {
        PhotoViewGallery(
          scrollDirection: Axis.vertical,
          reverse: true,
          controller: controller,
          physics: physics,
          pageSnapping: false,
          onPageChanged: onPageChanged,
          dragStartBehavior: DragStartBehavior.down,
          allowImplicitScrolling: true,
          restorationId: 'gallery',
          clipBehavior: Clip.none,
          hitTestBehavior: HitTestBehavior.translucent,
          scrollBehavior: behavior,
          padEnds: false,
          children: pages,
        ): view,
        PhotoViewGallery.builder(
          scrollDirection: Axis.vertical,
          reverse: true,
          controller: controller,
          physics: physics,
          pageSnapping: false,
          onPageChanged: onPageChanged,
          dragStartBehavior: DragStartBehavior.down,
          allowImplicitScrolling: true,
          restorationId: 'gallery',
          clipBehavior: Clip.none,
          hitTestBehavior: HitTestBehavior.translucent,
          scrollBehavior: behavior,
          padEnds: false,
          findChildIndexCallback: (key) => null,
          itemCount: pages.length,
          itemBuilder: (context, index) => pages[index],
        ): view,
        // The defaults are the same too.
        const PhotoViewGallery(children: pages): PageView(),
        PhotoViewGallery.builder(
          itemBuilder: (context, index) => const SizedBox(),
        ): PageView(),
      };
      for (final MapEntry(key: gallery, value: expected) in galleries.entries) {
        await pumpOnScreen(tester, gallery);
        expect(
          parametersOf(tester.widget<PageView>(find.byType(PageView))),
          parametersOf(expected),
        );
        await pumpOnScreen(tester, const SizedBox());
      }
    });

    testWidgets('a page can be a photo with a caption', (tester) async {
      final image = await createImage(tester, width: 400, height: 300);
      final slow = TestImageProvider();
      final hand = Hand(tester);
      await pumpOnScreen(
        tester,
        captionGallery([
          (image: slow, caption: 'Sunset'),
          (image: TestImageProvider.loaded(image), caption: 'Beach'),
        ]),
      );
      expect(find.text('Loading'), findsOneWidget);
      expect(find.text('Sunset'), findsOneWidget);

      slow.completer.emitFrame(image);
      await tester.pumpAndSettle();
      expect(find.text('Loading'), findsNothing);
      expect(photoRect(tester), const Rect.fromLTWH(0, 50, 400, 300));

      // The limit is the one of this page: covered(2), or 2 * 400 / 300.
      final caption = tester.getRect(find.text('Sunset'));
      await hand.pinch(center, from: 60, to: 300);
      expect(photoRect(tester).height, moreOrLessEquals(800));
      expect(tester.getRect(find.text('Sunset')), caption);

      await hand.doubleTap(center);
      await hand.drag(const Offset(350, 200), const Offset(-300, 0));
      expect(find.text('Sunset'), findsNothing);
      expect(find.text('Beach'), findsOneWidget);
    });

    testWidgets('a button on a page moves with it and can be pressed (#407)',
        (tester) async {
      final image = TestImageProvider.loaded(await createImage(tester));
      final hand = Hand(tester);
      final log = <String>[];
      await pumpOnScreen(
        tester,
        PhotoViewCallbacks(
          onTapUp: (notification) => log.add('photo'),
          child: PhotoViewGallery.builder(
            itemCount: 2,
            itemBuilder: (context, index) => Stack(
              children: [
                PhotoView(image: image),
                Positioned(
                  left: 40,
                  bottom: 40,
                  child: TextButton(
                    onPressed: () => log.add('share $index'),
                    child: Text('Share $index'),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      final button = tester.getRect(find.text('Share 0'));
      await hand.pinch(center);
      expect(tester.getRect(find.text('Share 0')), button);
      await hand.tap(button.center);
      expect(log, ['share 0']);
      await hand.doubleTap(center);
      log.clear();

      final finger = await hand.touch(const Offset(350, 200));
      await hand.move({finger: const Offset(-100, 0)});
      final photo = tester.getRect(find.byType(PhotoView).first);
      expect(photo.left, lessThan(-50));
      expect(
        tester.getRect(find.text('Share 0')),
        button.shift(Offset(photo.left, 0)),
      );
      await hand.move({finger: const Offset(-200, 0)});
      await hand.lift(finger);
      await tester.pumpAndSettle();
      await hand.tap(button.center);
      expect(log, ['share 1']);
    });

    testWidgets(
        'a page has its own error builder, which knows its index (#568)',
        (tester) async {
      final pages = PageController();
      addTearDown(pages.dispose);
      final images = [TestImageProvider(), TestImageProvider()];
      await pumpOnScreen(
        tester,
        PhotoViewGallery.builder(
          controller: pages,
          itemCount: images.length,
          itemBuilder: (context, index) => PhotoView(
            image: images[index],
            errorBuilder: (context, error, stackTrace) {
              return Text('photo $index is $error');
            },
          ),
        ),
      );
      images[0].completer.fail('lost');
      await tester.pump();
      expect(find.text('photo 0 is lost'), findsOneWidget);
      pages.jumpToPage(1);
      await tester.pump();
      images[1].completer.fail('broken');
      await tester.pump();
      expect(find.text('photo 1 is broken'), findsOneWidget);
    });

    testWidgets('strictScale and unboundedPan work in a page (PR #554)',
        (tester) async {
      final image = TestImageProvider.loaded(await createImage(tester));
      final hand = Hand(tester);
      Future<void> pumpPage(PhotoView page) => pumpOnScreen(
            tester,
            PhotoViewGallery(
              key: UniqueKey(),
              children: [page, const SizedBox()],
            ),
          );
      for (final strictScale in [false, true]) {
        await pumpPage(
          PhotoView(
            image: image,
            strictScale: strictScale,
            maxScale: const PhotoViewScale.covered(2),
          ),
        );
        final fingers = await hand.spread(center, from: 60, to: 300);
        expect(
          photoRect(tester).width,
          strictScale ? moreOrLessEquals(800) : greaterThan(1200),
        );
        await hand.release(fingers);
      }
      for (final unboundedPan in [false, true]) {
        await pumpPage(PhotoView(image: image, unboundedPan: unboundedPan));
        await hand.drag(center, const Offset(0, 150));
        expect(
          photoRect(tester).top,
          unboundedPan ? greaterThan(100) : 0,
        );
      }
    });

    group('a page with a key keeps its state', () {
      /// Zooms the photo b and goes from the pages [before] to [after].
      Future<void> change(
        WidgetTester tester, {
        required List<String> before,
        required List<String> after,
      }) async {
        final image = TestImageProvider.loaded(await createImage(tester));
        final hand = Hand(tester);
        final pages = PageController(initialPage: before.indexOf('b'));
        addTearDown(pages.dispose);
        Widget build(List<String> ids) => PhotoViewGallery(
              controller: pages,
              children: [
                for (final id in ids)
                  PhotoView(key: ValueKey(id), image: image),
              ],
            );
        await pumpOnScreen(tester, build(before));
        await hand.pinch(center);
        final zoomed = photoRect(tester);
        expect(zoomed.width, greaterThan(700));

        // Goes along with the photo that is on the screen.
        pages.jumpToPage(after.indexOf('b'));
        await pumpOnScreen(tester, build(after));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('b')), findsOneWidget);
        expect(photoRect(tester), zoomed);
      }

      testWidgets('when photos are added before it', (tester) async {
        await change(
          tester,
          before: ['a', 'b', 'c'],
          after: ['new', 'newer', 'a', 'b', 'c'],
        );
      });

      testWidgets('when photos are removed before it', (tester) async {
        await change(tester, before: ['a', 'b', 'c'], after: ['b', 'c']);
      });
    });

    group('an app bar that hides while the photo is zoomed', () {
      final appBar = find.byType(AppBar);
      const middle = Offset(200, 350);

      /// Shows a gallery of [count] photos on a phone, in what [build] returns.
      /// The first photo uses [firstController].
      Future<Hand> pumpPages(
        WidgetTester tester,
        Widget Function(List<Widget> photos) build, {
        PhotoViewController? firstController,
        int count = 2,
      }) async {
        final image = await createImage(tester, width: 400, height: 400);
        await pumpOnScreen(
          tester,
          build([
            for (var i = 0; i < count; i++)
              PhotoView(
                image: TestImageProvider.loaded(image),
                controller: i == 0 ? firstController : null,
              ),
          ]),
          screen: const Size(400, 700),
        );
        return Hand(tester);
      }

      /// Goes to the next page and comes back without lifting the finger.
      Future<void> swipeHalfway(WidgetTester tester, Hand hand) async {
        final finger = await hand.touch(middle);
        await hand.move({finger: const Offset(-250, 0)});
        expect(appBar, findsOneWidget, reason: 'the next page is not zoomed');
        await hand.move({finger: const Offset(250, 0)});
        await hand.wait(const Duration(milliseconds: 100));
        await hand.lift(finger);
        await tester.pumpAndSettle();
      }

      testWidgets('is right after a swipe that comes back halfway',
          (tester) async {
        final hand = await pumpPages(tester, HidingAppBar.new);
        expect(appBar, findsOneWidget);
        await hand.pinch(middle);
        expect(appBar, findsNothing);
        // To the edge of the photo, or the page does not move.
        await hand.drag(middle, const Offset(-300, 0));
        expect(photoRect(tester).right, moreOrLessEquals(400));

        await swipeHalfway(tester, hand);
        expect(photoRect(tester).width, greaterThan(700));
        expect(appBar, findsNothing);

        await hand.doubleTap(middle);
        expect(appBar, findsOneWidget);
      });

      testWidgets('is right when a page returns zoomed', (tester) async {
        final controller = PhotoViewController();
        addTearDown(controller.dispose);
        final hand = await pumpPages(
          tester,
          HidingAppBar.new,
          firstController: controller,
          count: 3,
        );
        await hand.pinch(middle);
        await hand.drag(middle, const Offset(-300, 0));
        await hand.drag(middle, const Offset(-300, 0));
        expect(appBar, findsOneWidget);
        await hand.drag(middle, const Offset(-300, 0));
        await hand.drag(middle, const Offset(300, 0));
        await hand.drag(middle, const Offset(300, 0));
        expect(photoRect(tester).width, greaterThan(700));
        expect(appBar, findsNothing);

        // Another gallery with the same controller knows it from the start.
        await pumpOnScreen(tester, const SizedBox());
        await pumpPages(tester, HidingAppBar.new, firstController: controller);
        await tester.pumpAndSettle();
        expect(photoRect(tester).width, greaterThan(700));
        expect(appBar, findsNothing);
      });

      testWidgets('the photo does not move when the app bar goes away',
          (tester) async {
        final hand = await pumpPages(tester, HidingAppBar.new);
        const fingers = Offset(250, 400);
        final view = tester.getRect(find.byType(PhotoView));
        final pixel = pixelAt(tester, fingers);
        await hand.pinch(fingers);
        expect(appBar, findsNothing);
        expect(tester.getRect(find.byType(PhotoView)), view);
        expect(
          pixelAt(tester, fingers),
          // The last finger moves a bit when it leaves.
          within<Offset>(distance: 2, from: pixel),
        );
      });
    });
  });

  group('PhotoViewGestureDetectorScope', () {
    /// Shows [screen] on top of an empty one.
    Future<void> pushOnScreen(WidgetTester tester, WidgetBuilder screen) async {
      await pumpOnScreen(tester, const SizedBox());
      final navigator = tester.state<NavigatorState>(find.byType(Navigator));
      navigator.push(MaterialPageRoute<void>(builder: screen)).ignore();
      await tester.pumpAndSettle();
    }

    test('cannot be created without an axis', () {
      // Nobody else knows in which direction the widget around it is dragged.
      const Object constructor = PhotoViewGestureDetectorScope.new;
      expect(
        constructor,
        isA<Widget Function({required Axis axis, required Widget child})>(),
      );
      expect(
        constructor,
        isNot(isA<Widget Function({required Widget child})>()),
      );
    });

    testWidgets('lets a photo share its drags with a Dismissible',
        (tester) async {
      final image = await createImage(tester, width: 400, height: 400);
      final hand = Hand(tester);
      var isDismissed = false;
      await pumpOnScreen(
        tester,
        Dismissible(
          key: const ValueKey('photo'),
          direction: DismissDirection.down,
          onDismissed: (_) => isDismissed = true,
          child: PhotoViewGestureDetectorScope(
            axis: Axis.vertical,
            child: PhotoView(image: TestImageProvider.loaded(image)),
          ),
        ),
      );
      await hand.pinch(center);
      final zoomed = photoRect(tester);
      await hand.drag(const Offset(200, 100), const Offset(0, 120));
      expect(photoRect(tester).top, greaterThan(zoomed.top + 90));
      await hand.drag(const Offset(200, 50), const Offset(0, 300));
      expect(photoRect(tester).top, moreOrLessEquals(0));
      expect(isDismissed, isFalse);

      await hand.drag(const Offset(200, 50), const Offset(0, 300));
      expect(isDismissed, isTrue);
    });

    testWidgets('lets a photo share its drags with a bottom sheet',
        (tester) async {
      final image = await createImage(tester, width: 400, height: 300);
      final hand = Hand(tester);
      await pumpOnScreen(
        tester,
        const Scaffold(),
        screen: const Size(400, 700),
      );
      showModalBottomSheet<void>(
        context: tester.element(find.byType(Scaffold)),
        builder: (context) => SizedBox(
          height: 300,
          child: PhotoViewGestureDetectorScope(
            axis: Axis.vertical,
            child: PhotoView(image: TestImageProvider.loaded(image)),
          ),
        ),
      ).ignore();
      await tester.pumpAndSettle();
      const middle = Offset(200, 550);
      expect(photoRect(tester).center, middle);

      await hand.pinch(middle);
      final zoomed = photoRect(tester);
      await hand.drag(middle, const Offset(0, 100));
      expect(photoRect(tester).top, greaterThan(zoomed.top + 70));
      await hand.drag(const Offset(200, 450), const Offset(0, 240));
      expect(
        photoRect(tester).top,
        moreOrLessEquals(400),
        reason: 'the photo stops at its top edge',
      );

      await hand.drag(const Offset(200, 450), const Offset(0, 240));
      expect(find.byType(PhotoView), findsNothing);
    });

    testWidgets('two of them add up', (tester) async {
      final image = await createImage(tester, width: 400, height: 400);
      final hand = Hand(tester);
      await pumpOnScreen(
        tester,
        PhotoViewGestureDetectorScope(
          axis: Axis.vertical,
          child: Dismissible(
            key: const ValueKey('photo'),
            direction: DismissDirection.vertical,
            child: PhotoViewGestureDetectorScope(
              axis: Axis.horizontal,
              child: PhotoView(image: TestImageProvider.loaded(image)),
            ),
          ),
        ),
      );
      await hand.pinch(center);
      await hand.drag(center, const Offset(-300, 0));
      final edge = photoRect(tester);
      expect(edge.right, moreOrLessEquals(400));

      // Mostly to the side, where there is no more photo. The inner scope knows
      // nothing about up and down.
      final finger = await hand.touch(center);
      await hand.move({finger: const Offset(-120, 90)});
      expect(tester.getTopLeft(find.byType(PhotoView)), Offset.zero);
      expect(photoRect(tester).top, greaterThan(edge.top + 60));
      await hand.lift(finger);
      await tester.pumpAndSettle();
    });

    testWidgets('two of them: a swipe down dismisses a horizontal gallery',
        (tester) async {
      final image = await createImage(tester, width: 400, height: 400);
      final photos = [
        for (var i = 0; i < 2; i++)
          PhotoView(image: TestImageProvider.loaded(image)),
      ];
      final hand = Hand(tester);
      Widget build(BuildContext context) {
        return dismissibleGallery(context, photos: photos);
      }

      await pushOnScreen(tester, build);
      await hand.drag(const Offset(200, 50), const Offset(10, 300));
      expect(find.byType(PhotoView), findsNothing);
      expect(tester.takeException(), isNull);

      // The other direction is still for the pages.
      await pushOnScreen(tester, build);
      await hand.drag(const Offset(350, 200), const Offset(-300, 10));
      expect(find.byWidget(photos[1]), findsOneWidget);
    });

    testWidgets(
        'a zoomed photo of a dismissible gallery can be panned in all '
        'directions', (tester) async {
      final image = await createImage(tester, width: 400, height: 400);
      final photos = [
        for (var i = 0; i < 2; i++)
          PhotoView(image: TestImageProvider.loaded(image)),
      ];
      final hand = Hand(tester);
      await pushOnScreen(
        tester,
        (context) => dismissibleGallery(context, photos: photos),
      );
      await hand.pinch(center);
      for (final offset in const [
        Offset(100, 0),
        Offset(-100, 0),
        Offset(0, 100),
        Offset(0, -100),
        Offset(80, 80),
        Offset(-80, 80),
      ]) {
        final before = photoRect(tester).topLeft;
        await hand.drag(center, offset);
        final moved = photoRect(tester).topLeft - before;
        // The first pixels only say that it is not a tap.
        expect(moved, within<Offset>(distance: 30, from: offset));
        expect(moved.distance, greaterThan(70));
      }
      expect(find.byWidget(photos[0]), findsOneWidget);
    });

    testWidgets('a swipe down only dismisses a zoomed photo at its top edge',
        (tester) async {
      final image = await createImage(tester, width: 400, height: 400);
      final photos = [PhotoView(image: TestImageProvider.loaded(image))];
      final hand = Hand(tester);
      await pushOnScreen(
        tester,
        (context) => dismissibleGallery(context, photos: photos),
      );
      await hand.pinch(center);
      expect(photoRect(tester).top, lessThan(-150));
      // Further than the photo can move, but the drag started before the photo
      // was at its top edge.
      await hand.drag(const Offset(200, 20), const Offset(0, 370));
      expect(photoRect(tester).top, moreOrLessEquals(0));
      expect(photoRect(tester).width, greaterThan(700));

      await hand.drag(const Offset(200, 20), const Offset(0, 370));
      expect(find.byType(PhotoView), findsNothing);
    });
  });

  group('use cases', () {
    /// A photo of the size of the screen, or another one, that has loaded.
    Future<ImageProvider> createPhoto(
      WidgetTester tester, {
      int width = 400,
      int height = 400,
    }) async {
      return TestImageProvider.loaded(
        await createImage(tester, width: width, height: height),
      );
    }

    group('zooming at the finger with a double tap', () {
      const finger = Offset(290, 130);

      testWidgets('by default, a double tap zooms around the center',
          (tester) async {
        final image = await createPhoto(tester, height: 200);
        final hand = Hand(tester);
        await pumpOnScreen(tester, PhotoView(image: image));
        final pixel = pixelAt(tester, center);
        await hand.doubleTap(finger);
        expect(photoRect(tester).size, const Size(800, 400));
        expect(pixelAt(tester, center), pixel);
      });

      testWidgets('zooms at the finger, and goes back', (tester) async {
        final image = await createPhoto(tester);
        final hand = Hand(tester);
        for (final isInGallery in [false, true]) {
          final photo = zoomAtFinger(image);
          await pumpOnScreen(
            tester,
            isInGallery
                ? PhotoViewGallery(children: [photo, const SizedBox()])
                : photo,
          );
          final before = photoRect(tester);
          final pixel = pixelAt(tester, finger);
          await hand.doubleTap(finger);
          expect(photoRect(tester).size, before.size * 3);
          expect(
            pixelAt(tester, finger),
            // It is a shaky finger.
            within<Offset>(distance: 1, from: pixel),
          );
          await hand.doubleTap(finger);
          expect(photoRect(tester), before);
        }
      });

      testWidgets(
          'near an edge, zooms as close to the finger as there is photo',
          (tester) async {
        final image = await createPhoto(tester, height: 200);
        final hand = Hand(tester);
        await pumpOnScreen(tester, zoomAtFinger(image));
        // Close to the bottom of the photo, which ends at 300.
        await hand.doubleTap(const Offset(290, 290));
        final photo = photoRect(tester);
        expect(photo.size, const Size(1200, 600));
        expect(photo.bottom, moreOrLessEquals(400), reason: 'without a gap');
        expect(pixelAt(tester, const Offset(290, 370)).dy, closeTo(190, 1));
      });

      testWidgets('stops at maxScale', (tester) async {
        final image = await createPhoto(tester);
        final hand = Hand(tester);
        await pumpOnScreen(
          tester,
          PhotoViewCallbacks(
            onDoubleTap: zoomAtFinger(image).onDoubleTap,
            child: PhotoView(
              image: image,
              maxScale: const PhotoViewScale.covered(2),
            ),
          ),
        );
        await hand.doubleTap(finger);
        expect(photoRect(tester).size, const Size(800, 800));
      });

      testWidgets('does nothing while the image loads', (tester) async {
        final image = TestImageProvider();
        final hand = Hand(tester);
        final seen = <PhotoViewMetrics?>[];
        await pumpOnScreen(
          tester,
          PhotoViewCallbacks(
            onDoubleTap: (notification) => seen.add(notification.metrics),
            child: zoomAtFinger(image),
          ),
        );
        // The loading indicator never settles.
        await tester.tapAt(finger);
        await tester.pump(const Duration(milliseconds: 80));
        await tester.tapAt(finger);
        await tester.pump(kDoubleTapTimeout);
        expect(tester.takeException(), isNull);
        expect(seen, [null]);

        final loaded = await createImage(tester, width: 400, height: 400);
        image.completer.emitFrame(loaded);
        await tester.pumpAndSettle();
        expect(photoRect(tester), const Rect.fromLTWH(0, 0, 400, 400));
        await hand.doubleTap(finger);
        expect(photoRect(tester).size, const Size(1200, 1200));
      });
    });

    group('a menu on a long press', () {
      Future<(Hand, MenuGalleryState)> pumpMenuGallery(
        WidgetTester tester, {
        int photoHeight = 400,
        ValueChanged<PhotoViewTapUpNotification>? onTapUp,
      }) async {
        final gallery = MenuGallery([
          for (var i = 0; i < 3; i++)
            await createPhoto(tester, height: photoHeight),
        ]);
        await pumpOnScreen(
          tester,
          onTapUp == null
              ? gallery
              : PhotoViewCallbacks(onTapUp: onTapUp, child: gallery),
        );
        final state = tester.state<MenuGalleryState>(find.byType(MenuGallery));
        return (Hand(tester), state);
      }

      testWidgets('reaches the GestureDetector, whatever the callbacks are',
          (tester) async {
        final image = await createPhoto(tester);
        final hand = Hand(tester);
        final log = <String>[];
        await pumpOnScreen(
          tester,
          PhotoViewCallbacks(
            onTapDown: (_) => log.add('tap down'),
            onTapUp: (_) => log.add('tap up'),
            onTapCancel: (_) => log.add('tap cancel'),
            onDoubleTap: (_) => log.add('double tap'),
            onScaleStart: (_) => log.add('scale start'),
            onScaleUpdate: (_) => log.add('scale update'),
            onScaleEnd: (_) => log.add('scale end'),
            child: PhotoViewGallery(
              children: [
                GestureDetector(
                  onLongPress: () => log.add('long press'),
                  child: PhotoView(image: image),
                ),
              ],
            ),
          ),
        );
        await hand.longPress(center);
        expect(log, ['tap down', 'tap cancel', 'long press']);
      });

      testWidgets('opens the menu of the photo that is pressed',
          (tester) async {
        final (hand, _) = await pumpMenuGallery(tester);
        final finger = await hand.touch(center);
        await hand.wait(const Duration(milliseconds: 450));
        expect(find.text('Save photo 0'), findsNothing);
        await hand.wait(const Duration(milliseconds: 100));
        await tester.pumpAndSettle();
        expect(find.text('Save photo 0'), findsOneWidget);
        await hand.lift(finger);
        await tester.pumpAndSettle();
        await hand.tap(tester.getCenter(find.text('Save photo 0')));
        expect(find.text('Save photo 0'), findsNothing);

        await hand.drag(const Offset(350, 200), const Offset(-300, 0));
        await hand.longPress(const Offset(80, 120));
        expect(find.text('Save photo 1'), findsOneWidget);
      });

      testWidgets('opens the menu of a zoomed photo, which stays as it is',
          (tester) async {
        final (hand, state) = await pumpMenuGallery(tester);
        await hand.pinch(center);
        await hand.drag(center, const Offset(90, 40));
        final zoomed = photoRect(tester);
        expect(zoomed.width, greaterThan(700));
        await hand.longPress(const Offset(100, 100));
        expect(state.opened, [0]);
        expect(photoRect(tester), zoomed);
      });

      testWidgets('the photo can still be zoomed and panned', (tester) async {
        final (hand, state) = await pumpMenuGallery(tester);
        final pixel = pixelAt(tester, center);
        final fingers = await hand.spread(center);
        expect(photoRect(tester).width, moreOrLessEquals(800));
        expect(
          pixelAt(tester, center),
          within<Offset>(distance: 0.01, from: pixel),
        );
        await hand.release(fingers);

        for (final offset in const [Offset(-120, 0), Offset(0, 120)]) {
          final before = photoRect(tester).topLeft;
          await hand.drag(center, offset);
          expect(
            photoRect(tester).topLeft - before,
            within<Offset>(distance: 30, from: offset),
          );
        }
        // Slowly, for longer than a long press takes.
        final before = photoRect(tester).topLeft;
        final finger = await hand.touch(center);
        await hand.move({finger: const Offset(100, 0)}, steps: 125);
        await hand.lift(finger);
        await tester.pumpAndSettle();
        expect(photoRect(tester).left, greaterThan(before.dx + 70));
        expect(state.opened, isEmpty);
      });

      testWidgets('two fingers that rest on the photo open the menu too',
          (tester) async {
        for (final (wait, isOpened) in [(300, false), (600, true)]) {
          final (hand, state) = await pumpMenuGallery(tester);
          final left = await hand.touch(center - const Offset(40, 0));
          final right = await hand.touch(center + const Offset(40, 0));
          await hand.wait(Duration(milliseconds: wait));
          await hand.move({
            left: const Offset(-60, 0),
            right: const Offset(60, 0),
          });
          await hand.release((left, right));
          expect(state.opened, isOpened ? [0] : isEmpty);
          await tester.pumpWidget(const SizedBox());
        }
      });

      testWidgets('a double tap still zooms', (tester) async {
        final (hand, state) = await pumpMenuGallery(tester, photoHeight: 200);
        final start = photoRect(tester);
        expect(start.size, const Size(400, 200));
        await hand.doubleTap(const Offset(120, 250));
        expect(photoRect(tester).size, const Size(800, 400));
        await hand.doubleTap(const Offset(120, 250));
        expect(photoRect(tester), start);
        expect(state.opened, isEmpty);
      });

      testWidgets('a swipe still goes to the next photo', (tester) async {
        final (hand, state) = await pumpMenuGallery(tester);
        await hand.fling(const Offset(350, 200), const Offset(-150, 10), 1500);
        await tester.pumpAndSettle();
        await hand.longPress(center);
        expect(state.opened, [1]);
      });

      testWidgets('onTapUp still works', (tester) async {
        final taps = <int?>[];
        final (hand, state) = await pumpMenuGallery(
          tester,
          onTapUp: (notification) => taps.add(notification.pageIndex),
        );
        await hand.tap(center);
        expect(taps, [0]);
        await hand.pinch(center);
        await hand.tap(center);
        expect(taps, [0, 0]);
        expect(state.opened, isEmpty);
        await hand.longPress(center);
        expect(taps, [0, 0]);
        expect(state.opened, [0]);
      });

      testWidgets('onLongPressStart and the controller know the point',
          (tester) async {
        final image = await createPhoto(tester, height: 300);
        final controllers = [PhotoViewController(), PhotoViewController()];
        for (final controller in controllers) {
          addTearDown(controller.dispose);
        }
        Offset? point;
        final hand = Hand(tester);
        await pumpOnScreen(
          tester,
          // The photo does not start at the corner of the screen.
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 60, 0, 0),
            child: PhotoViewGallery.builder(
              itemCount: 2,
              itemBuilder: (context, index) {
                final controller = controllers[index];
                return GestureDetector(
                  onLongPressStart: (details) {
                    point =
                        controller.value?.localToChild(details.localPosition);
                  },
                  child: PhotoView(
                    image: image,
                    controller: controller,
                    rotateEnabled: true,
                  ),
                );
              },
            ),
          ),
          screen: const Size(420, 660),
        );
        const finger = Offset(150, 300);
        Future<void> expectPoint() async {
          point = null;
          await hand.longPress(finger);
          expect(
            point,
            within<Offset>(distance: 0.01, from: pixelAt(tester, finger)),
          );
        }

        await expectPoint();
        // In the units of the photo, which starts at (20, 210).
        expect(
          point,
          within<Offset>(distance: 0.01, from: const Offset(130, 90)),
        );

        await hand.pinch(const Offset(250, 400));
        await expectPoint();
        await hand.drag(center, const Offset(80, -60));
        await expectPoint();
        await hand.pinch(center, from: 160, turn: pi / 5);
        expect(controllers[0].value?.rotation, closeTo(pi / 5, 0.1));
        await expectPoint();
        await hand.drag(center, const Offset(-60, 90));
        await expectPoint();

        // On the next page too.
        await hand.doubleTap(center);
        await hand.drag(const Offset(380, 300), const Offset(-300, 0));
        expect(controllers[0].isAttached, isFalse);
        await hand.pinch(const Offset(250, 400), turn: -pi / 3);
        await expectPoint();
      });
    });

    group('going back when the fingers leave', () {
      /// A feed with a photo and a lot below it.
      Future<Hand> pumpFeed(WidgetTester tester) async {
        final image = await createPhoto(tester, height: 200);
        await pumpOnScreen(
          tester,
          ListView(
            children: [
              SizedBox(height: 300, child: feedPhoto(image)),
              const SizedBox(height: 2000),
            ],
          ),
        );
        return Hand(tester);
      }

      const start = Rect.fromLTWH(0, 50, 400, 200);

      testWidgets('goes back when both fingers have left', (tester) async {
        final hand = await pumpFeed(tester);
        expect(photoRect(tester), start);
        const fingers = Offset(260, 130);
        final (left, right) = await hand.spread(fingers, to: 240);
        expect(photoRect(tester).size, const Size(1200, 600));
        await hand.lift(left);
        // This one stays a bit longer, and moves.
        await hand.move({right: const Offset(10, 30)});
        await hand.wait(const Duration(milliseconds: 100));
        await hand.lift(right);
        await tester.pumpAndSettle();
        expect(photoRect(tester), start);
      });

      testWidgets('one finger still scrolls the feed', (tester) async {
        final hand = await pumpFeed(tester);
        await hand.drag(const Offset(200, 150), const Offset(10, -120));
        expect(photoRect(tester).top, lessThan(start.top - 90));
        expect(photoRect(tester).size, start.size);
        await hand.drag(const Offset(200, 50), const Offset(-10, 200));
        expect(photoRect(tester), start);

        // So fast that a photo that can be panned would take it.
        await hand.fling(
          const Offset(200, 190),
          const Offset(0, -160),
          5000,
        );
        expect(photoRect(tester).top, lessThan(start.top - 90));
        await tester.pumpAndSettle();
      });

      testWidgets('a double tap does not leave the photo zoomed',
          (tester) async {
        final hand = await pumpFeed(tester);
        await hand.doubleTap(const Offset(200, 150));
        expect(photoRect(tester), start);
      });
    });

    group('a fling that depends on the speed', () {
      const thrown = Offset(144, 0);

      /// Shows [photo], four times as big as the screen after a double tap.
      Future<Hand> pumpBigPhoto(WidgetTester tester, Widget photo) async {
        final fresh = KeyedSubtree(key: UniqueKey(), child: photo);
        await pumpOnScreen(tester, fresh);
        final hand = Hand(tester);
        await hand.doubleTap(center);
        expect(photoRect(tester).size, const Size(1600, 1600));
        return hand;
      }

      /// How far the photo goes on after [hand] throws it.
      Future<Offset> fling(
        WidgetTester tester,
        Hand hand,
        Offset offset,
        double speed,
      ) async {
        await hand.fling(center, offset, speed);
        final before = photoRect(tester).topLeft;
        await tester.pumpAndSettle();
        return photoRect(tester).topLeft - before;
      }

      testWidgets('by default, it always moves the photo by 100 px',
          (tester) async {
        final image = await createPhoto(tester, width: 1600, height: 1600);
        for (final (speed, distance) in [
          (500.0, 100.0),
          (1000.0, 100.0),
          (3000.0, 100.0),
          // This is not a fling.
          (300.0, 0.0),
        ]) {
          final hand = await pumpBigPhoto(tester, PhotoView(image: image));
          expect(
            await fling(tester, hand, thrown, speed),
            within<Offset>(distance: 0.01, from: Offset(distance, 0)),
            reason: '$speed px per second',
          );
        }
      });

      testWidgets('goes further when the finger is faster', (tester) async {
        final image = await createPhoto(tester, width: 1600, height: 1600);
        for (final speed in [200.0, 500.0, 1000.0, 2000.0]) {
          final hand = await pumpBigPhoto(tester, LongFling(image: image));
          expect(
            await fling(tester, hand, thrown, speed),
            within<Offset>(distance: 1, from: Offset(speed * 0.2, 0)),
            reason: '$speed px per second',
          );
        }
      });

      testWidgets('works in a gallery', (tester) async {
        final image = await createPhoto(tester, width: 1600, height: 1600);
        final hand = await pumpBigPhoto(
          tester,
          PhotoViewGallery(
            children: [LongFling(image: image), const SizedBox()],
          ),
        );
        expect(
          await fling(tester, hand, const Offset(0, -144), 2000),
          within<Offset>(distance: 1, from: const Offset(0, -400)),
        );
        expect(
          await fling(tester, hand, const Offset(-144, 0), 1000),
          within<Offset>(distance: 1, from: const Offset(-200, 0)),
        );
      });

      testWidgets('ignores the last finger of a pinch, which looks very fast',
          (tester) async {
        final image = await createPhoto(tester, width: 1600, height: 1600);
        final speeds = <double>[];
        Future<Offset> pinch(Widget photo) async {
          final hand = await pumpBigPhoto(
            tester,
            PhotoViewCallbacks(
              onScaleEnd: (notification) => speeds
                  .add(notification.details.velocity.pixelsPerSecond.distance),
              child: photo,
            ),
          );
          speeds.clear();
          final (left, right) =
              await hand.spread(center, from: 60, to: 260, steps: 10);
          await hand.lift(left);
          await hand.move({right: const Offset(10, 0)}, steps: 1);
          final before = photoRect(tester).center;
          await hand.lift(right);
          await tester.pumpAndSettle();
          return photoRect(tester).center - before;
        }

        expect(await pinch(LongFling(image: image)), Offset.zero);
        expect(speeds, hasLength(2));
        expect(speeds.last, greaterThan(800));
      });

      testWidgets('a photo past its limits still comes back', (tester) async {
        final image = await createPhoto(tester, width: 1600, height: 1600);
        final hand = await pumpBigPhoto(
          tester,
          PhotoViewCallbacks(
            // Past the limit, like a pinch that goes too far.
            onDoubleTap: (notification) =>
                notification.controller.jumpTo(scale: 1),
            child: LongFling(
              image: image,
              maxScale: const PhotoViewScale.covered(2),
            ),
          ),
        );
        await fling(tester, hand, thrown, 1000);
        expect(photoRect(tester).width, moreOrLessEquals(800));
      });
    });

    group('zooming with the wheel of the mouse', () {
      const pointer = Offset(300, 120);

      Future<void> turnWheel(WidgetTester tester, double dy) async {
        final mouse = TestPointer(1, PointerDeviceKind.mouse)..hover(pointer);
        await tester.sendEventToBinding(mouse.scroll(Offset(0, dy)));
        await tester.pumpAndSettle();
      }

      testWidgets('zooms at the pointer, within the limits', (tester) async {
        final image = await createPhoto(tester);
        for (final isInGallery in [false, true]) {
          final photo = WheelPhoto(key: UniqueKey(), image: image);
          await pumpOnScreen(
            tester,
            isInGallery
                ? PhotoViewGallery(children: [photo, const SizedBox()])
                : photo,
          );
          final pixel = pixelAt(tester, pointer);
          // Three clicks of a wheel.
          for (var i = 1; i <= 3; i++) {
            await turnWheel(tester, -60);
            final scale = exp(0.3 * i);
            expect(photoRect(tester).width, moreOrLessEquals(400 * scale));
            expect(
              pixelAt(tester, pointer),
              within<Offset>(distance: 0.001, from: pixel),
            );
          }
          await turnWheel(tester, -5000);
          expect(photoRect(tester).size, const Size(1600, 1600));
          await turnWheel(tester, 5000);
          expect(photoRect(tester), const Rect.fromLTWH(0, 0, 400, 400));
        }
      });

      testWidgets('a list around does not scroll', (tester) async {
        final image = await createPhoto(tester);
        await pumpOnScreen(
          tester,
          ListView(
            children: [
              SizedBox(height: 300, child: WheelPhoto(image: image)),
              const SizedBox(height: 2000),
            ],
          ),
        );
        await turnWheel(tester, -100);
        await turnWheel(tester, 60);
        expect(tester.getTopLeft(find.byType(PhotoView)).dy, 0);
        expect(photoRect(tester).width, greaterThan(300));
      });

      testWidgets('does nothing while the image loads', (tester) async {
        final image = TestImageProvider();
        await pumpOnScreen(tester, WheelPhoto(image: image));
        final mouse = TestPointer(1, PointerDeviceKind.mouse)..hover(pointer);
        await tester.sendEventToBinding(mouse.scroll(const Offset(0, -60)));
        expect(tester.takeException(), isNull);

        final loaded = await createImage(tester, width: 400, height: 400);
        image.completer.emitFrame(loaded);
        await tester.pumpAndSettle();
        expect(photoRect(tester), const Rect.fromLTWH(0, 0, 400, 400));
        await turnWheel(tester, -60);
        expect(photoRect(tester).width, greaterThan(500));
      });
    });

    group('a gap between the photos', () {
      testWidgets('is only there while swiping', (tester) async {
        final images = [
          for (var i = 0; i < 3; i++) await createPhoto(tester),
        ];
        final hand = Hand(tester);
        await pumpOnScreen(tester, galleryWithGap(images));
        const screen = Rect.fromLTWH(0, 0, 400, 400);
        final photos = find.byType(PhotoView);

        for (var page = 0; page < 2; page++) {
          // At rest, only one photo is there, on the whole screen.
          expect(tester.getRect(photos), screen);
          expect(photoRect(tester), screen);

          final finger = await hand.touch(const Offset(350, 200));
          await hand.move({finger: const Offset(-150, 0)});
          final left = tester.getRect(photos.first);
          final right = tester.getRect(photos.last);
          expect(left.right, inInclusiveRange(200, 300));
          expect(right.left - left.right, moreOrLessEquals(gap));
          await hand.move({finger: const Offset(-150, 0)});
          await hand.lift(finger);
          await tester.pumpAndSettle();
        }
        expect(tester.getRect(photos), screen);
      });

      testWidgets('is outside of the screen, because the gallery is wider',
          (tester) async {
        final images = [await createPhoto(tester)];
        for (final screen in const [Size(400, 700), Size(700, 400)]) {
          await pumpOnScreen(tester, galleryWithGap(images), screen: screen);
          expect(
            tester.getRect(find.byType(PhotoViewGallery)),
            Rect.fromLTRB(-10, 0, screen.width + 10, screen.height),
          );
          expect(tester.getRect(find.byType(PhotoView)), Offset.zero & screen);
        }
      });
    });

    group('a gallery that never ends', () {
      testWidgets('goes on forever, and backwards as well', (tester) async {
        final images = [
          for (var i = 0; i < 3; i++) await createPhoto(tester),
        ];
        final hand = Hand(tester);
        await pumpOnScreen(tester, EndlessGallery(images));
        int current() {
          final view = tester.widget<PhotoView>(find.byType(PhotoView));
          return images.indexOf(view.image!);
        }

        final seen = [current()];
        for (final dx in [300, 300, 300, 300, -300, -300, -300, -300, -300]) {
          await hand.drag(Offset(200 - dx / 2, 200), Offset(dx.toDouble(), 0));
          seen.add(current());
        }
        expect(seen, [0, 2, 1, 0, 2, 0, 1, 2, 0, 1]);

        final pages = tester.widget<PageView>(find.byType(PageView));
        pages.controller!.jumpToPage(1000000001);
        await tester.pumpAndSettle();
        expect(current(), 1000000001 % 3);
        await hand.drag(const Offset(350, 200), const Offset(-300, 0));
        expect(current(), 1000000002 % 3);
      });
    });

    group('a small photo that is not stretched', () {
      testWidgets('does the same as BoxFit.scaleDown', (tester) async {
        for (final (width, height) in [
          (100, 100),
          (300, 20),
          (400, 400),
          (800, 200),
          (300, 900),
          (1000, 1000),
        ]) {
          final image = await createPhoto(tester, width: width, height: height);
          await pumpOnScreen(tester, scaledDown(image));
          final size = Size(width.toDouble(), height.toDouble());
          final fitted = applyBoxFit(
            BoxFit.scaleDown,
            size,
            const Size(400, 400),
          );
          expect(
            photoRect(tester),
            rectMoreOrLessEquals(
              Rect.fromCenter(
                center: center,
                width: fitted.destination.width,
                height: fitted.destination.height,
              ),
              epsilon: 0.001,
            ),
          );
        }
      });

      testWidgets('it comes back to its size after it is pinched smaller',
          (tester) async {
        final image = await createPhoto(tester, width: 100, height: 100);
        final hand = Hand(tester);
        await pumpOnScreen(tester, scaledDown(image));
        await hand.pinch(center, from: 200, to: 60);
        expect(photoRect(tester).width, moreOrLessEquals(100));
      });
    });

    group('buttons in a custom child', () {
      testWidgets('by default, a button in a custom child waits 300 ms (#283)',
          (tester) async {
        final hand = Hand(tester);
        var presses = 0;
        final child = Center(
          child: IconButton(
            onPressed: () => presses++,
            icon: const Icon(Icons.lightbulb),
          ),
        );
        await pumpOnScreen(
          tester,
          Material(child: PhotoView.customChild(child: child)),
        );
        final finger = await hand.touch(center);
        await hand.wait(const Duration(milliseconds: 50));
        await hand.lift(finger);
        await hand.wait(const Duration(milliseconds: 299));
        expect(presses, 0);
        await hand.wait(const Duration(milliseconds: 1));
        expect(presses, 1);
        await tester.pumpAndSettle();
      });

      testWidgets('without the double tap, they do not wait, zoomed or not',
          (tester) async {
        final hand = Hand(tester);
        final log = <int>[];
        final child = Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            for (var i = 0; i < 3; i++)
              TextButton(onPressed: () => log.add(i), child: Text('$i')),
          ],
        );
        await pumpOnScreen(
          tester,
          Material(
            child: PhotoView.customChild(doubleTapEnabled: false, child: child),
          ),
        );
        Future<void> press(int button) async {
          final position = tester.getCenter(find.text('$button'));
          await hand.lift(await hand.touch(position));
          // It is pressed at once, before the next frame.
          expect(log.last, button);
          await tester.pumpAndSettle();
        }

        await press(0);
        await press(2);
        await press(2);
        await hand.pinch(center);
        await press(1);
        await press(1);
        expect(log, [0, 2, 2, 1, 1]);
      });
    });
  });

  testWidgets('can double tap to zoom at the finger (#82, #394, #558)',
      (tester) async {
    final controller = PhotoViewController();
    await pumpOnScreen(
      tester,
      PhotoViewCallbacks(
        onDoubleTap: (notification) {
          final controller = notification.controller;
          if (notification.metrics?.isZoomedIn ?? false) {
            controller.animateToScaleState(PhotoViewScaleState.initial);
          } else {
            controller.animateTo(
              scale: 3,
              focalPoint: notification.localPosition,
            );
          }
        },
        child: PhotoView.customChild(
          childSize: const Size(400, 400),
          controller: controller,
          child: child,
        ),
      ),
    );
    const finger = Offset(300, 100);
    final point = controller.value!.localToChild(finger);
    await doubleTapAt(tester, finger);
    expect(controller.value!.scale, 3);
    expect(
      controller.value!.localToChild(finger),
      within<Offset>(distance: 0.01, from: point),
    );
    await doubleTapAt(tester, finger);
    expect(controller.value!.scale, 1);
    expect(controller.value!.position, Offset.zero);
  });

  testWidgets('a photo can go back to its scale after a pinch (#486)',
      (tester) async {
    final controller = PhotoViewController();
    await pumpOnScreen(
      tester,
      PhotoViewCallbacks(
        onScaleEnd: (n) =>
            n.controller.animateToScaleState(PhotoViewScaleState.initial),
        child: PhotoView.customChild(
          childSize: const Size(200, 200),
          controller: controller,
          child: child,
        ),
      ),
    );
    final fingers = await pinch(tester, const Offset(150, 150));
    expect(controller.value!.scale, greaterThan(2.8));
    await lift(tester, fingers);
    expect(controller.value!.scale, 2);
    expect(controller.value!.position, Offset.zero);
  });

  testWidgets('a fling can go as far as the app wants (#195)', (tester) async {
    final controller = PhotoViewController();
    late Offset expected;
    await pumpOnScreen(
      tester,
      PhotoViewCallbacks(
        onScaleEnd: (n) {
          final velocity = n.details.velocity.pixelsPerSecond;
          expected = n.metrics.position + velocity * 0.2;
          n.controller.animateTo(position: expected, curve: Curves.decelerate);
        },
        child: PhotoView.customChild(
          childSize: const Size(400, 400),
          initialScale: const PhotoViewScale.absolute(9),
          controller: controller,
          child: child,
        ),
      ),
    );
    await tester.flingFrom(const Offset(200, 200), const Offset(60, 0), 3000);
    await tester.pumpAndSettle();
    expect(expected.dx, greaterThan(400));
    expect(controller.value!.position, expected);
  });

  testWidgets('a zoomed photo at its edge can be dismissed (#263)',
      (tester) async {
    final controller = PhotoViewController();
    var isDismissed = false;
    await pumpOnScreen(
      tester,
      PhotoViewGestureDetectorScope(
        axis: Axis.vertical,
        child: Dismissible(
          key: const ValueKey('dismissible'),
          direction: DismissDirection.vertical,
          onDismissed: (_) => isDismissed = true,
          child: PhotoViewGallery(
            children: [
              PhotoView.customChild(
                childSize: const Size(400, 400),
                controller: controller,
                child: child,
              ),
              const SizedBox(),
            ],
          ),
        ),
      ),
    );
    controller.jumpTo(scale: 2);
    Future<void> dragDown() async {
      final gesture = await tester.startGesture(const Offset(200, 50));
      for (var i = 0; i < 30; i++) {
        await gesture.moveBy(const Offset(1, 10));
        await tester.pump(const Duration(milliseconds: 16));
      }
      await gesture.up();
      await tester.pumpAndSettle();
    }

    await dragDown();
    expect(isDismissed, isFalse);
    expect(controller.value!.position.dy, 200);
    await dragDown();
    expect(isDismissed, isTrue);
  });

  testWidgets('taps in the child do not wait without double taps (#283)',
      (tester) async {
    var taps = 0;
    await pumpOnScreen(
      tester,
      PhotoView.customChild(
        doubleTapEnabled: false,
        child: GestureDetector(onTap: () => taps++, child: child),
      ),
    );
    await tester.tapAt(const Offset(200, 200));
    expect(taps, 1);
  });

  testWidgets('an overlay goes with its page and does not zoom (#407)',
      (tester) async {
    final controller = PhotoViewController();
    await pumpOnScreen(
      tester,
      PhotoViewGallery(
        children: [
          Stack(
            children: [
              PhotoView.customChild(
                controller: controller,
                child: child,
              ),
              const Positioned(
                left: 10,
                top: 10,
                child: Text('caption'),
              ),
            ],
          ),
          const SizedBox(),
        ],
      ),
    );
    final before = tester.getRect(find.text('caption'));
    controller.jumpTo(scale: 4);
    await tester.pump();
    expect(tester.getRect(find.text('caption')), before);
    controller.reset();
    final gesture = await tester.startGesture(const Offset(300, 200));
    for (var i = 0; i < 10; i++) {
      await gesture.moveBy(const Offset(-10, 0));
      await tester.pump(const Duration(milliseconds: 16));
    }
    final after = tester.getRect(find.text('caption'));
    expect(after.left, lessThan(before.left - 60));
    await gesture.up();
    await tester.pumpAndSettle();
  });

  testWidgets('can loop forever (#378)', (tester) async {
    final pages = PageController(initialPage: 3000);
    await pumpOnScreen(
      tester,
      PhotoViewGallery.builder(
        controller: pages,
        itemBuilder: (context, index) => PhotoView.customChild(
          child: Text('photo ${index % 3}'),
        ),
      ),
    );
    final seen = <String?>[];
    for (var i = 0; i < 4; i++) {
      seen.add(tester.widget<Text>(find.byType(Text)).data);
      await tester.dragFrom(const Offset(350, 200), const Offset(-300, 0));
      await tester.pumpAndSettle();
    }
    expect(seen, ['photo 0', 'photo 1', 'photo 2', 'photo 0']);
  });

  testWidgets('each page has its own options (#367)', (tester) async {
    final pages = PageController();
    await pumpOnScreen(
      tester,
      PhotoViewGallery.builder(
        controller: pages,
        itemCount: 2,
        itemBuilder: (context, index) => PhotoView(
          image: TestImageProvider(),
          strictScale: index == 1,
          unboundedPan: index == 0,
          loadingBuilder: (context, progress) => Text('loading page $index'),
        ),
      ),
    );
    expect(find.text('loading page 0'), findsOneWidget);
    pages.jumpToPage(1);
    await tester.pump();
    expect(find.text('loading page 1'), findsOneWidget);
  });

  testWidgets('can have a gap between the photos (#42)', (tester) async {
    const gap = 20.0;
    final pages = PageController(viewportFraction: 1 + gap / 400);
    await pumpOnScreen(
      tester,
      PhotoViewGallery.builder(
        controller: pages,
        itemCount: 3,
        itemBuilder: (context, index) => Padding(
          padding: const EdgeInsets.symmetric(horizontal: gap / 2),
          child: PhotoView.customChild(
            child: SizedBox.expand(key: ValueKey(index)),
          ),
        ),
      ),
    );
    Rect rect(int index) =>
        tester.getRect(find.byKey(ValueKey(index), skipOffstage: false));
    expect(rect(0).left, closeTo(0, 0.01));
    expect(rect(0).width, closeTo(400, 0.01));
    final gesture = await tester.startGesture(const Offset(350, 200));
    for (var i = 0; i < 13; i++) {
      await gesture.moveBy(const Offset(-20, 0));
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(rect(1).left - rect(0).right, closeTo(gap, 0.01));
    await gesture.up();
    await tester.pumpAndSettle();
    expect(rect(1).left, closeTo(0, 0.01));
  });

  testWidgets('a mouse wheel can zoom at the pointer (#481)', (tester) async {
    final controller = PhotoViewController();
    await pumpOnScreen(
      tester,
      Listener(
        onPointerSignal: (event) {
          if (event is! PointerScrollEvent) return;
          final metrics = controller.value!;
          controller.jumpTo(
            scale: (metrics.scale * math.exp(-event.scrollDelta.dy / 200))
                .clamp(metrics.minScale, metrics.maxScale),
            focalPoint: event.localPosition,
          );
        },
        child: PhotoView.customChild(
          childSize: const Size(400, 400),
          minScale: const PhotoViewScale.contained(),
          controller: controller,
          child: child,
        ),
      ),
    );
    const point = Offset(300, 100);
    final pixel = controller.value!.localToChild(point);
    final mouse = TestPointer(1, PointerDeviceKind.mouse)..hover(point);
    await tester.sendEventToBinding(mouse.scroll(const Offset(0, -100)));
    expect(controller.value!.scale, closeTo(math.exp(0.5), 1e-6));
    expect(
      controller.value!.localToChild(point),
      within<Offset>(distance: 1e-6, from: pixel),
    );
  });

  testWidgets('a scale of the app can leave a small image as it is (#566)',
      (tester) async {
    Future<double> scaleOf(double width) async {
      final image = await createImage(tester, width: width.toInt());
      final controller = PhotoViewController();
      await pumpOnScreen(
        tester,
        PhotoView(
          image: TestImageProvider.loaded(image),
          initialScale: const ScaleDown(),
          controller: controller,
        ),
      );
      return controller.value!.scale;
    }

    expect(await scaleOf(800), 0.5);
    expect(await scaleOf(100), 1);
  });

  testWidgets('a controller knows the limits of the scale (#550)',
      (tester) async {
    final controller = PhotoViewController();
    await pumpOnScreen(
      tester,
      PhotoView.customChild(
        controller: controller,
        childSize: const Size(200, 400),
        minScale: const PhotoViewScale.covered(),
        maxScale: const PhotoViewScale.covered(3),
        child: child,
      ),
    );
    expect(controller.value!.minScale, 2);
    expect(controller.value!.initialScale, 2);
    expect(controller.value!.maxScale, 6);
  });
}

class HidingAppBar extends StatefulWidget {
  const HidingAppBar(this.photos, {super.key});

  final List<Widget> photos;

  @override
  State<HidingAppBar> createState() => _HidingAppBarState();
}

class _HidingAppBarState extends State<HidingAppBar> {
  final _zoomedPages = <int>{};
  int _page = 0;

  List<Widget> get photos => widget.photos;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      // The photo does not move when the app bar goes away.
      extendBodyBehindAppBar: true,
      appBar: _zoomedPages.contains(_page) ? null : AppBar(),
      body: PhotoViewCallbacks(
        onTransformChanged: (notification) {
          final page = notification.pageIndex!;
          final isZoomedIn = notification.metrics.isZoomedIn;
          if (isZoomedIn == _zoomedPages.contains(page)) return;
          setState(() {
            isZoomedIn ? _zoomedPages.add(page) : _zoomedPages.remove(page);
          });
        },
        child: PhotoViewGallery(
          onPageChanged: (index) => setState(() => _page = index),
          children: photos,
        ),
      ),
    );
  }
}

class MenuGallery extends StatefulWidget {
  const MenuGallery(this.images, {super.key});

  final List<ImageProvider> images;

  @override
  State<MenuGallery> createState() => MenuGalleryState();
}

class MenuGalleryState extends State<MenuGallery> {
  /// The photos whose menu was opened.
  final opened = <int>[];

  List<ImageProvider> get images => widget.images;

  void openMenu(ImageProvider image) {
    final index = images.indexOf(image);
    opened.add(index);
    showModalBottomSheet<void>(
      context: context,
      builder: (context) => ListTile(
        title: Text('Save photo $index'),
        onTap: () => Navigator.pop(context),
      ),
    ).ignore();
  }

  @override
  Widget build(BuildContext context) {
    return PhotoViewGallery.builder(
      itemCount: images.length,
      itemBuilder: (context, index) => GestureDetector(
        onLongPress: () => openMenu(images[index]),
        child: PhotoView(image: images[index]),
      ),
    );
  }
}

class LongFling extends StatefulWidget {
  const LongFling({
    required this.image,
    this.maxScale,
    super.key,
  });

  final ImageProvider image;

  final PhotoViewScale? maxScale;

  @override
  State<LongFling> createState() => _LongFlingState();
}

class _LongFlingState extends State<LongFling> {
  ImageProvider get image => widget.image;

  DateTime _lastPinch = DateTime(0);

  void _handleScaleUpdate(PhotoViewScaleUpdateNotification notification) {
    if (notification.details.pointerCount > 1) _lastPinch = DateTime.now();
  }

  void _handleScaleEnd(PhotoViewScaleEndNotification notification) {
    final details = notification.details;
    final metrics = notification.metrics;
    final isPinch = details.pointerCount > 0 ||
        DateTime.now().difference(_lastPinch).inMilliseconds < 100;
    final isWithinLimits =
        metrics.scale >= metrics.minScale && metrics.scale <= metrics.maxScale;
    if (isPinch || !isWithinLimits) return;
    notification.controller.animateTo(
      position: metrics.position + details.velocity.pixelsPerSecond * 0.2,
      duration: const Duration(milliseconds: 600),
      curve: Curves.decelerate,
    );
  }

  @override
  Widget build(BuildContext context) {
    return PhotoViewCallbacks(
      onScaleUpdate: _handleScaleUpdate,
      onScaleEnd: _handleScaleEnd,
      child: PhotoView(
        image: image,
        maxScale:
            widget.maxScale ?? const PhotoViewScale.absolute(double.infinity),
      ),
    );
  }
}

class WheelPhoto extends StatefulWidget {
  const WheelPhoto({required this.image, super.key});

  final ImageProvider image;

  @override
  State<WheelPhoto> createState() => _WheelPhotoState();
}

class _WheelPhotoState extends State<WheelPhoto> {
  final _controller = PhotoViewController();

  ImageProvider get image => widget.image;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _handlePointerSignal(PointerSignalEvent event) {
    if (event is! PointerScrollEvent) return;
    GestureBinding.instance.pointerSignalResolver.register(
      event,
      (_) => _zoom(event),
    );
  }

  void _zoom(PointerScrollEvent event) {
    final metrics = _controller.value;
    if (metrics == null) return;
    _controller.jumpTo(
      scale: (metrics.scale * exp(-event.scrollDelta.dy / 200))
          .clamp(metrics.minScale, metrics.maxScale),
      focalPoint: event.localPosition,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerSignal: _handlePointerSignal,
      child: PhotoView(
        image: image,
        controller: _controller,
        minScale: const PhotoViewScale.contained(),
        maxScale: const PhotoViewScale.covered(4),
      ),
    );
  }
}

class EndlessGallery extends StatefulWidget {
  const EndlessGallery(this.images, {super.key});

  final List<ImageProvider> images;

  @override
  State<EndlessGallery> createState() => _EndlessGalleryState();
}

class _EndlessGalleryState extends State<EndlessGallery> {
  late final _pages = PageController(initialPage: images.length * 1000);

  List<ImageProvider> get images => widget.images;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return PhotoViewGallery.builder(
      controller: _pages,
      itemBuilder: (context, index) => PhotoView(
        image: images[index % images.length],
      ),
    );
  }
}

class ScaleDown extends PhotoViewScale {
  const ScaleDown();

  @override
  double resolve({required Size viewportSize, required Size childSize}) {
    final contained = const PhotoViewScale.contained()
        .resolve(viewportSize: viewportSize, childSize: childSize);
    return min(1, contained);
  }
}

/// Touches the screen like a person does.
///
/// There is an event every 8 milliseconds, taps are a bit shaky, and two
/// fingers do not leave at the same moment.
class Hand {
  Hand(this.tester);

  static const _step = Duration(milliseconds: 8);

  final WidgetTester tester;
  Duration _now = Duration.zero;

  Future<TestGesture> touch(Offset position) async {
    final finger = await tester.createGesture();
    await finger.down(position, timeStamp: _now);
    return finger;
  }

  /// Moves each finger by its offset, at 500 pixels per second if there are no
  /// [steps].
  Future<void> move(Map<TestGesture, Offset> fingers, {int? steps}) async {
    final count = steps ??
        [for (final offset in fingers.values) (offset.distance / 4).ceil()]
            .reduce((a, b) => a > b ? a : b);
    for (var i = 0; i < count; i++) {
      _now += _step;
      for (final MapEntry(key: finger, value: offset) in fingers.entries) {
        await finger.moveBy(offset / count.toDouble(), timeStamp: _now);
      }
      await tester.pump(_step);
    }
  }

  Future<void> wait(Duration duration) async {
    _now += duration;
    await tester.pump(duration);
  }

  Future<void> lift(TestGesture finger) => finger.up(timeStamp: _now);

  /// Waits until nothing moves. The next touch is a moment later.
  Future<void> settle() async {
    await tester.pumpAndSettle();
    _now += const Duration(seconds: 1);
  }

  /// Drags with one finger, which stops before it leaves.
  Future<void> drag(Offset from, Offset offset) async {
    final finger = await touch(from);
    await move({finger: offset});
    await wait(const Duration(milliseconds: 100));
    await lift(finger);
    await settle();
  }

  /// Throws with one finger, at [speed] pixels per second.
  Future<void> fling(Offset from, Offset offset, double speed) async {
    final finger = await touch(from);
    final step = speed * _step.inMicroseconds / Duration.microsecondsPerSecond;
    await move({finger: offset}, steps: (offset.distance / step).round());
    await lift(finger);
  }

  Future<void> _touchShortly(Offset position) async {
    final finger = await touch(position);
    await finger.moveBy(const Offset(1, 0.5), timeStamp: _now += _step);
    await wait(const Duration(milliseconds: 40));
    await finger.moveBy(const Offset(-2, 1), timeStamp: _now += _step);
    await lift(finger);
  }

  Future<void> tap(Offset position) async {
    await _touchShortly(position);
    await settle();
    // It could be a double tap until then.
    await wait(kDoubleTapTimeout);
    await settle();
  }

  Future<void> doubleTap(Offset position) async {
    await _touchShortly(position);
    await wait(const Duration(milliseconds: 80));
    await _touchShortly(position);
    await settle();
    await wait(kDoubleTapTimeout);
  }

  /// Stays on [position] with a finger that is not perfectly still.
  Future<void> longPress(Offset position) async {
    final finger = await touch(position);
    for (var i = 0; i < 8; i++) {
      final shake = Offset(i.isEven ? 1 : -1, 0);
      await finger.moveBy(shake, timeStamp: _now);
      await wait(const Duration(milliseconds: 100));
    }
    await lift(finger);
    await settle();
  }

  /// Puts two fingers around [center] and moves them apart, and around it by
  /// [turn] radians.
  Future<(TestGesture, TestGesture)> spread(
    Offset center, {
    double from = 80,
    double to = 160,
    double turn = 0,
    int steps = 25,
  }) async {
    Offset arm(double t) {
      return Offset.fromDirection(turn * t, (from + (to - from) * t) / 2);
    }

    final left = await touch(center - arm(0));
    await wait(_step);
    final right = await touch(center + arm(0));
    for (var i = 1; i <= steps; i++) {
      _now += _step;
      await left.moveTo(center - arm(i / steps), timeStamp: _now);
      await right.moveTo(center + arm(i / steps), timeStamp: _now);
      await tester.pump(_step);
    }
    return (left, right);
  }

  /// Lifts the fingers. The second one still moves a bit.
  Future<void> release((TestGesture, TestGesture) fingers) async {
    final (left, right) = fingers;
    await lift(left);
    await right.moveBy(const Offset(2, 0), timeStamp: _now += _step);
    await tester.pump(_step);
    await lift(right);
    await settle();
  }

  Future<void> pinch(
    Offset center, {
    double from = 80,
    double to = 160,
    double turn = 0,
  }) async {
    await release(await spread(center, from: from, to: to, turn: turn));
  }
}

import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:photo_view/photo_view.dart';

import 'helpers/pump.dart';
import 'helpers/test_image_provider.dart';

const center = Offset(200, 200);

void main() {
  late PhotoViewController controller;
  late PageController pages;
  setUp(() {
    controller = PhotoViewController();
    pages = PageController();
  });

  Widget page(
    int index, {
    Size childSize = const Size(200, 200),
    double? initialScale,
    AlignmentGeometry alignment = Alignment.center,
    bool wantKeepAlive = false,
  }) {
    return PhotoView.customChild(
      childSize: childSize,
      controller: index == 0 ? controller : null,
      initialScale: initialScale == null
          ? const PhotoViewScale.contained()
          : PhotoViewScale.absolute(initialScale),
      alignment: alignment,
      wantKeepAlive: wantKeepAlive,
      child: SizedBox.expand(key: ValueKey('page $index')),
    );
  }

  Widget gallery(
    Widget Function(int index) page, {
    Axis scrollDirection = Axis.horizontal,
  }) {
    return PhotoViewGallery.builder(
      controller: pages,
      scrollDirection: scrollDirection,
      itemCount: 3,
      itemBuilder: (context, index) => page(index),
    );
  }

  /// Drags in small steps, like a finger does.
  Future<void> dragSlowly(
    WidgetTester tester,
    Offset offset, {
    Offset from = center,
    PointerDeviceKind kind = PointerDeviceKind.touch,
  }) async {
    final gesture = await tester.startGesture(from, kind: kind);
    final steps = (offset.distance / 4).ceil();
    for (var i = 0; i < steps; i++) {
      await gesture.moveBy(offset / steps.toDouble());
      await tester.pump(const Duration(milliseconds: 16));
    }
    // Without any velocity.
    await tester.pump(const Duration(seconds: 1));
    await gesture.up();
    await tester.pumpAndSettle();
  }

  group('a photo that fits', () {
    testWidgets('leaves every swipe to the page (#541, #383, #345, #223)',
        (tester) async {
      for (final width in [320.0, 360.0, 392.7272727, 411.4285714]) {
        for (final side in [533.0, 1023.0, 1079.0, 1333.0]) {
          pages = PageController();
          await pumpOnScreen(
            tester,
            KeyedSubtree(
              key: UniqueKey(),
              child: gallery((index) => page(index, childSize: Size(side, 90))),
            ),
            screen: Size(width, 700),
          );
          await dragSlowly(
            tester,
            Offset(-width * 0.7, 0),
            from: Offset(width * 0.9, 300),
          );
          expect(pages.page, 1, reason: '$side in $width');
        }
      }
    });

    testWidgets('leaves the fastest flicks to the page (#541, #220)',
        (tester) async {
      await pumpOnScreen(tester, gallery(page));
      for (final step in [60.0, 120.0]) {
        pages.jumpToPage(0);
        await tester.pumpAndSettle();
        final gesture = await tester.startGesture(const Offset(350, 200));
        for (var i = 0; i < 300 / step; i++) {
          await gesture.moveBy(
            Offset(-step, 0),
            timeStamp: Duration(milliseconds: 8 * (i + 1)),
          );
        }
        await gesture.up(timeStamp: const Duration(milliseconds: 50));
        await tester.pumpAndSettle();
        expect(pages.page, 1, reason: '$step');
      }
    });

    for (final (name, step) in [('slow', 5.0), ('fast', 60.0)]) {
      testWidgets('leaves a $name vertical drag to a Dismissible around (#220)',
          (tester) async {
        var isDismissed = false;
        await pumpOnScreen(
          tester,
          Dismissible(
            key: const ValueKey('dismissible'),
            direction: DismissDirection.vertical,
            onDismissed: (_) => isDismissed = true,
            child: gallery(page),
          ),
        );
        final finger = await tester.startGesture(const Offset(200, 100));
        for (var i = 1; i <= 240 / step; i++) {
          await finger.moveBy(
            Offset(0, step),
            timeStamp: Duration(milliseconds: 8 * i),
          );
        }
        await finger.up();
        await tester.pumpAndSettle();
        expect(isDismissed, isTrue);
      });
    }
  });

  group('a zoomed photo', () {
    testWidgets(
        'takes taps and double taps from a shaky finger '
        '(#436, #395, #540, #216, #504, #311, #252)', (tester) async {
      var taps = 0;
      await pumpOnScreen(
        tester,
        PhotoViewCallbacks(onTapUp: (_) => taps++, child: gallery(page)),
      );
      Future<void> shakyTap() async {
        final gesture = await tester.startGesture(center);
        await gesture.moveBy(const Offset(1, 0.5));
        await gesture.moveBy(const Offset(-3, 1));
        await gesture.up();
      }

      controller.jumpTo(scale: 4);
      await shakyTap();
      await tester.pumpAndSettle(kDoubleTapTimeout);
      expect(taps, 1);
      expect(controller.value?.position, Offset.zero);

      await shakyTap();
      await tester.pump(const Duration(milliseconds: 60));
      await shakyTap();
      await tester.pumpAndSettle();
      expect(controller.value?.scale, 2);
      await tester.pump(kDoubleTapTimeout);
    });

    testWidgets('pans, and gives the page the next drag at the edge',
        (tester) async {
      await pumpOnScreen(tester, gallery(page));
      controller.jumpTo(scale: 4);
      await dragSlowly(tester, const Offset(-250, 0));
      expect(pages.page, 0);
      expect(controller.value?.position, const Offset(-200, 0));

      await dragSlowly(tester, const Offset(-250, 0));
      expect(pages.page, 1);
    });

    testWidgets('at the edge does not care about the first pixel',
        (tester) async {
      await pumpOnScreen(tester, gallery(page));
      controller.jumpTo(scale: 4, position: const Offset(-200, 0));
      final gesture = await tester.startGesture(const Offset(350, 200));
      // To the other side.
      await gesture.moveBy(const Offset(0.5, 0));
      for (var i = 0; i < 75; i++) {
        await gesture.moveBy(const Offset(-4, 0));
        await tester.pump(const Duration(milliseconds: 16));
      }
      await gesture.up();
      await tester.pumpAndSettle();
      expect(pages.page, 1);
    });

    testWidgets('pans vertically at a horizontal edge (#560)', (tester) async {
      await pumpOnScreen(tester, gallery(page));
      controller.jumpTo(scale: 4, position: const Offset(-200, 0));
      for (final direction in const [Offset(-60, 150), Offset(-100, 130)]) {
        controller.jumpTo(position: const Offset(-200, 0));
        await dragSlowly(tester, direction);
        expect(pages.page, 0);
        expect(controller.value?.position.dy, greaterThan(80));
      }
    });

    testWidgets('pans with any alignment (#279, #219)', (tester) async {
      for (final alignment in [
        Alignment.centerLeft,
        Alignment.centerRight,
        Alignment.topCenter,
      ]) {
        pages = PageController();
        controller = PhotoViewController();
        await pumpOnScreen(
          tester,
          KeyedSubtree(
            key: UniqueKey(),
            child: gallery((index) => page(index, alignment: alignment)),
          ),
        );
        controller.jumpTo(scale: 4);
        final direction = alignment == Alignment.centerRight ? 1.0 : -1.0;
        await dragSlowly(tester, Offset(100 * direction, 0));
        expect(pages.page, 0, reason: '$alignment');
        expect(controller.value?.position.dx, isNot(0));
      }
    });

    testWidgets('pans when it is turned', (tester) async {
      await pumpOnScreen(
        tester,
        gallery((index) => page(index, childSize: const Size(100, 400))),
      );
      // It is wide now, and does not fit.
      controller.jumpTo(rotation: math.pi / 2, scale: 2);
      await dragSlowly(tester, const Offset(-150, 0));
      expect(pages.page, 0);
      expect(controller.value?.position.dx, lessThan(-100));
    });

    testWidgets('pans when the widget around it is turned', (tester) async {
      await pumpOnScreen(
        tester,
        gallery((index) => RotatedBox(quarterTurns: 1, child: page(index))),
      );
      controller.jumpTo(scale: 4);
      await dragSlowly(tester, const Offset(-150, 0));
      expect(pages.page, 0);
      expect(controller.value?.position.dy, greaterThan(100));
      expect(controller.value?.position.dx, 0);
    });

    testWidgets('pans with a trackpad', (tester) async {
      await pumpOnScreen(tester, gallery(page));
      controller.jumpTo(scale: 4);
      Future<void> swipe() async {
        final trackpad = await tester.createGesture(
          kind: PointerDeviceKind.trackpad,
        );
        await trackpad.panZoomStart(center);
        for (var i = 1; i <= 60; i++) {
          await trackpad.panZoomUpdate(center, pan: Offset(-4.0 * i, 0));
          await tester.pump(const Duration(milliseconds: 16));
        }
        await tester.pump(const Duration(seconds: 1));
        await trackpad.panZoomEnd();
        await tester.pumpAndSettle();
      }

      await swipe();
      expect(pages.page, 0);
      expect(controller.value?.position, const Offset(-200, 0));
      await swipe();
      expect(pages.page, 1);
    });

    testWidgets('pans with the touch slop of the device', (tester) async {
      await pumpOnScreen(
        tester,
        Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              gestureSettings: const DeviceGestureSettings(touchSlop: 6),
            ),
            child: gallery(page),
          ),
        ),
      );
      controller.jumpTo(scale: 4);
      await dragSlowly(tester, const Offset(-100, 0));
      expect(pages.page, 0);
      expect(controller.value?.position.dx, lessThan(-80));
    });

    testWidgets('can be pinched from any place', (tester) async {
      await pumpOnScreen(tester, gallery(page));
      await lift(tester, await pinch(tester, center));
      expect(controller.value?.scale, greaterThan(3));
      expect(pages.page, 0);
    });

    testWidgets('pans as easily up as sideways', (tester) async {
      Future<double> deadZone(Offset step) async {
        final controller = PhotoViewController();
        await pumpOnScreen(
          tester,
          PhotoViewGallery(
            key: UniqueKey(),
            children: [
              PhotoView.customChild(
                controller: controller,
                childSize: const Size(200, 200),
                child: child,
              ),
              const SizedBox(),
            ],
          ),
        );
        controller.jumpTo(scale: 8);
        await tester.pump();
        final gesture = await tester.startGesture(const Offset(200, 200));
        var moved = 0.0;
        while (controller.value!.position == Offset.zero && moved < 100) {
          await gesture.moveBy(step);
          moved += step.distance;
        }
        await gesture.up();
        await tester.pumpAndSettle();
        return moved;
      }

      expect(await deadZone(const Offset(-3, 0)), lessThan(25));
      expect(await deadZone(const Offset(1, -3)), lessThan(25));
    });

    testWidgets('a slider in a zoomed page can be dragged slowly',
        (tester) async {
      var value = 0.5;
      final controller = PhotoViewController();
      await pumpOnScreen(
        tester,
        PhotoViewGallery(
          children: [
            PhotoView.customChild(
              controller: controller,
              childSize: const Size(400, 400),
              child: Material(
                child: Center(
                  child: StatefulBuilder(
                    builder: (context, setState) => Slider(
                      value: value,
                      onChanged: (v) => setState(() => value = v),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(),
          ],
        ),
      );
      controller.jumpTo(scale: 1.5);
      await tester.pump();
      final gesture = await tester.startGesture(const Offset(200, 200));
      for (var i = 0; i < 30; i++) {
        await gesture.moveBy(const Offset(3, 0));
        await tester.pump(const Duration(milliseconds: 16));
      }
      await gesture.up();
      await tester.pumpAndSettle();
      await tester.pump(kDoubleTapTimeout);
      expect(controller.value!.position, Offset.zero);
      expect(value, greaterThan(0.6));
    });
  });

  group('scope', () {
    testWidgets('follows the direction of the gallery (#183)', (tester) async {
      await pumpOnScreen(tester, gallery(page));
      await pumpOnScreen(
        tester,
        gallery(page, scrollDirection: Axis.vertical),
      );
      controller.jumpTo(scale: 4);
      await dragSlowly(tester, const Offset(0, -100));
      expect(pages.page, 0);
      expect(controller.value?.position.dy, lessThan(-80));
    });

    testWidgets('adds up with the ones around', (tester) async {
      var isDismissed = false;
      await pumpOnScreen(
        tester,
        PhotoViewGestureDetectorScope(
          axis: Axis.vertical,
          child: Dismissible(
            key: const ValueKey('dismissible'),
            direction: DismissDirection.vertical,
            onDismissed: (_) => isDismissed = true,
            child: gallery(page),
          ),
        ),
      );
      controller.jumpTo(scale: 4);
      await dragSlowly(tester, const Offset(0, 150));
      expect(controller.value?.position.dy, greaterThan(100));
      await dragSlowly(tester, const Offset(150, 0));
      expect(controller.value?.position.dx, greaterThan(100));
      expect(isDismissed, isFalse);

      controller.reset();
      await tester.flingFrom(center, const Offset(0, 150), 2000);
      await tester.pumpAndSettle();
      expect(isDismissed, isTrue);
    });

    testWidgets('a zoomed photo pans in a gallery that is scaled up',
        (tester) async {
      final controller = PhotoViewController();
      final pages = PageController();
      await pumpOnScreen(
        tester,
        FittedBox(
          child: SizedBox.square(
            dimension: 320, // Shown at 400: 1.25 times bigger.
            child: PhotoViewGallery(
              controller: pages,
              children: [
                PhotoView.customChild(
                  controller: controller,
                  childSize: const Size(200, 200),
                  child: child,
                ),
                const SizedBox(),
              ],
            ),
          ),
        ),
      );
      controller.jumpTo(scale: 8);
      await tester.pump();
      final gesture = await tester.startGesture(const Offset(200, 200));
      for (var i = 0; i < 50; i++) {
        await gesture.moveBy(const Offset(-3, 0));
        await tester.pump(const Duration(milliseconds: 16));
      }
      final page = pages.page;
      await gesture.up();
      await tester.pumpAndSettle();
      expect(page, 0);
      expect(controller.value!.position.dx, lessThan(-50));
    });

    testWidgets('a scope can be around a sliver', (tester) async {
      await pumpOnScreen(
        tester,
        CustomScrollView(
          slivers: [
            PhotoViewGestureDetectorScope(
              axis: Axis.vertical,
              child: SliverList.list(
                children: const [
                  SizedBox(
                    height: 300,
                    child: PhotoView.customChild(
                      childSize: Size(200, 200),
                      child: child,
                    ),
                  ),
                  SizedBox(height: 1000),
                ],
              ),
            ),
          ],
        ),
      );
      final gesture = await tester.startGesture(const Offset(200, 200));
      await gesture.moveBy(const Offset(0, -3));
      expect(tester.takeException(), isNull);
      await gesture.up();
      await tester.pumpAndSettle();
    });
  });

  group('pages', () {
    testWidgets('can be any widget (#407)', (tester) async {
      await pumpOnScreen(
        tester,
        PhotoViewGallery(
          children: [
            Stack(children: [page(0), const Text('caption')]),
            const Text('not a photo'),
          ],
        ),
      );
      expect(find.text('caption'), findsOneWidget);
      await dragSlowly(tester, const Offset(-300, 0));
      expect(find.text('not a photo'), findsOneWidget);
    });

    testWidgets('can be endless, or end when the builder says (#378)',
        (tester) async {
      await pumpOnScreen(
        tester,
        PhotoViewGallery.builder(
          controller: pages,
          itemBuilder: (context, index) => index < 5 ? page(index) : null,
        ),
      );
      pages.jumpToPage(4);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('page 4')), findsOneWidget);
      await dragSlowly(tester, const Offset(-300, 0));
      expect(pages.page, 4);
    });

    testWidgets('know their index at any level', (tester) async {
      final seen = <String>[];
      await pumpOnScreen(
        tester,
        PhotoViewCallbacks(
          onTapUp: (n) => seen.add('gallery ${n.pageIndex}'),
          child: gallery(
            (index) => PhotoViewCallbacks(
              onTapUp: (n) => seen.add('page ${n.pageIndex}'),
              child: page(index),
            ),
          ),
        ),
      );
      pages.jumpToPage(2);
      await tester.pumpAndSettle();
      await tester.tapAt(center);
      await tester.pumpAndSettle(kDoubleTapTimeout);
      expect(seen, ['page 2', 'gallery 2']);
    });

    testWidgets('come back as their controller remembers', (tester) async {
      await pumpOnScreen(tester, gallery(page));
      controller.jumpTo(scale: 5, position: const Offset(100, 50));
      pages.jumpToPage(2);
      await tester.pumpAndSettle();
      expect(controller.isAttached, isFalse);
      pages.jumpToPage(0);
      await tester.pumpAndSettle();
      expect(controller.value?.scale, 5);
      final rect = tester.getRect(find.byKey(const ValueKey('page 0')));
      expect(rect.center, center + const Offset(100, 50));
      expect(rect.width, 1000);
    });

    testWidgets('are let go when wantKeepAlive is turned off', (tester) async {
      Widget build({required bool keep}) =>
          gallery((index) => page(index, wantKeepAlive: keep));
      await pumpOnScreen(tester, build(keep: true));
      pages.jumpToPage(2);
      await tester.pumpAndSettle();
      final first = find.byKey(const ValueKey('page 0'), skipOffstage: false);
      expect(first, findsOneWidget);
      await pumpOnScreen(tester, build(keep: false));
      await tester.pumpAndSettle();
      expect(first, findsNothing);
    });

    testWidgets('keep their state when a page is added after them',
        (tester) async {
      Widget build(List<int> order) => PhotoViewGallery(
            children: [
              for (final index in order)
                KeyedSubtree(key: ValueKey(index), child: page(index)),
            ],
          );
      await pumpOnScreen(tester, build([0, 1]));
      controller.jumpTo(scale: 5);
      await pumpOnScreen(tester, build([0, 1, 2]));
      expect(controller.value?.scale, 5);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a gallery keeps the state of keyed children', (tester) async {
      Widget build(List<String> ids) => PhotoViewGallery(
            controller: pages,
            children: [
              for (final id in ids)
                PhotoView.customChild(
                  key: ValueKey(id),
                  wantKeepAlive: true,
                  child: Text(id),
                ),
            ],
          );

      await pumpOnScreen(tester, build(['a', 'b']));
      final state = tester.state(find.byType(PhotoView));
      await pumpOnScreen(tester, build(['new', 'a', 'b']));
      pages.jumpToPage(1);
      await tester.pumpAndSettle();
      expect(tester.state(find.byKey(const ValueKey('a'))), same(state));
    });

    testWidgets('of a builder keep their state when they move', (tester) async {
      Widget build(List<String> ids) => PhotoViewGallery.builder(
            controller: pages,
            itemCount: ids.length,
            findChildIndexCallback: (key) {
              final index = ids.indexOf((key as ValueKey<String>).value);
              return index < 0 ? null : index;
            },
            itemBuilder: (context, index) => PhotoView.customChild(
              key: ValueKey(ids[index]),
              wantKeepAlive: true,
              child: Text(ids[index]),
            ),
          );
      await pumpOnScreen(tester, build(['a', 'b']));
      final state = tester.state(find.byType(PhotoView));
      await pumpOnScreen(tester, build(['new', 'a', 'b']));
      pages.jumpToPage(1);
      await tester.pumpAndSettle();
      expect(tester.state(find.byKey(const ValueKey('a'))), same(state));
    });
  });

  group('an app bar that hides while zoomed', () {
    testWidgets('settles', (tester) async {
      var toggles = 0;
      var isAppBarVisible = true;
      // The photo is as big as the screen, for example a screenshot.
      await pumpOnScreen(
        tester,
        StatefulBuilder(
          builder: (context, setState) => Scaffold(
            appBar: isAppBarVisible ? AppBar() : null,
            body: PhotoViewCallbacks(
              onScaleStateChanged: (notification) => setState(() {
                isAppBarVisible = !notification.isZoomedIn;
                toggles++;
              }),
              child: const PhotoViewGallery(
                children: [
                  PhotoView.customChild(
                    childSize: Size(1170, 2532),
                    child: child,
                  ),
                ],
              ),
            ),
          ),
        ),
        screen: const Size(390, 844),
      );
      final fingers =
          await pinch(tester, const Offset(195, 400), from: 200, to: 208);
      expect(toggles, 1, reason: 'it only hides once during the pinch');
      for (final finger in fingers) {
        await finger.up();
      }
      toggles = 0;
      for (var i = 0; i < 60; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(toggles, lessThan(2), reason: 'nobody touches the screen');
    });

    testWidgets('knows about every page', (tester) async {
      // The same as in the documentation of PhotoViewGallery.
      final zoomedPages = <int>{};
      var currentPage = 0;
      await pumpOnScreen(
        tester,
        StatefulBuilder(
          builder: (context, setState) => PhotoViewCallbacks(
            onTransformChanged: (notification) {
              final page = notification.pageIndex!;
              final isZoomedIn = notification.metrics.isZoomedIn;
              if (isZoomedIn == zoomedPages.contains(page)) return;
              setState(() {
                isZoomedIn ? zoomedPages.add(page) : zoomedPages.remove(page);
              });
            },
            child: PhotoViewGallery(
              controller: pages,
              onPageChanged: (index) => setState(() => currentPage = index),
              children: [page(0), page(1), page(2)],
            ),
          ),
        ),
      );
      bool isAppBarVisible() => !zoomedPages.contains(currentPage);
      Future<void> goTo(int page) async {
        pages.jumpToPage(page);
        await tester.pumpAndSettle();
      }

      await lift(tester, await pinch(tester, center));
      expect(isAppBarVisible(), isFalse);
      await goTo(1);
      expect(isAppBarVisible(), isTrue);
      await lift(tester, await pinch(tester, center));
      expect(isAppBarVisible(), isFalse);

      // Its controller remembers the zoom.
      await goTo(0);
      expect(controller.value?.isZoomedIn, isTrue);
      expect(isAppBarVisible(), isFalse);
      // This one has none, so it starts again.
      await goTo(1);
      expect(isAppBarVisible(), isTrue);
    });
  });

  testWidgets('disposes of the page controller that nobody gave',
      (tester) async {
    final log = <String>[];
    void listen(ObjectEvent event) {
      if (event.object is PageController) log.add('${event.runtimeType}');
    }

    FlutterMemoryAllocations.instance.addListener(listen);
    await pumpOnScreen(
      tester,
      const PhotoViewGallery(children: [PhotoView.customChild(child: child)]),
    );
    await pumpOnScreen(tester, const SizedBox());
    FlutterMemoryAllocations.instance.removeListener(listen);
    expect(log, ['ObjectCreated', 'ObjectDisposed']);
  });

  testWidgets('can change its page controller', (tester) async {
    Widget build(PageController? controller) => PhotoViewGallery.builder(
          controller: controller,
          itemCount: 3,
          itemBuilder: (context, index) => page(index),
        );
    await pumpOnScreen(tester, build(null));
    await pumpOnScreen(tester, build(pages));
    pages.jumpToPage(2);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('page 2')), findsOneWidget);

    final other = PageController();
    await pumpOnScreen(tester, build(other));
    expect(pages.hasClients, isFalse);
    expect(other.page, 2);
  });

  for (final (kind, slop, first) in [
    (PointerDeviceKind.mouse, null, const Offset(-1, 3)),
    (PointerDeviceKind.touch, 8.0, const Offset(-6, 16)),
  ]) {
    testWidgets('a swipe that starts steep changes the page, $kind',
        (tester) async {
      final pages = PageController();
      await pumpOnScreen(
        tester,
        MediaQuery(
          data: MediaQueryData(
            gestureSettings: DeviceGestureSettings(touchSlop: slop),
          ),
          child: ScrollConfiguration(
            behavior: const ScrollBehavior()
                .copyWith(dragDevices: PointerDeviceKind.values.toSet()),
            child: PhotoViewGallery(
              controller: pages,
              children: const [
                PhotoView.customChild(childSize: Size(400, 400), child: child),
                SizedBox(),
              ],
            ),
          ),
        ),
      );
      final gesture =
          await tester.startGesture(const Offset(350, 200), kind: kind);
      await gesture.moveBy(first);
      for (var i = 0; i < 30; i++) {
        await gesture.moveBy(const Offset(-10, 0));
        await tester.pump(const Duration(milliseconds: 16));
      }
      await gesture.up();
      await tester.pumpAndSettle();
      expect(pages.page, 1);
    });
  }

  testWidgets('no blank frames in a fast swipe with a full image cache',
      (tester) async {
    final maximum = imageCache.maximumSizeBytes;
    imageCache.maximumSizeBytes = 1;
    addTearDown(() => imageCache.maximumSizeBytes = maximum);
    final image = await createImage(tester);
    final pages = PageController();
    await pumpOnScreen(
      tester,
      PhotoViewGallery(
        controller: pages,
        children: [
          for (var i = 0; i < 4; i++)
            PhotoView(image: TestImageProvider.loaded(image)),
        ],
      ),
    );
    final gesture = await tester.startGesture(const Offset(390, 200));
    for (var i = 1; i <= 10; i++) {
      await gesture.moveBy(
        const Offset(-35, 0),
        timeStamp: Duration(milliseconds: 6 * i),
      );
      await tester.pump(const Duration(milliseconds: 6));
    }
    await gesture.up(timeStamp: const Duration(milliseconds: 60));
    for (var i = 0; i < 60; i++) {
      await tester.pump(const Duration(milliseconds: 16));
      for (final raw in tester.widgetList<RawImage>(find.byType(RawImage))) {
        expect(raw.image, isNotNull);
      }
    }
    expect(pages.page, 1);
  });

  group('a zoomed photo and the page', () {
    PhotoView view({
      Size childSize = const Size(200, 200),
      PhotoViewScale initialScale = const PhotoViewScale.contained(),
      PhotoViewScale minScale = const PhotoViewScale.absolute(0),
      PhotoViewScale maxScale = const PhotoViewScale.absolute(double.infinity),
      bool rotateEnabled = false,
      bool doubleTapEnabled = true,
    }) {
      return PhotoView.customChild(
        childSize: childSize,
        controller: controller,
        initialScale: initialScale,
        minScale: minScale,
        maxScale: maxScale,
        rotateEnabled: rotateEnabled,
        doubleTapEnabled: doubleTapEnabled,
        child: child,
      );
    }

    testWidgets('an app bar that hides because of the zoom does not undo it',
        (tester) async {
      var toggles = 0;
      var isAppBarVisible = true;
      await pumpOnScreen(
        tester,
        StatefulBuilder(
          builder: (context, setState) => Scaffold(
            appBar: isAppBarVisible ? AppBar() : null,
            body: PhotoViewCallbacks(
              onScaleStateChanged: (notification) => setState(() {
                isAppBarVisible = !notification.isZoomedIn;
                toggles++;
              }),
              child: view(childSize: const Size(100, 200)),
            ),
          ),
        ),
      );
      final before = controller.value!.initialScale;
      // Without the app bar, this is smaller than the initial scale.
      controller.jumpTo(scale: before * 1.05);
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(controller.value?.initialScale, greaterThan(before * 1.05));
      expect(controller.value?.scaleState, PhotoViewScaleState.zoomedIn);
      expect(toggles, 1);
      expect(isAppBarVisible, isFalse);
    });

    testWidgets('a pan of a zoomed photo in a gallery starts after 18 px',
        (tester) async {
      for (final step in const [Offset(-1, 0), Offset(0, 1)]) {
        await pumpOnScreen(
          tester,
          PhotoViewGallery(children: [view(), const SizedBox()]),
        );
        controller.jumpTo(scale: 8, position: Offset.zero);
        final gesture = await tester.startGesture(center);
        for (var i = 0; i < kTouchSlop; i++) {
          await gesture.moveBy(step);
        }
        expect(controller.value?.position, Offset.zero);
        await gesture.moveBy(step);
        await gesture.moveBy(step);
        expect(controller.value?.position, isNot(Offset.zero));
        await gesture.up();
        await tester.pumpAndSettle();
      }
    });
  });

  group('a mouse', () {
    Future<double?> swipeWithMouse(
      WidgetTester tester,
      Widget Function(PageController pages) build,
    ) async {
      final pages = PageController();
      await pumpOnScreen(
        tester,
        KeyedSubtree(key: UniqueKey(), child: build(pages)),
      );
      final gesture = await tester.startGesture(
        const Offset(350, 200),
        kind: PointerDeviceKind.mouse,
      );
      for (var i = 0; i < 30; i++) {
        await gesture.moveBy(const Offset(-10, 0));
        await tester.pump(const Duration(milliseconds: 16));
      }
      await gesture.up();
      await tester.pumpAndSettle();
      final page = pages.page;
      await pumpOnScreen(tester, const SizedBox());
      pages.dispose();
      return page;
    }

    const photos = [
      PhotoView.customChild(child: child),
      PhotoView.customChild(child: SizedBox()),
    ];

    testWidgets('swipes a gallery with a ScrollBehavior that allows it',
        (tester) async {
      final behavior = const MaterialScrollBehavior()
          .copyWith(dragDevices: PointerDeviceKind.values.toSet());
      expect(
        await swipeWithMouse(
          tester,
          (pages) => PhotoViewGallery(
            controller: pages,
            scrollBehavior: behavior,
            children: photos,
          ),
        ),
        1,
      );
      expect(
        await swipeWithMouse(
          tester,
          (pages) => ScrollConfiguration(
            behavior: behavior,
            child: PhotoViewGallery(controller: pages, children: photos),
          ),
        ),
        1,
      );
    });
  });

  group('two fingers that rest on a photo', () {
    /// Two fingers rest on the photo. One leaves, and the other one stays.
    Future<TestGesture> restWithTwoFingers(WidgetTester tester) async {
      final first =
          await tester.startGesture(const Offset(100, 200), pointer: 1);
      final last =
          await tester.startGesture(const Offset(300, 200), pointer: 2);
      await tester.pump(const Duration(milliseconds: 50));
      await first.up();
      await tester.pump(const Duration(milliseconds: 400));
      return last;
    }

    testWidgets('a page can be removed after one of two fingers left it',
        (tester) async {
      Widget gallery({required bool hasPhoto}) => PhotoViewGallery(
            children: [
              if (hasPhoto)
                const PhotoView.customChild(
                  key: ValueKey(0),
                  childSize: Size(200, 100),
                  child: child,
                ),
              const SizedBox(key: ValueKey(1)),
              const SizedBox(key: ValueKey(2)),
            ],
          );
      await pumpOnScreen(tester, gallery(hasPhoto: true));
      final last = await restWithTwoFingers(tester);
      await pumpOnScreen(tester, gallery(hasPhoto: false));
      expect(tester.takeException(), isNull);
      await last.up();
    });

    testWidgets('a flick changes the page after two fingers rested on it',
        (tester) async {
      final pages = PageController();
      addTearDown(pages.dispose);
      await pumpOnScreen(
        tester,
        PhotoViewGallery(
          controller: pages,
          children: [
            for (var i = 0; i < 3; i++)
              const PhotoView.customChild(
                childSize: Size(200, 100),
                child: child,
              ),
          ],
        ),
      );
      final last = await restWithTwoFingers(tester);
      await last.up();
      await tester.pump(const Duration(seconds: 1));

      // Fast: 60 px from one event to the next one.
      final finger = await tester.startGesture(
        const Offset(350, 200),
        pointer: 3,
      );
      for (var i = 1; i <= 5; i++) {
        await finger.moveBy(
          const Offset(-60, 0),
          timeStamp: Duration(milliseconds: 8 * i),
        );
        await tester.pump(const Duration(milliseconds: 8));
      }
      await finger.up(timeStamp: const Duration(milliseconds: 41));
      await tester.pumpAndSettle();
      expect(pages.page, 1);
    });
  });

  testWidgets('a swipe on a trackpad that turns a bit changes the page',
      (tester) async {
    await pumpOnScreen(tester, gallery(page));
    final trackpad = await tester.createGesture(
      kind: PointerDeviceKind.trackpad,
    );
    await trackpad.panZoomStart(center);
    for (var i = 1; i <= 50; i++) {
      await trackpad.panZoomUpdate(
        center,
        pan: Offset(-6.0 * i, 0),
        rotation: 0.03 * i,
      );
      await tester.pump(const Duration(milliseconds: 8));
    }
    await trackpad.panZoomEnd();
    await tester.pumpAndSettle();
    expect(pages.page, 1);
  });
}

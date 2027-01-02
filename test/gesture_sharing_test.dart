import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:photo_view/photo_view.dart';
import 'package:photo_view/src/controller/photo_view_geometry.dart';

import 'helpers/pump.dart';

const center = Offset(200, 200);

void main() {
  late PhotoViewController controller;
  late PageController pages;
  setUp(() {
    controller = PhotoViewController();
    pages = PageController();
    addTearDown(() => controller.dispose());
    addTearDown(() => pages.dispose());
  });

  /// Starts again with other controllers, for the next case of a test.
  Future<void> startAgain(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    controller.dispose();
    controller = PhotoViewController();
    pages.dispose();
    pages = PageController();
  }

  group('sharing gestures with other widgets', () {
    /// Two pages. The [controller] is the one of the first.
    Widget gallery({
      Key? key,
      Size childSize = const Size(200, 200),
      Axis scrollDirection = Axis.horizontal,
    }) {
      return PhotoViewGallery(
        key: key ?? UniqueKey(),
        controller: pages,
        scrollDirection: scrollDirection,
        children: [
          PhotoView.customChild(
            controller: controller,
            childSize: childSize,
            child: child,
          ),
          const SizedBox(),
        ],
      );
    }

    Widget withTouchSlop(double? touchSlop, Widget child) {
      if (touchSlop == null) return child;
      return Builder(
        builder: (context) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            gestureSettings: DeviceGestureSettings(touchSlop: touchSlop),
          ),
          child: child,
        ),
      );
    }

    /// How far a finger goes, pixel by pixel, until [hasStarted].
    Future<int> distanceUntil(
      WidgetTester tester,
      bool Function() hasStarted, {
      Offset step = const Offset(-1, 0),
    }) async {
      final gesture = await tester.startGesture(center);
      var distance = 0;
      while (!hasStarted() && distance < 100) {
        await gesture.moveBy(step);
        distance++;
      }
      await gesture.up();
      await tester.pumpAndSettle();
      return distance;
    }

    /// How far a finger goes until a zoomed photo follows it.
    Future<int> distanceUntilPan(
      WidgetTester tester,
      Widget widget, {
      Offset step = const Offset(-1, 0),
    }) async {
      var hasStarted = false;
      await pumpOnScreen(
        tester,
        PhotoViewCallbacks(
          onScaleStart: (_) => hasStarted = true,
          child: widget,
        ),
      );
      controller.jumpTo(scale: 4);
      return await distanceUntil(tester, () => hasStarted, step: step);
    }

    testWidgets(
        'a zoomed photo waits for the same distance as a page and a '
        'GestureDetector, also on a sensitive screen', (tester) async {
      for (final slop in [null, 8.0]) {
        await startAgain(tester);
        final photo = await distanceUntilPan(
          tester,
          withTouchSlop(slop, gallery()),
        );

        await startAgain(tester);
        var hasStarted = false;
        await pumpOnScreen(
          tester,
          NotificationListener<ScrollStartNotification>(
            onNotification: (_) => hasStarted = true,
            child: withTouchSlop(slop, gallery()),
          ),
        );
        final page = await distanceUntil(tester, () => hasStarted);

        hasStarted = false;
        await pumpOnScreen(
          tester,
          withTouchSlop(
            slop,
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              // A recognizer that is alone wins at once, so there is a second
              // one here.
              onHorizontalDragStart: (_) => hasStarted = true,
              onVerticalDragStart: (_) {},
            ),
          ),
        );
        final detector = await distanceUntil(tester, () => hasStarted);

        expect(photo, (slop ?? kTouchSlop) + 1);
        expect(page, photo);
        expect(detector, photo);
      }
    });

    testWidgets('a pan starts after 18 pixels, in a gallery and outside of one',
        (tester) async {
      for (final step in const [Offset(-1, 0), Offset(0, -1)]) {
        await startAgain(tester);
        expect(await distanceUntilPan(tester, gallery(), step: step), 19);
        await startAgain(tester);
        final view = PhotoView.customChild(
          controller: controller,
          childSize: const Size(200, 200),
          child: child,
        );
        expect(await distanceUntilPan(tester, view, step: step), 19);
      }
    });

    testWidgets(
        'a finger that moves less than 18 pixels can still tap and double tap',
        (tester) async {
      var taps = 0;
      await pumpOnScreen(
        tester,
        PhotoViewCallbacks(onTapUp: (_) => taps++, child: gallery()),
      );
      controller.jumpTo(scale: 4);
      Future<void> tapAndMove(double distance) async {
        final gesture = await tester.startGesture(center);
        for (var i = 0; i < distance; i++) {
          await gesture.moveBy(const Offset(-1, 0));
        }
        await gesture.up();
      }

      await tapAndMove(17);
      await tester.pumpAndSettle(kDoubleTapTimeout);
      expect(taps, 1);
      expect(controller.value?.position, Offset.zero);
      await tapAndMove(25);
      await tester.pumpAndSettle(kDoubleTapTimeout);
      expect(taps, 1, reason: 'it was a pan');
      expect(controller.value?.position.dx, lessThan(0));

      await tapAndMove(17);
      await tester.pump(const Duration(milliseconds: 60));
      await tapAndMove(17);
      await tester.pumpAndSettle();
      await tester.pump(kDoubleTapTimeout);
      expect(controller.value?.scale, 2);
    });

    testWidgets('a photo of 3024 pixels on a screen of 390 changes the page',
        (tester) async {
      // Because of the rounding, it is a tiny bit wider than the screen.
      await pumpOnScreen(
        tester,
        gallery(childSize: const Size(3024, 4032)),
        screen: const Size(390, 844),
      );
      expect(3024 * controller.value!.scale, greaterThan(390));
      await tester.timedDragFrom(
        const Offset(350, 300),
        const Offset(-300, 0),
        const Duration(milliseconds: 600),
      );
      await tester.pumpAndSettle();
      expect(pages.page, 1);
    });

    test('less than a thousandth of a pixel is not a movement', () {
      PhotoViewMetrics metrics(double distanceToEdge) => PhotoViewMetrics(
            position: Offset(-100 + distanceToEdge, 0),
            scale: 2,
            rotation: 0,
            scaleState: PhotoViewScaleState.zoomedIn,
            initialScale: 1,
            minScale: 1,
            maxScale: 4,
            childSize: const Size(200, 200),
            viewportSize: const Size(200, 200),
          );
      const left = Offset(-1, 0);
      expect(metrics(0.0009).canMoveTowards(left), isFalse);
      expect(metrics(0.0011).canMoveTowards(left), isTrue);
      expect(metrics(0.0009).canMoveTowards(-left), isTrue);
    });

    testWidgets(
        'a photo that fits lets the others go first, once per gesture, and '
        'gets the next event', (tester) async {
      final log = <String>[];
      await pumpOnScreen(
        tester,
        PhotoViewCallbacks(
          onScaleStart: (_) => log.add('photo'),
          child: gallery(),
        ),
      );
      Future<void> flick(Offset step) async {
        final gesture = await tester.startGesture(const Offset(350, 300));
        for (var i = 1; i <= 4; i++) {
          await gesture.moveBy(step, timeStamp: Duration(milliseconds: 8 * i));
          log.add('event $i');
        }
        await gesture.up(timeStamp: const Duration(milliseconds: 33));
        await tester.pumpAndSettle();
      }

      // Nobody else wants to go up.
      const expected = ['event 1', 'photo', 'event 2', 'event 3', 'event 4'];
      await flick(const Offset(0, -60));
      expect(log, expected);
      log.clear();
      await flick(const Offset(0, -60));
      expect(log, expected, reason: 'the next gesture is the same');
      log.clear();
      await flick(const Offset(-60, 0));
      expect(log, isNot(contains('photo')));
      expect(pages.page, 1);
    });

    testWidgets('a photo that cannot follow the finger waits for 36 pixels',
        (tester) async {
      for (final slop in [null, 8.0, 4.0]) {
        await startAgain(tester);
        var hasStarted = false;
        await pumpOnScreen(
          tester,
          withTouchSlop(
            slop,
            PhotoViewCallbacks(
              onScaleStart: (_) => hasStarted = true,
              child: gallery(),
            ),
          ),
        );
        final distance = await distanceUntil(
          tester,
          () => hasStarted,
          // The page does not want it.
          step: const Offset(0, -1),
        );
        // After 36 pixels it lets the others go first, so it starts one or two
        // events later.
        expect(distance, inInclusiveRange(36, 38), reason: '$slop');
      }
    });

    testWidgets('a long press is for a detector around, with any callback',
        (tester) async {
      var longPresses = 0;
      await pumpOnScreen(
        tester,
        GestureDetector(
          onLongPress: () => longPresses++,
          child: PhotoViewCallbacks(
            onTapDown: (_) {},
            onTapUp: (_) {},
            onTapCancel: (_) {},
            onDoubleTap: (_) {},
            onScaleStart: (_) {},
            onScaleUpdate: (_) {},
            onScaleEnd: (_) {},
            onScaleStateChanged: (_) {},
            onTransformChanged: (_) {},
            onImageLoaded: (_) {},
            onImageError: (_) {},
            child: gallery(),
          ),
        ),
      );
      await tester.longPressAt(center);
      await tester.pumpAndSettle();
      expect(longPresses, 1);
      controller.jumpTo(scale: 4);
      await tester.longPressAt(center);
      await tester.pumpAndSettle();
      expect(longPresses, 2);
    });

    testWidgets(
        'at the edge of a zoomed photo, where the finger is after 18 pixels '
        'decides if the photo or the page moves', (tester) async {
      for (final (wander, step, page) in const [
        // Into the photo and back.
        (Offset(15, 0), Offset(-4, 0), 1),
        // Out of it and back.
        (Offset(-15, 0), Offset(4, 0), 0),
      ]) {
        await startAgain(tester);
        await pumpOnScreen(tester, gallery());
        controller.jumpTo(scale: 4, position: const Offset(-200, 0));
        final gesture = await tester.startGesture(center);
        for (var i = 0; i < 5; i++) {
          await gesture.moveBy(wander / 5);
          await tester.pump(const Duration(milliseconds: 16));
        }
        for (var i = 0; i < 65; i++) {
          await gesture.moveBy(step);
          await tester.pump(const Duration(milliseconds: 16));
        }
        await tester.pump(const Duration(seconds: 1));
        await gesture.up();
        await tester.pumpAndSettle();
        expect(pages.page, page);
        expect(
          controller.value?.position.dx,
          page == 1 ? -200 : greaterThan(0),
        );
      }
    });

    testWidgets(
        'at the side edge, a drag that is mostly vertical is for the photo if '
        'it can move there', (tester) async {
      /// Drags down at an angle from the vertical, and tells how far the photo
      /// went down.
      Future<double> dragDown(
        double degrees, {
        double? slop,
        Size childSize = const Size(200, 200),
      }) async {
        await startAgain(tester);
        await pumpOnScreen(
          tester,
          withTouchSlop(slop, gallery(childSize: childSize)),
        );
        controller.jumpTo(scale: 4, position: const Offset(-200, 0));
        final top = childRect(tester).top;
        final gesture = await tester.startGesture(const Offset(350, 100));
        final step = Offset.fromDirection((90 + degrees) * math.pi / 180);
        for (var i = 0; i < 160; i++) {
          await gesture.moveBy(step);
          await tester.pump(const Duration(milliseconds: 4));
        }
        await tester.pump(const Duration(seconds: 1));
        final distance = childRect(tester).top - top;
        // One of them gets the drag, never both.
        expect(pages.page, distance > 0 ? 0 : greaterThan(0));
        await gesture.up();
        await tester.pumpAndSettle();
        return distance;
      }

      for (final slop in [null, 8.0]) {
        expect(await dragDown(15, slop: slop), greaterThan(80));
        expect(await dragDown(44, slop: slop), greaterThan(80));
        expect(await dragDown(46, slop: slop), 0);
      }
      // It is 800 wide, but only 400 high.
      expect(await dragDown(30, childSize: const Size(200, 100)), 0);
    });

    testWidgets('a gallery that changes its direction shares the new one',
        (tester) async {
      final key = UniqueKey();
      await pumpOnScreen(tester, gallery(key: key));
      final state = tester.state(find.byType(PhotoView));
      await pumpOnScreen(
        tester,
        gallery(key: key, scrollDirection: Axis.vertical),
      );
      expect(tester.state(find.byType(PhotoView)), same(state));

      // At the right edge, and more to the left than up. In a horizontal
      // gallery this is for the page.
      controller.jumpTo(scale: 4, position: const Offset(-200, 0));
      final gesture = await tester.startGesture(center);
      for (var i = 0; i < 25; i++) {
        await gesture.moveBy(const Offset(-5, -4));
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(pages.page, 0);
      expect(controller.value?.position.dy, lessThan(-50));
      await tester.pump(const Duration(seconds: 1));
      await gesture.up();
      await tester.pumpAndSettle();
    });
  });
}

import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:photo_view/photo_view.dart';

import 'helpers/pump.dart';

const center = Offset(200, 200);

void main() {
  late PhotoViewController controller;
  setUp(() => controller = PhotoViewController());

  PhotoView view({
    Size childSize = const Size(200, 200),
    PhotoViewScale initialScale = const PhotoViewScale.contained(),
    PhotoViewScale minScale = const PhotoViewScale.absolute(0),
    PhotoViewScale maxScale = const PhotoViewScale.absolute(double.infinity),
    PhotoViewScaleStateCycle scaleStateCycle = defaultScaleStateCycle,
    bool strictScale = false,
    bool panEnabled = true,
    bool scaleEnabled = true,
    bool rotateEnabled = false,
    bool unboundedPan = false,
    bool shrinkWrap = false,
  }) {
    return PhotoView.customChild(
      childSize: childSize,
      controller: controller,
      initialScale: initialScale,
      minScale: minScale,
      maxScale: maxScale,
      scaleStateCycle: scaleStateCycle,
      strictScale: strictScale,
      panEnabled: panEnabled,
      scaleEnabled: scaleEnabled,
      rotateEnabled: rotateEnabled,
      unboundedPan: unboundedPan,
      shrinkWrap: shrinkWrap,
      child: child,
    );
  }

  /// Puts down two fingers, and moves them a little so that they are noticed.
  Future<(TestGesture, TestGesture)> grab(
    WidgetTester tester,
    Offset a,
    Offset b,
  ) async {
    final first = await tester.startGesture(a, pointer: 1);
    final second = await tester.startGesture(b, pointer: 2);
    final away = (b - a) / (b - a).distance * 20;
    await second.moveBy(away);
    await second.moveBy(-away);
    return (first, second);
  }

  /// Which point of the content is at [point] of the screen.
  Offset pixelAt(WidgetTester tester, Offset point) {
    final box = tester.renderObject<RenderBox>(find.byKey(childKey));
    return box.globalToLocal(point);
  }

  Matcher closeToOffset(Offset expected, [double distance = 1e-6]) {
    return within<Offset>(distance: distance, from: expected);
  }

  group('pinch (#116, #538)', () {
    testWidgets('keeps the content under the fingers', (tester) async {
      await pumpOnScreen(
        tester,
        view(initialScale: const PhotoViewScale.absolute(6)),
      );
      const a = Offset(250, 250);
      const b = Offset(350, 250);
      final (first, second) = await grab(tester, a, b);
      await tester.pump();
      final underA = pixelAt(tester, a);
      final underB = pixelAt(tester, b);
      await first.moveTo(const Offset(100, 200));
      await second.moveTo(const Offset(300, 200));
      await tester.pump();
      expect(controller.value?.scale, moreOrLessEquals(12));
      expect(
        pixelAt(tester, const Offset(100, 200)),
        closeToOffset(underA),
      );
      expect(
        pixelAt(tester, const Offset(300, 200)),
        closeToOffset(underB),
      );
      await lift(tester, [first, second]);
    });

    testWidgets('starts without a jump', (tester) async {
      await pumpOnScreen(
        tester,
        PhotoView.customChild(
          controller: controller,
          childSize: const Size(200, 200),
          child: child,
        ),
      );
      final a = await tester.startGesture(const Offset(170, 200), pointer: 1);
      final b = await tester.startGesture(const Offset(230, 200), pointer: 2);
      var biggestStep = 1.0;
      for (var i = 0; i < 20; i++) {
        final before = controller.value!.scale;
        await a.moveBy(const Offset(-2, 0));
        await b.moveBy(const Offset(2, 0));
        await tester.pump(const Duration(milliseconds: 16));
        final step = controller.value!.scale / before;
        if (step > biggestStep) biggestStep = step;
      }
      await lift(tester, [a, b]);
      await tester.pump(kDoubleTapTimeout);
      // The first step takes the fingers from 60 to 64 pixels apart. That is
      // 1.07 times as far.
      expect(biggestStep, lessThan(1.1));
    });

    testWidgets('comes back around the pinch if a finger leaves later',
        (tester) async {
      await pumpOnScreen(
        tester,
        PhotoView.customChild(
          controller: controller,
          childSize: const Size(200, 200),
          initialScale: const PhotoViewScale.absolute(4),
          maxScale: const PhotoViewScale.absolute(6),
          child: child,
        ),
      );
      final [a, b] = await pinch(tester, center, to: 300);
      final middle = controller.value!.localToChild(center);
      await a.up();
      await tester.pump(const Duration(milliseconds: 16));
      await b.moveBy(const Offset(1, 0));
      await tester.pump(const Duration(milliseconds: 16));
      await b.up();
      await tester.pumpAndSettle();
      expect(controller.value!.scale, 6);
      final moved = controller.value!.childToLocal(middle) - center;
      expect(moved.distance, lessThan(5));
    });

    testWidgets('a quick pinch does not throw the photo aside', (tester) async {
      await pumpOnScreen(
        tester,
        PhotoView.customChild(
          controller: controller,
          childSize: const Size(200, 200),
          initialScale: const PhotoViewScale.absolute(4),
          child: child,
        ),
      );
      final a = await tester.startGesture(const Offset(170, 200), pointer: 1);
      final b = await tester.startGesture(const Offset(230, 200), pointer: 2);
      var time = 0;
      Duration next(int ms) => Duration(milliseconds: time += ms);
      for (var i = 0; i < 12; i++) {
        final now = next(8);
        await a.moveBy(const Offset(-6, 0), timeStamp: now);
        await b.moveBy(const Offset(6, 0), timeStamp: now);
        await tester.pump(const Duration(milliseconds: 8));
      }
      // The fingers never leave at exactly the same time.
      await a.up(timeStamp: next(4));
      await b.moveBy(const Offset(6, 0), timeStamp: next(4));
      await tester.pump(const Duration(milliseconds: 8));
      final before = controller.value!.position;
      await b.up(timeStamp: next(4));
      await tester.pumpAndSettle();
      await tester.pump(kDoubleTapTimeout);
      expect((controller.value!.position - before).distance, lessThan(20));
    });

    testWidgets('another controller lets the fingers go', (tester) async {
      final first = PhotoViewController();
      final second = PhotoViewController();
      Widget build(PhotoViewController controller) => PhotoView.customChild(
            controller: controller,
            childSize: const Size(200, 200),
            child: child,
          );
      await pumpOnScreen(tester, build(first));
      final fingers = await pinch(tester, const Offset(200, 200), to: 300);
      await pumpOnScreen(tester, build(second));
      expect(second.value!.scale, 2);
      await fingers.first.moveBy(const Offset(-1, 0));
      await tester.pump();
      final scale = second.value!.scale;
      await lift(tester, fingers);
      expect(scale, moreOrLessEquals(2, epsilon: 0.1));
    });

    testWidgets('does not move the content faster than the fingers',
        (tester) async {
      await pumpOnScreen(
        tester,
        view(initialScale: const PhotoViewScale.absolute(6)),
      );
      final (first, second) = await grab(
        tester,
        const Offset(150, 200),
        const Offset(250, 200),
      );
      await first.moveTo(const Offset(100, 200));
      await second.moveTo(const Offset(300, 200));
      final before = controller.value!.position;
      await first.moveBy(const Offset(30, 10));
      await second.moveBy(const Offset(30, 10));
      expect(
        controller.value!.position - before,
        closeToOffset(const Offset(30, 10)),
      );
      await lift(tester, [first, second]);
    });

    testWidgets('works anywhere in a transformed parent', (tester) async {
      await pumpOnScreen(
        tester,
        RotatedBox(
          quarterTurns: 1,
          child: view(initialScale: const PhotoViewScale.absolute(6)),
        ),
      );
      const a = Offset(250, 100);
      final (first, second) = await grab(tester, a, const Offset(250, 200));
      await tester.pump();
      final underA = pixelAt(tester, a);
      await first.moveTo(const Offset(150, 100));
      await second.moveTo(const Offset(150, 250));
      await tester.pump();
      expect(pixelAt(tester, const Offset(150, 100)), closeToOffset(underA));
      await lift(tester, [first, second]);
    });

    testWidgets('works while the view grows with it', (tester) async {
      await pumpOnScreen(
        tester,
        Center(
          child: view(
            initialScale: const PhotoViewScale.absolute(1),
            shrinkWrap: true,
          ),
        ),
      );
      const a = Offset(160, 150);
      final underA = pixelAt(tester, a);
      final first = await tester.startGesture(a, pointer: 1);
      final second = await tester.startGesture(
        const Offset(200, 150),
        pointer: 2,
      );
      for (var i = 1; i <= 100; i++) {
        await first.moveTo(Offset(160.0 - i, 150));
        await second.moveTo(Offset(200.0 + i, 150));
        await tester.pump();
      }
      // Only once it is bigger than the screen can it follow the fingers.
      expect(controller.value?.scale, moreOrLessEquals(6));
      expect(
        pixelAt(tester, const Offset(60, 150)),
        closeToOffset(underA, 1),
      );
      await lift(tester, [first, second]);
    });

    testWidgets('comes back to the limit around the fingers', (tester) async {
      await pumpOnScreen(
        tester,
        view(maxScale: const PhotoViewScale.absolute(4)),
      );
      final fingers = await pinch(tester, const Offset(300, 300), to: 400);
      expect(controller.value?.scale, greaterThan(5));
      final pixel = pixelAt(tester, const Offset(300, 300));
      await lift(tester, fingers);
      expect(controller.value?.scale, 4);
      expect(
        pixelAt(tester, const Offset(300, 300)),
        closeToOffset(pixel, 0.5),
      );
    });

    testWidgets('reaches the exact limits with strictScale (#85)',
        (tester) async {
      await pumpOnScreen(
        tester,
        view(
          strictScale: true,
          minScale: const PhotoViewScale.absolute(1.5),
          maxScale: const PhotoViewScale.absolute(4),
        ),
      );
      final (first, second) = await grab(
        tester,
        const Offset(150, 200),
        const Offset(250, 200),
      );
      await first.moveTo(const Offset(20, 200));
      await second.moveTo(const Offset(380, 200));
      expect(controller.value?.scale, 4);
      // And two fingers can still pan there.
      final before = controller.value!.position;
      await first.moveBy(const Offset(10, 10));
      await second.moveBy(const Offset(10, 10));
      expect(
        controller.value!.position - before,
        closeToOffset(const Offset(10, 10)),
      );
      await first.moveTo(const Offset(199, 200));
      await second.moveTo(const Offset(201, 200));
      expect(controller.value?.scale, 1.5);
      await lift(tester, [first, second]);
      expect(controller.value?.scale, 1.5);
    });

    testWidgets('goes back the way it came', (tester) async {
      await pumpOnScreen(
        tester,
        view(initialScale: const PhotoViewScale.absolute(4)),
      );
      controller.jumpTo(position: const Offset(150, -150));
      const a = Offset(100, 200);
      const b = Offset(300, 200);
      final (first, second) = await grab(tester, a, b);
      final before = controller.value!.position;
      // Small enough to touch the edges on the way.
      await first.moveTo(const Offset(150, 200));
      await second.moveTo(const Offset(250, 200));
      expect(controller.value?.position, Offset.zero);
      await first.moveTo(a);
      await second.moveTo(b);
      expect(controller.value?.position, closeToOffset(before));
      await lift(tester, [first, second]);
    });

    testWidgets('does not zoom unless scaleEnabled', (tester) async {
      await pumpOnScreen(tester, view(scaleEnabled: false));
      await lift(tester, await pinch(tester, center));
      expect(controller.value?.scale, 2);
      await doubleTapAt(tester, center);
      expect(
        controller.value?.scale,
        1,
        reason: 'a double tap has its own switch',
      );
    });
  });

  group('twist', () {
    /// Two fingers at the opposite sides of [around].
    (Offset, Offset) sides(Offset around, double angle) {
      final arm = Offset.fromDirection(angle, 60);
      return (around - arm, around + arm);
    }

    testWidgets('turns around the fingers', (tester) async {
      await pumpOnScreen(
        tester,
        view(
          initialScale: const PhotoViewScale.absolute(8),
          rotateEnabled: true,
        ),
      );
      const point = Offset(300, 250);
      final (a, b) = sides(point, 0);
      final (first, second) = await grab(tester, a, b);
      await tester.pump();
      final pixel = pixelAt(tester, point);
      final (c, d) = sides(point, 0.6);
      await first.moveTo(c);
      await second.moveTo(d);
      await tester.pump();
      expect(controller.value?.rotation, moreOrLessEquals(0.6));
      expect(pixelAt(tester, point), closeToOffset(pixel));
      await lift(tester, [first, second]);
    });

    testWidgets('turns with the fingers in a mirrored parent', (tester) async {
      await pumpOnScreen(
        tester,
        Transform.flip(
          flipX: true,
          child: const PhotoViewGallery(
            children: [
              PhotoView.customChild(
                rotateEnabled: true,
                childSize: Size(200, 200),
                child: child,
              ),
            ],
          ),
        ),
      );
      Offset arm(double angle) => Offset.fromDirection(angle, 60);
      final a = await tester.startGesture(center - arm(0), pointer: 1);
      final b = await tester.startGesture(center + arm(0), pointer: 2);
      final box = tester.renderObject<RenderBox>(find.byKey(childKey));
      final grabbed = box.globalToLocal(center + arm(0));
      for (var i = 1; i <= 10; i++) {
        await a.moveTo(center - arm(i * 0.05));
        await b.moveTo(center + arm(i * 0.05));
      }
      await tester.pump();
      final under = box.localToGlobal(grabbed);
      await lift(tester, [a, b]);
      expect(under, within<Offset>(distance: 1, from: center + arm(0.5)));
    });

    testWidgets('has no jump after half a turn', (tester) async {
      await pumpOnScreen(tester, view(rotateEnabled: true));
      final (a, b) = sides(center, 0);
      final (first, second) = await grab(tester, a, b);
      for (var i = 1; i <= 45; i++) {
        final (c, d) = sides(center, i * 0.1);
        await first.moveTo(c);
        await second.moveTo(d);
        expect(controller.value?.rotation, moreOrLessEquals(i * 0.1));
      }
      await lift(tester, [first, second]);
    });

    testWidgets('lets a turned photo be panned to its corners (#519, #253)',
        (tester) async {
      await pumpOnScreen(
        tester,
        view(
          childSize: const Size(400, 100),
          initialScale: const PhotoViewScale.absolute(2),
        ),
      );
      controller.jumpTo(rotation: math.pi / 2);
      await tester.dragFrom(center, const Offset(0, 900));
      await tester.pumpAndSettle();
      expect(
        controller.value?.position,
        closeToOffset(const Offset(0, 200)),
      );
    });
  });

  group('drag', () {
    testWidgets('follows the finger in a rotated parent', (tester) async {
      await pumpOnScreen(
        tester,
        RotatedBox(
          quarterTurns: 1,
          child: view(initialScale: const PhotoViewScale.absolute(6)),
        ),
      );
      final gesture = await tester.startGesture(center);
      await gesture.moveBy(const Offset(40, 0));
      await tester.pump();
      final pixel = pixelAt(tester, center + const Offset(40, 0));
      await gesture.moveBy(const Offset(50, 30));
      await tester.pump();
      expect(
        pixelAt(tester, center + const Offset(90, 30)),
        closeToOffset(pixel),
      );
      await gesture.up();
      await tester.pumpAndSettle();
    });

    testWidgets('flings in the direction of the finger in a rotated parent',
        (tester) async {
      await pumpOnScreen(
        tester,
        RotatedBox(
          quarterTurns: 1,
          child: view(initialScale: const PhotoViewScale.absolute(6)),
        ),
      );
      await tester.flingFrom(center, const Offset(60, 0), 1000);
      final pixel = pixelAt(tester, center);
      await tester.pumpAndSettle();
      final box = tester.renderObject<RenderBox>(find.byKey(childKey));
      expect(
        box.localToGlobal(pixel) - center,
        closeToOffset(const Offset(100, 0), 0.5),
      );
    });

    testWidgets('leaves the content anywhere with unboundedPan',
        (tester) async {
      await pumpOnScreen(
        tester,
        view(
          unboundedPan: true,
          minScale: const PhotoViewScale.absolute(1.5),
        ),
      );
      await tester.flingFrom(center, const Offset(60, 0), 1000);
      await tester.pumpAndSettle();
      expect(controller.value?.position.dx, greaterThan(100));

      final before = controller.value!.position;
      await lift(tester, await pinch(tester, center, from: 200, to: 60));
      expect(controller.value?.scale, 1.5);
      expect(controller.value?.position.dx, isNot(0));
      expect(controller.value?.position.dx, lessThan(before.dx));
    });

    testWidgets('turns around at the edge at once', (tester) async {
      await pumpOnScreen(
        tester,
        view(initialScale: const PhotoViewScale.absolute(4)),
      );
      final gesture = await tester.startGesture(center);
      for (var i = 0; i < 6; i++) {
        await gesture.moveBy(const Offset(50, 0));
      }
      expect(controller.value?.position, const Offset(200, 0));
      await gesture.moveBy(const Offset(-10, 0));
      expect(controller.value?.position, const Offset(190, 0));
      await gesture.up();
      await tester.pumpAndSettle();
    });

    testWidgets('does not fling while there are fingers left', (tester) async {
      await pumpOnScreen(
        tester,
        view(initialScale: const PhotoViewScale.absolute(8)),
      );
      final first = await tester.startGesture(const Offset(150, 200));
      final second = await tester.startGesture(
        const Offset(250, 200),
        pointer: 2,
      );
      for (var i = 1; i <= 10; i++) {
        final time = Duration(milliseconds: 8 * i);
        await first.moveBy(const Offset(8, 0), timeStamp: time);
        await second.moveBy(const Offset(8, 0), timeStamp: time);
      }
      final before = controller.value!.position;
      await first.up(timeStamp: const Duration(milliseconds: 84));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(controller.value!.position, before);
      await lift(tester, [second]);
    });

    testWidgets('lets a controller take the content', (tester) async {
      controller.jumpTo(scale: 4);
      await pumpOnScreen(
        tester,
        PhotoView.customChild(controller: controller, child: child),
      );
      final finger = await tester.startGesture(const Offset(200, 200));
      await finger.moveBy(const Offset(40, 0));
      await finger.moveBy(const Offset(10, 0));
      await tester.pump();
      controller.animateTo(position: const Offset(-300, 0)).ignore();
      final positions = <double>[];
      for (var i = 0; i < 10; i++) {
        await finger.moveBy(const Offset(2, 0));
        positions.add(controller.value!.position.dx);
        await tester.pump(const Duration(milliseconds: 16));
        positions.add(controller.value!.position.dx);
      }
      await finger.up();
      await tester.pumpAndSettle();
      var turns = 0;
      for (var i = 2; i < positions.length; i++) {
        final before = positions[i - 1] - positions[i - 2];
        if ((positions[i] - positions[i - 1]) * before < 0) turns++;
      }
      expect(turns, 0);
      expect(controller.value!.position, const Offset(-300, 0));
    });

    testWidgets('does not fling what a controller took', (tester) async {
      for (final isStillMoving in [false, true]) {
        await pumpOnScreen(
          tester,
          KeyedSubtree(key: UniqueKey(), child: view()),
        );
        controller.jumpTo(scale: 8, position: Offset.zero);
        final finger = await tester.startGesture(center);
        var time = Duration.zero;
        Future<void> move() async {
          time += const Duration(milliseconds: 8);
          await finger.moveBy(const Offset(10, 0), timeStamp: time);
          await tester.pump(const Duration(milliseconds: 8));
        }

        for (var i = 0; i < 6; i++) {
          await move();
        }
        controller
            .animateTo(
              position: const Offset(-300, 0),
              duration: const Duration(milliseconds: 30),
            )
            .ignore();
        if (isStillMoving) {
          for (var i = 0; i < 10; i++) {
            await move();
          }
        }
        await finger.up(timeStamp: time + const Duration(milliseconds: 1));
        await tester.pumpAndSettle();
        expect(controller.value!.position, const Offset(-300, 0));
      }
    });

    testWidgets('stops when the content is caught', (tester) async {
      await pumpOnScreen(
        tester,
        view(initialScale: const PhotoViewScale.absolute(8)),
      );
      await tester.flingFrom(center, const Offset(60, 0), 1000);
      await tester.pump(const Duration(milliseconds: 50));
      final gesture = await tester.startGesture(center);
      await gesture.moveBy(const Offset(0, 40));
      final caught = controller.value!.position;
      await tester.pump(const Duration(seconds: 1));
      expect(controller.value?.position, caught);
      await gesture.up();
      await tester.pumpAndSettle();
    });

    testWidgets('is for the parent unless panEnabled', (tester) async {
      var drags = 0;
      await pumpOnScreen(
        tester,
        GestureDetector(
          onPanEnd: (details) => drags++,
          child: view(
            panEnabled: false,
            initialScale: const PhotoViewScale.absolute(6),
          ),
        ),
      );
      await tester.dragFrom(center, const Offset(100, 0));
      await tester.pumpAndSettle();
      expect(drags, 1);
      expect(controller.value?.position, Offset.zero);
      await lift(tester, await pinch(tester, center));
      expect(controller.value?.scale, greaterThan(8), reason: 'can zoom');
    });

    testWidgets('of a trackpad pans and zooms', (tester) async {
      await pumpOnScreen(
        tester,
        view(initialScale: const PhotoViewScale.absolute(6)),
      );
      final trackpad = await tester.createGesture(
        kind: PointerDeviceKind.trackpad,
      );
      await trackpad.panZoomStart(center);
      await trackpad.panZoomUpdate(center, pan: const Offset(40, 0));
      await trackpad.panZoomUpdate(center, pan: const Offset(80, 20));
      expect(controller.value?.position.dx, greaterThan(30));
      await trackpad.panZoomUpdate(
        center,
        pan: const Offset(80, 20),
        scale: 1.5,
      );
      expect(controller.value?.scale, moreOrLessEquals(9));
      await trackpad.panZoomEnd();
      await tester.pumpAndSettle();
    });
  });

  group('double tap', () {
    testWidgets('skips the scales that look the same', (tester) async {
      // The screen is almost square, so covering is only a tiny bit bigger.
      await pumpOnScreen(
        tester,
        view(childSize: const Size(3000, 3000)),
        screen: const Size(390, 390.0000001),
      );
      await doubleTapAt(tester, const Offset(195, 195));
      expect(controller.value?.scaleState, PhotoViewScaleState.originalSize);
      expect(controller.value?.scale, 1);
    });

    testWidgets('does not hang on a cycle without a way back', (tester) async {
      var calls = 0;
      await pumpOnScreen(
        tester,
        view(
          scaleStateCycle: (current) {
            // An endless loop would not fail, it would never end.
            if (++calls > 100) throw StateError('Endless loop');
            return PhotoViewScaleState.covering;
          },
        ),
      );
      // Initial and covering are both 2 here.
      await doubleTapAt(tester, center);
      expect(controller.value?.scale, 2);
    });

    testWidgets('does not hang if everything has the same scale',
        (tester) async {
      await pumpOnScreen(tester, view(childSize: const Size(400, 400)));
      await doubleTapAt(tester, center);
      expect(controller.value?.scaleState, PhotoViewScaleState.initial);
    });

    testWidgets('after panning at another state goes back to initial',
        (tester) async {
      await pumpOnScreen(tester, view(childSize: const Size(200, 100)));
      await doubleTapAt(tester, center);
      expect(controller.value?.scale, 4);
      await tester.dragFrom(center, const Offset(60, 0));
      await tester.pumpAndSettle();
      expect(controller.value?.scaleState, PhotoViewScaleState.zoomedIn);
      await doubleTapAt(tester, center);
      expect(controller.value?.scale, 2);
      expect(controller.value?.position, Offset.zero);
    });

    testWidgets('undoes the rotation', (tester) async {
      await pumpOnScreen(tester, view(rotateEnabled: true));
      controller.jumpTo(rotation: 1, scale: 4);
      await doubleTapAt(tester, center);
      expect(controller.value?.rotation, 0);
      expect(controller.value?.scale, 2);
    });

    testWidgets('back at the initial scale, the state is initial',
        (tester) async {
      PhotoViewScaleState? state;
      await pumpOnScreen(
        tester,
        PhotoViewCallbacks(
          onScaleStateChanged: (n) => state = n.scaleState,
          child: PhotoView.customChild(
            // Smaller than the screen, and never smaller than contained.
            childSize: const Size(200, 100),
            minScale: const PhotoViewScale.contained(),
            controller: controller,
            child: child,
          ),
        ),
      );
      await doubleTapAt(tester, center);
      expect(state, PhotoViewScaleState.covering);
      await doubleTapAt(tester, center);
      expect(controller.value!.scale, controller.value!.initialScale);
      expect(state, PhotoViewScaleState.initial);
    });

    testWidgets('catching an animation tells the scale state', (tester) async {
      await pumpOnScreen(
        tester,
        PhotoView.customChild(
          controller: controller,
          childSize: const Size(200, 100),
          child: child,
        ),
      );
      await doubleTapAt(tester, center);
      controller.animateToScaleState(PhotoViewScaleState.initial).ignore();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 32));
      // Nothing to pan to in this direction.
      final gesture = await tester.startGesture(center);
      for (var i = 0; i < 5; i++) {
        await gesture.moveBy(const Offset(0, 20));
        await tester.pump(const Duration(milliseconds: 8));
      }
      await gesture.up();
      await tester.pumpAndSettle();
      expect(controller.value!.scale, greaterThan(3));
      expect(controller.value!.scaleState, PhotoViewScaleState.zoomedIn);
    });

    testWidgets('does not zoom if the second tap turns into a drag',
        (tester) async {
      await pumpOnScreen(tester, view());
      await tester.tapAt(center);
      await tester.pump(const Duration(milliseconds: 60));
      final gesture = await tester.startGesture(center);
      for (var i = 0; i < 20; i++) {
        await gesture.moveBy(const Offset(0, 8));
        await tester.pump(const Duration(milliseconds: 16));
        expect(controller.value?.scale, 2);
      }
      await gesture.up();
      await tester.pumpAndSettle(kDoubleTapTimeout);
      expect(controller.value?.scale, 2);
    });
  });

  testWidgets('a twist starts without a jump', (tester) async {
    await pumpOnScreen(tester, view(rotateEnabled: true));
    Offset arm(double angle) => Offset.fromDirection(angle, 60);
    final first = await tester.startGesture(center - arm(0), pointer: 1);
    final second = await tester.startGesture(center + arm(0), pointer: 2);
    for (var i = 1; i <= 20; i++) {
      final before = controller.value!.rotation;
      await first.moveTo(center - arm(i * 0.05));
      await second.moveTo(center + arm(i * 0.05));
      expect(controller.value!.rotation - before, lessThan(0.06));
    }
    expect(controller.value!.rotation, moreOrLessEquals(1, epsilon: 0.05));
    await lift(tester, [first, second]);
  });

  testWidgets('the touch slop is the one of the device', (tester) async {
    await pumpOnScreen(
      tester,
      Builder(
        builder: (context) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            gestureSettings: const DeviceGestureSettings(touchSlop: 4),
          ),
          child: view(initialScale: const PhotoViewScale.absolute(6)),
        ),
      ),
    );
    final gesture = await tester.startGesture(center);
    await gesture.moveBy(const Offset(10, 0));
    await gesture.moveBy(const Offset(5, 0));
    expect(controller.value?.position.dx, 5);
    await gesture.up();
    await tester.pumpAndSettle();
  });

  group('gestures', () {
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

    testWidgets('a double tap zooms around the center', (tester) async {
      await pumpOnScreen(tester, view(childSize: const Size(200, 100)));
      await doubleTapAt(tester, const Offset(320, 230));
      expect(childRect(tester), const Rect.fromLTWH(-200, 0, 800, 400));
    });

    testWidgets('a double tap undoes what the fingers have rotated',
        (tester) async {
      await pumpOnScreen(tester, view(rotateEnabled: true));
      Offset arm(double angle) => Offset.fromDirection(angle, 80);
      final fingers = [
        await tester.startGesture(center - arm(0), pointer: 11),
        await tester.startGesture(center + arm(0), pointer: 12),
      ];
      for (var i = 1; i <= 20; i++) {
        await fingers.first.moveTo(center - arm(i * 0.05));
        await fingers.last.moveTo(center + arm(i * 0.05));
        await tester.pump(const Duration(milliseconds: 16));
      }
      await lift(tester, fingers);
      expect(controller.value?.rotation, greaterThan(0.2));
      await doubleTapAt(tester, center);
      expect(controller.value?.rotation, 0);
    });

    testWidgets('a tap is told 300 ms late, or at once without double taps',
        (tester) async {
      var taps = 0;
      Widget build({required bool doubleTapEnabled}) => PhotoViewCallbacks(
            onTapUp: (_) => taps++,
            child: view(doubleTapEnabled: doubleTapEnabled),
          );
      await pumpOnScreen(tester, build(doubleTapEnabled: true));
      await tester.tapAt(center);
      await tester.pump(const Duration(milliseconds: 299));
      expect(taps, 0);
      await tester.pump(const Duration(milliseconds: 1));
      expect(taps, 1);

      await pumpOnScreen(tester, build(doubleTapEnabled: false));
      await tester.tapAt(center);
      expect(taps, 2);
    });

    testWidgets('a fling needs 400 px per second, and goes on for 100 px',
        (tester) async {
      await pumpOnScreen(
        tester,
        view(initialScale: const PhotoViewScale.absolute(8)),
      );
      for (final (speed, distance) in [
        (380.0, 0.0),
        (420.0, 100.0),
        (3000.0, 100.0),
      ]) {
        controller.jumpTo(position: Offset.zero);
        await tester.flingFrom(center, const Offset(60, 0), speed);
        final released = controller.value!.position;
        await tester.pumpAndSettle();
        expect(
          controller.value!.position - released,
          within<Offset>(distance: 1e-3, from: Offset(distance, 0)),
          reason: '$speed',
        );
      }
    });
  });

  group('zoom, pan and rotation', () {
    PhotoView view({
      Key? key,
      PhotoViewController? other,
      Size childSize = const Size(200, 200),
      PhotoViewScale initialScale = const PhotoViewScale.contained(),
      PhotoViewScale minScale = const PhotoViewScale.absolute(0),
      PhotoViewScaleStateCycle scaleStateCycle = defaultScaleStateCycle,
      bool scaleEnabled = true,
      bool rotateEnabled = false,
    }) {
      return PhotoView.customChild(
        key: key,
        childSize: childSize,
        controller: other ?? controller,
        initialScale: initialScale,
        minScale: minScale,
        scaleStateCycle: scaleStateCycle,
        scaleEnabled: scaleEnabled,
        rotateEnabled: rotateEnabled,
        child: child,
      );
    }

    /// Where the point [pixel] of the content is on the screen.
    Offset screenAt(WidgetTester tester, Offset pixel) {
      final box = tester.renderObject<RenderBox>(find.byKey(childKey));
      return box.localToGlobal(pixel);
    }

    Matcher closeToOffset(Offset expected, [double distance = 1e-6]) =>
        within<Offset>(distance: distance, from: expected);

    /// The place of a finger that is [radians] around a point.
    Offset arm(double radians) => Offset.fromDirection(radians, 60);

    testWidgets('a pinch at (300, 300) ends exactly on its point',
        (tester) async {
      await pumpOnScreen(tester, view(childSize: const Size(400, 400)));
      const point = Offset(300, 300);
      final a =
          await tester.startGesture(point - const Offset(30, 0), pointer: 1);
      final b = await tester.startGesture(
        point + const Offset(30, 0),
        pointer: 2,
      );
      await tester.pump();
      final pixel = pixelAt(tester, point);
      for (var i = 1; i <= 60; i++) {
        await a.moveTo(point - Offset(30.0 + i, 0));
        await b.moveTo(point + Offset(30.0 + i, 0));
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(controller.value!.scale, moreOrLessEquals(3));
      expect(screenAt(tester, pixel), closeToOffset(point));
      await lift(tester, [a, b]);
    });

    testWidgets('the limits of a turned photo are the ones of its bounding box',
        (tester) async {
      await pumpOnScreen(tester, view());
      // A square of 400 px, on one of its corners.
      controller.jumpTo(rotation: math.pi / 4);
      await tester.dragFrom(center, const Offset(300, 0));
      await tester.pumpAndSettle();
      const diagonal = 400 * math.sqrt2;
      expect(
        controller.value!.position,
        closeToOffset(const Offset((diagonal - 400) / 2, 0)),
      );
      // Its left corner is at the left edge of the screen.
      final corner = screenAt(tester, const Offset(0, 200));
      expect(corner, closeToOffset(const Offset(0, 200)));
    });

    testWidgets('a photo that is turned from code stays within its new limits',
        (tester) async {
      await pumpOnScreen(
        tester,
        view(
          childSize: const Size(400, 100),
          initialScale: const PhotoViewScale.absolute(2),
        ),
      );
      controller.jumpTo(position: const Offset(200, 0));
      await tester.pump();
      expect(childRect(tester).left, 0);

      // It is 200 px wide and 800 px tall now.
      controller.jumpTo(rotation: math.pi / 2);
      await tester.pump();
      expect(childRect(tester).center, closeToOffset(center));
      controller.jumpTo(position: const Offset(999, 999));
      await tester.pump();
      expect(childRect(tester).top, moreOrLessEquals(0));
      expect(childRect(tester).center.dx, moreOrLessEquals(200));
    });

    testWidgets(
        'a photo can be turned more than once, and comes back the short way',
        (tester) async {
      await pumpOnScreen(tester, view(rotateEnabled: true));
      final a = await tester.startGesture(center - arm(0), pointer: 1);
      final b = await tester.startGesture(center + arm(0), pointer: 2);
      for (var i = 1; i <= 90; i++) {
        await a.moveTo(center - arm(i * 0.1));
        await b.moveTo(center + arm(i * 0.1));
        expect(controller.value!.rotation, moreOrLessEquals(i * 0.1));
      }
      await lift(tester, [a, b]);
      await tester.pump(kDoubleTapTimeout);
      expect(controller.value!.rotation, greaterThan(2 * math.pi));

      final rotations = <double>[];
      controller.addListener(() => rotations.add(controller.value!.rotation));
      await doubleTapAt(tester, center);
      expect(rotations, everyElement(inInclusiveRange(0, math.pi)));
      expect(rotations.last, 0);
    });

    testWidgets('a drag follows the finger in a scaled parent', (tester) async {
      await pumpOnScreen(
        tester,
        FittedBox(
          child: SizedBox.square(
            dimension: 800, // Shown at 400.
            child: view(initialScale: const PhotoViewScale.absolute(12)),
          ),
        ),
      );
      final finger = await tester.startGesture(center);
      await finger.moveBy(const Offset(40, 0));
      await tester.pump();
      final before = childRect(tester).center;
      await finger.moveBy(const Offset(50, 30));
      await tester.pump();
      expect(
        childRect(tester).center - before,
        closeToOffset(const Offset(50, 30)),
      );
      await lift(tester, [finger]);
    });

    testWidgets('a drag follows the finger while the PhotoView itself moves',
        (tester) async {
      // For example, an app bar that goes away.
      Widget build(double top) => Stack(
            children: [
              Positioned(
                top: top,
                left: 0,
                width: 400,
                height: 400,
                child: view(initialScale: const PhotoViewScale.absolute(8)),
              ),
            ],
          );
      await pumpOnScreen(tester, build(60));
      final finger = await tester.startGesture(center);
      await finger.moveBy(const Offset(40, 0));
      await tester.pump();
      const start = Offset(240, 200);
      final pixel = pixelAt(tester, start);
      for (var i = 1; i <= 6; i++) {
        await pumpOnScreen(tester, build(60 - i * 10));
        await finger.moveBy(const Offset(5, 0));
        await tester.pump();
        expect(
          screenAt(tester, pixel),
          closeToOffset(start + Offset(5.0 * i, 0)),
        );
      }
      await lift(tester, [finger]);
    });

    testWidgets('undoing a twist brings the photo back, also from an edge',
        (tester) async {
      await pumpOnScreen(
        tester,
        view(
          initialScale: const PhotoViewScale.absolute(4),
          scaleEnabled: false,
          rotateEnabled: true,
        ),
      );
      controller.jumpTo(position: const Offset(150, -150));
      final a = await tester.startGesture(center - arm(0), pointer: 1);
      final b = await tester.startGesture(center + arm(0), pointer: 2);
      Future<void> moveTo(double radians, Offset offset) async {
        await a.moveTo(center + offset - arm(radians));
        await b.moveTo(center + offset + arm(radians));
      }

      await moveTo(0.01, Offset.zero);
      final before = controller.value!;
      await moveTo(0.8, const Offset(250, 0));
      final edge = controller.value!.position;
      await moveTo(0.8, const Offset(300, 0));
      expect(controller.value!.position, closeToOffset(edge));
      await moveTo(0.01, Offset.zero);
      expect(controller.value!.position, closeToOffset(before.position));
      expect(controller.value!.rotation, moreOrLessEquals(before.rotation));
      await lift(tester, [a, b]);
    });

    testWidgets('the last finger of a pinch flings after a tenth of a second',
        (tester) async {
      for (final (stays, fling) in [(90, 0.0), (110, 100.0)]) {
        final controller = PhotoViewController();
        addTearDown(controller.dispose);
        await pumpOnScreen(
          tester,
          view(
            key: UniqueKey(),
            other: controller,
            initialScale: const PhotoViewScale.absolute(8),
          ),
        );
        final a = await tester.startGesture(const Offset(170, 200), pointer: 1);
        final b = await tester.startGesture(
          const Offset(230, 200),
          pointer: 2,
        );
        var time = 0;
        Duration next(int ms) => Duration(milliseconds: time += ms);
        for (var i = 0; i < 8; i++) {
          final now = next(8);
          await a.moveBy(const Offset(-6, 0), timeStamp: now);
          await b.moveBy(const Offset(6, 0), timeStamp: now);
        }
        await a.up(timeStamp: Duration(milliseconds: time));
        final scale = controller.value!.scale;
        // A bit slower than before, but still fast enough for a fling.
        for (var i = 0; i < stays / 10; i++) {
          final before = controller.value!.position;
          await b.moveBy(const Offset(6, 0), timeStamp: next(10));
          if (i == 0) continue; // The first one tells that it is a drag.
          expect(
            controller.value!.position - before,
            closeToOffset(const Offset(6, 0)),
            reason: 'it pans',
          );
        }
        final before = controller.value!.position;
        await b.up(timeStamp: next(1));
        await tester.pumpAndSettle();
        await tester.pump(kDoubleTapTimeout);
        expect(controller.value!.scale, scale);
        expect(
          controller.value!.position - before,
          closeToOffset(Offset(fling, 0)),
          reason: '$stays ms',
        );
      }
    });
  });

  for (final isInGallery in [false, true]) {
    testWidgets(
        'a twist on a trackpad turns the photo little by little, '
        '${isInGallery ? 'in a gallery' : 'alone'}', (tester) async {
      const center = Offset(200, 200);
      final controller = PhotoViewController();
      final photo = PhotoView.customChild(
        childSize: const Size(200, 100),
        controller: controller,
        rotateEnabled: true,
        child: child,
      );
      await pumpOnScreen(
        tester,
        isInGallery
            ? PhotoViewGallery(children: [photo, const SizedBox()])
            : photo,
      );
      final trackpad = await tester.createGesture(
        kind: PointerDeviceKind.trackpad,
      );
      await trackpad.panZoomStart(center);
      var biggestStep = 0.0;
      var rotation = 0.0;
      // Turns by 1 radian. The fingers also get 6% further from each other.
      for (var i = 1; i <= 100; i++) {
        await trackpad.panZoomUpdate(
          center,
          rotation: 0.01 * i,
          scale: 1 + 0.0006 * i,
        );
        await tester.pump(const Duration(milliseconds: 8));
        final now = controller.value!.rotation;
        if (now - rotation > biggestStep) biggestStep = now - rotation;
        rotation = now;
      }
      await trackpad.panZoomEnd();
      await tester.pumpAndSettle();
      expect(biggestStep, lessThan(0.2));
      expect(rotation, greaterThan(0.8));
    });
  }

  for (final (name, transform) in [
    ('Matrix4.rotationY', Matrix4.rotationY(math.pi)),
    ('Matrix4.rotationX', Matrix4.rotationX(math.pi)),
  ]) {
    testWidgets('a twist turns with the fingers in a parent mirrored by $name',
        (tester) async {
      const center = Offset(200, 200);
      Offset arm(double angle) => Offset.fromDirection(angle, 60);
      await pumpOnScreen(
        tester,
        Transform(
          alignment: Alignment.center,
          transform: transform,
          child: const PhotoView.customChild(
            childSize: Size(200, 200),
            rotateEnabled: true,
            child: child,
          ),
        ),
      );
      final first = await tester.startGesture(center - arm(0), pointer: 1);
      final last = await tester.startGesture(center + arm(0), pointer: 2);
      final box = tester.renderObject<RenderBox>(find.byKey(childKey));
      final grabbed = box.globalToLocal(center + arm(0));
      for (var i = 1; i <= 10; i++) {
        await first.moveTo(center - arm(i * 0.05));
        await last.moveTo(center + arm(i * 0.05));
        await tester.pump(const Duration(milliseconds: 16));
      }
      final under = box.localToGlobal(grabbed);
      await lift(tester, [first, last]);
      expect(under, within<Offset>(distance: 1, from: center + arm(0.5)));
    });
  }
}

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:photo_view/photo_view.dart';
import 'package:photo_view/src/controller/photo_view_geometry.dart';

import 'helpers/pump.dart';
import 'helpers/test_image_provider.dart';

PhotoViewMetrics metrics({
  Offset position = Offset.zero,
  double scale = 2,
  double rotation = 0,
  Size childSize = const Size(200, 200),
  Size viewportSize = const Size(200, 200),
  Size? boxSize,
  Alignment alignment = Alignment.center,
}) {
  return PhotoViewMetrics(
    position: position,
    scale: scale,
    rotation: rotation,
    scaleState: PhotoViewScaleState.zoomedIn,
    initialScale: 1,
    minScale: 0.5,
    maxScale: 4,
    childSize: childSize,
    viewportSize: viewportSize,
    boxSize: boxSize,
    alignment: alignment,
  );
}

Matcher closeToOffset(Offset expected) {
  return within<Offset>(distance: 1e-6, from: expected);
}

const center = Offset(200, 200);

/// On the usual screen of 400x400, it is contained at 2 and covered at 4.
Widget view(
  PhotoViewController? controller, {
  Size childSize = const Size(200, 100),
  PhotoViewScale initialScale = const PhotoViewScale.contained(),
  PhotoViewScale minScale = const PhotoViewScale.absolute(0),
  PhotoViewScale maxScale = const PhotoViewScale.absolute(double.infinity),
  AlignmentGeometry alignment = Alignment.center,
  Size? viewportSize,
  bool shrinkWrap = false,
}) {
  return PhotoView.customChild(
    controller: controller,
    childSize: childSize,
    initialScale: initialScale,
    minScale: minScale,
    maxScale: maxScale,
    alignment: alignment,
    viewportSize: viewportSize,
    shrinkWrap: shrinkWrap,
    child: child,
  );
}

/// Where a point of the photo is painted on the screen.
Offset screenAt(WidgetTester tester, Offset childPoint) {
  final box = tester.renderObject<RenderBox>(find.byKey(childKey));
  return box.localToGlobal(childPoint);
}

void main() {
  test('equality covers every field', () {
    expect(metrics(), metrics());
    expect(metrics().hashCode, metrics().hashCode);
    for (final other in [
      metrics(position: const Offset(1, 0)),
      metrics(scale: 3),
      metrics(rotation: 1),
      metrics(childSize: const Size(1, 1)),
      metrics(viewportSize: const Size(1, 1)),
      metrics(boxSize: const Size(1, 1)),
      metrics(alignment: Alignment.topLeft),
      metrics().copyWith(scaleState: PhotoViewScaleState.initial),
      metrics().copyWith(initialScale: 3),
      metrics().copyWith(minScale: 0.1),
      metrics().copyWith(maxScale: 9),
    ]) {
      expect(other, isNot(metrics()));
    }
  });

  group('coordinates', () {
    test('start at the top left corner of the content', () {
      expect(
        metrics().localToChild(const Offset(100, 100)),
        const Offset(100, 100),
      );
      expect(metrics().localToChild(Offset.zero), const Offset(50, 50));
      expect(metrics().childToLocal(Offset.zero), const Offset(-100, -100));
    });

    test('go there and back, whatever the transform is', () {
      final random = math.Random(7);
      for (var i = 0; i < 100; i++) {
        final value = metrics(
          position: Offset(random.nextDouble() * 90, random.nextDouble() * -50),
          scale: 0.1 + random.nextDouble() * 5,
          rotation: random.nextDouble() * 7 - 3,
          childSize: Size(10 + random.nextDouble() * 500, 80),
          boxSize: Size(300, 100 + random.nextDouble() * 100),
          alignment: Alignment(random.nextDouble() * 2 - 1, -1),
        );
        const point = Offset(12, 34);
        expect(
          value.localToChild(value.childToLocal(point)),
          closeToOffset(point),
        );
        expect(
          MatrixUtils.transformPoint(value.transform, point),
          closeToOffset(value.childToLocal(point)),
          reason: 'what is painted is what is computed',
        );
      }
    });
  });

  group('limits', () {
    test('content that fits stays at its place', () {
      expect(metrics(scale: 1).clamp(const Offset(50, -50)), Offset.zero);
      expect(metrics(scale: 0.5).clamp(const Offset(50, -50)), Offset.zero);
    });

    test('content that does not fit leaves no gap', () {
      expect(
        metrics().clamp(const Offset(999, -999)),
        const Offset(100, -100),
      );
    });

    test('follow the alignment', () {
      final value = metrics(alignment: Alignment.topLeft);
      expect(value.clamp(const Offset(50, 50)), Offset.zero);
      expect(value.clamp(const Offset(-999, -999)), const Offset(-200, -200));
    });

    test('follow the rotation (#519, #253)', () {
      // 400x100 on the screen, but vertical.
      final value = metrics(
        childSize: const Size(200, 50),
        rotation: math.pi / 2,
      );
      expect(
        value.clamp(const Offset(999, 999)),
        closeToOffset(const Offset(0, 100)),
      );
      expect(
        value.clamp(const Offset(-999, -999)),
        closeToOffset(const Offset(0, -100)),
      );
    });

    test('bring back a content that turned out of the viewport', () {
      final value = metrics(
        childSize: const Size(100, 50),
        scale: 1,
        rotation: math.pi,
        alignment: Alignment.topLeft,
      );
      // It turned around the corner, to the outside.
      expect(value.clamp(Offset.zero), closeToOffset(const Offset(100, 50)));
    });

    test('a side without a limit cannot be dragged', () {
      final value = metrics(viewportSize: const Size(200, double.infinity));
      expect(value.clamp(const Offset(999, 999)), const Offset(100, 0));
    });
  });

  group('canMoveTowards', () {
    const left = Offset(-1, 0);
    const right = Offset(1, 0);

    test('tells the edges apart', () {
      final middle = metrics();
      expect(middle.canMoveTowards(left), isTrue);
      expect(middle.canMoveTowards(right), isTrue);

      final edge = metrics(position: const Offset(100, 0));
      expect(edge.canMoveTowards(right), isFalse);
      expect(edge.canMoveTowards(left), isTrue);
      expect(edge.canMoveTowards(Offset.zero), isFalse);
    });

    test('works with any alignment (#279, #219)', () {
      final value = metrics(alignment: Alignment.centerLeft);
      expect(value.canMoveTowards(left), isTrue);
      expect(value.canMoveTowards(right), isFalse);
    });

    test('ignores rounding errors (#541, #383, #345, #223, #212, #236)', () {
      const viewports = [320.0, 360.0, 375.0, 390.0, 392.7272727, 411.4285714];
      for (final width in viewports) {
        for (var side = 100.0; side < 2000; side += 7) {
          final fitted = metrics(
            childSize: Size(side, 90),
            viewportSize: Size(width, 700),
            scale: width / side,
          );
          expect(fitted.canMoveTowards(left), isFalse, reason: '$side, $width');
          expect(fitted.canMoveTowards(right), isFalse);
          expect(fitted.clamp(const Offset(5, 5)), Offset.zero);
        }
      }
    });
  });

  group('the metrics of a PhotoView', () {
    PhotoViewController newController({
      Offset initialPosition = Offset.zero,
      double initialRotation = 0,
    }) {
      final controller = PhotoViewController(
        initialPosition: initialPosition,
        initialRotation: initialRotation,
      );
      addTearDown(controller.dispose);
      return controller;
    }

    testWidgets('the metrics are enough to know where all is painted',
        (tester) async {
      final controller = newController();
      await pumpOnScreen(
        tester,
        Column(
          children: [
            const SizedBox(height: 100),
            Expanded(
              child: view(controller, alignment: const Alignment(0.5, -0.2)),
            ),
          ],
        ),
      );
      controller.jumpTo(
        scale: 6,
        position: const Offset(-50, -20),
        rotation: 0.3,
      );
      await tester.pump();
      final metrics = controller.value!;
      final origin = tester.getTopLeft(find.byType(PhotoView));
      expect(origin, const Offset(0, 100));
      for (final point in const [
        Offset.zero,
        Offset(200, 0),
        Offset(200, 100),
        Offset(0, 100),
        Offset(70, 30),
      ]) {
        final painted = screenAt(tester, point) - origin;
        expect(metrics.childToLocal(point), closeToOffset(painted));
        expect(metrics.localToChild(painted), closeToOffset(point));
      }
    });

    testWidgets('every movement creates a new value', (tester) async {
      final controller = newController();
      await pumpOnScreen(tester, view(controller));
      final start = controller.value!;
      final description = '$start';
      final heard = <PhotoViewMetrics>[start];
      controller
        ..addListener(() => heard.add(controller.value!))
        ..jumpTo(scale: 8);
      await tester.dragFrom(center, const Offset(60, 40));
      await tester.pumpAndSettle();
      await doubleTapAt(tester, center);
      expect(heard, hasLength(greaterThan(10)));
      expect(heard.toSet(), hasLength(heard.length - 1), reason: 'no repeats');
      expect(heard.last, start, reason: 'only because it is back');
      expect(identical(heard.last, start), isFalse);
      expect('$start', description, reason: 'the first one did not change');
    });

    testWidgets('position is from the resting place in logical pixels',
        (tester) async {
      final controller = newController();
      await pumpOnScreen(
        tester,
        view(
          controller,
          initialScale: const PhotoViewScale.absolute(6),
          alignment: Alignment.bottomRight,
        ),
      );
      // The same 400x400 logical pixels as before.
      tester.view.physicalSize = const Size(1200, 1200);
      tester.view.devicePixelRatio = 3;
      await tester.pump();
      expect(controller.value?.position, Offset.zero);
      expect(childRect(tester).bottomRight, const Offset(400, 400));

      controller.jumpTo(position: const Offset(40, 30));
      await tester.pump();
      expect(controller.value?.position, const Offset(40, 30));
      expect(childRect(tester).bottomRight, const Offset(440, 430));
    });

    testWidgets('scale is how many times as big the photo is', (tester) async {
      final controller = newController();
      await pumpOnScreen(tester, view(controller));
      for (final scale in [0.5, 2.5, 6.0]) {
        controller.jumpTo(scale: scale);
        await tester.pump();
        expect(controller.value?.scale, scale);
        expect(childRect(tester).size, const Size(200, 100) * scale);
      }
    });

    testWidgets('rotation is clockwise and in radians', (tester) async {
      final controller = newController();
      await pumpOnScreen(tester, view(controller));
      controller.jumpTo(rotation: math.pi / 2);
      await tester.pump();
      expect(controller.value?.rotation, math.pi / 2);
      expect(
        screenAt(tester, const Offset(200, 50)),
        closeToOffset(center + const Offset(0, 200)),
        reason: 'what was at the right is at the bottom',
      );
      expect(
        screenAt(tester, const Offset(100, 0)),
        closeToOffset(center + const Offset(100, 0)),
        reason: 'what was at the top is at the right',
      );
    });

    testWidgets('the scales are numbers for the current sizes', (tester) async {
      final controller = newController();
      final widget = view(
        controller,
        minScale: const PhotoViewScale.contained(0.5),
        maxScale: const PhotoViewScale.covered(2),
      );
      (double, double, double) scales() {
        final metrics = controller.value!;
        return (metrics.minScale, metrics.initialScale, metrics.maxScale);
      }

      await pumpOnScreen(tester, widget);
      expect(scales(), (1.0, 2.0, 8.0));
      await pumpOnScreen(tester, widget, screen: const Size(600, 500));
      expect(scales(), (1.5, 3.0, 10.0));
    });

    testWidgets('without a maxScale the number is infinite', (tester) async {
      final image = await createImage(tester);
      final controllers = [newController(), newController()];
      await pumpOnScreen(
        tester,
        Column(
          children: [
            Expanded(
              child: PhotoView(
                image: TestImageProvider.loaded(image),
                controller: controllers.first,
              ),
            ),
            Expanded(
              child: PhotoView.customChild(
                controller: controllers.last,
                child: child,
              ),
            ),
          ],
        ),
      );
      for (final controller in controllers) {
        expect(controller.value?.minScale, 0);
        expect(controller.value?.maxScale, double.infinity);
      }
    });

    testWidgets('childSize is the size of the photo before it is scaled',
        (tester) async {
      final image = await createImage(tester, width: 200);
      final controller = newController();
      await pumpOnScreen(
        tester,
        PhotoView(
          image: TestImageProvider.loaded(image),
          controller: controller,
        ),
      );
      expect(controller.value?.childSize, const Size(200, 100));
      controller.jumpTo(scale: 5);
      await tester.pump();
      expect(tester.getRect(find.byType(RawImage)).width, 1000);
      expect(controller.value?.childSize, const Size(200, 100));
    });

    testWidgets('viewportSize is what the photo is fitted in', (tester) async {
      final controller = newController();
      await pumpOnScreen(tester, view(controller));
      expect(controller.value?.viewportSize, const Size(400, 400));
      await pumpOnScreen(
        tester,
        view(controller, viewportSize: const Size(300, 300)),
      );
      expect(controller.value?.viewportSize, const Size(300, 300));
      expect(childRect(tester).width, 300);
    });

    testWidgets('boxSize is the size of the PhotoView', (tester) async {
      final controller = newController();
      Size size() => tester.getSize(find.byType(PhotoView));
      await pumpOnScreen(
        tester,
        view(controller, viewportSize: const Size(300, 300)),
      );
      expect(size(), const Size(400, 400));
      expect(controller.value?.boxSize, size());

      await pumpOnScreen(
        tester,
        Center(child: view(controller, shrinkWrap: true)),
      );
      expect(size(), const Size(400, 200));
      expect(controller.value?.boxSize, size());
      expect(controller.value?.viewportSize, const Size(400, 400));
    });

    testWidgets('alignment is a side of the view, whatever the language',
        (tester) async {
      final controller = newController();
      for (final (direction, alignment) in [
        (TextDirection.ltr, Alignment.centerLeft),
        (TextDirection.rtl, Alignment.centerRight),
      ]) {
        await pumpOnScreen(
          tester,
          Directionality(
            textDirection: direction,
            child: view(
              controller,
              alignment: AlignmentDirectional.centerStart,
            ),
          ),
        );
        expect(controller.value?.alignment, alignment);
      }
    });

    testWidgets('isZoomedIn is for a photo that is bigger than at the start',
        (tester) async {
      final controller = newController();
      await pumpOnScreen(tester, view(controller));
      expect(controller.value?.isZoomedIn, isFalse);
      controller.jumpTo(scale: 2.1);
      expect(controller.value?.isZoomedIn, isTrue);
      controller.jumpTo(scale: 1.9);
      expect(controller.value?.isZoomedIn, isFalse);

      final isZoomedIn = <PhotoViewScaleState, bool>{};
      for (var i = 0; i < 3; i++) {
        await doubleTapAt(tester, center);
        final metrics = controller.value!;
        isZoomedIn[metrics.scaleState] = metrics.isZoomedIn;
      }
      expect(isZoomedIn, {
        PhotoViewScaleState.initial: false,
        PhotoViewScaleState.covering: true,
        PhotoViewScaleState.originalSize: false,
      });
    });

    testWidgets('isZoomedIn knows where an animation goes', (tester) async {
      final controller = newController();
      await pumpOnScreen(tester, view(controller));
      final heard = <PhotoViewMetrics>[];
      controller
        ..addListener(() => heard.add(controller.value!))
        ..animateTo(scale: 6);
      await tester.pumpAndSettle();
      expect(heard.first.scale, 2, reason: 'it did not move yet');
      expect(heard.map((metrics) => metrics.isZoomedIn).toSet(), {true});

      heard.clear();
      controller.animateToScaleState(PhotoViewScaleState.initial);
      await tester.pumpAndSettle();
      expect(heard.first.scale, 6, reason: 'it is still big');
      expect(heard.map((metrics) => metrics.isZoomedIn).toSet(), {false});
    });

    testWidgets('a slider can zoom the photo', (tester) async {
      final controller = newController();
      await pumpOnScreen(
        tester,
        Scaffold(
          body: Column(
            children: [
              Expanded(
                child: view(
                  controller,
                  minScale: const PhotoViewScale.absolute(1),
                  maxScale: const PhotoViewScale.absolute(5),
                ),
              ),
              ValueListenableBuilder(
                valueListenable: controller,
                builder: (context, metrics, child) {
                  if (metrics == null) return const SizedBox();
                  return Slider(
                    min: metrics.minScale,
                    max: metrics.maxScale,
                    value:
                        metrics.scale.clamp(metrics.minScale, metrics.maxScale),
                    onChanged: (scale) => controller.jumpTo(scale: scale),
                  );
                },
              ),
            ],
          ),
        ),
      );
      await tester.pump();
      final slider = find.byType(Slider);
      final rect = tester.getRect(slider);
      await tester.tapAt(rect.centerRight - const Offset(1, 0));
      await tester.pumpAndSettle();
      expect(childRect(tester).width, 1000, reason: 'the biggest one');
      await tester.tapAt(rect.center);
      await tester.pumpAndSettle();
      expect(childRect(tester).width, moreOrLessEquals(600));
      await tester.tapAt(rect.centerLeft + const Offset(1, 0));
      await tester.pumpAndSettle();
      expect(childRect(tester).width, 200, reason: 'the smallest one');

      // The fingers may go past the limits, but the slider cannot.
      final fingers = await pinch(tester, const Offset(200, 150), to: 390);
      controller.jumpTo(scale: 7);
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(tester.widget<Slider>(slider).value, 5);
      await lift(tester, fingers);
    });

    testWidgets('a pin stays at its point of the map', (tester) async {
      final controller = newController();
      const pinKey = Key('pin');
      const childSize = Size(2000, 1600);
      await pumpOnScreen(
        tester,
        Column(
          children: [
            const SizedBox(height: 80),
            Expanded(
              child: Stack(
                children: [
                  view(controller, childSize: childSize),
                  ValueListenableBuilder(
                    valueListenable: controller,
                    builder: (context, metrics, child) {
                      if (metrics == null) return const SizedBox();
                      final pin = metrics.childToLocal(const Offset(1200, 800));
                      return Positioned(
                        left: pin.dx,
                        top: pin.dy,
                        child: const SizedBox(key: pinKey, width: 8, height: 8),
                      );
                    },
                  ),
                ],
              ),
            ),
          ],
        ),
      );
      await tester.pump();
      void expectPin() {
        expect(
          tester.getTopLeft(find.byKey(pinKey)),
          closeToOffset(screenAt(tester, const Offset(1200, 800))),
        );
      }

      expectPin();
      controller.jumpTo(scale: 0.5);
      await tester.pump();
      expectPin();
      final before = tester.getTopLeft(find.byKey(pinKey));
      await tester.dragFrom(center, const Offset(-60, 30));
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(find.byKey(pinKey)), isNot(before));
      expectPin();
    });
  });
}

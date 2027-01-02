import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:photo_view/photo_view.dart';
import 'package:photo_view/src/controller/photo_view_geometry.dart';
import 'package:photo_view/src/controller/photo_view_move.dart';
import 'package:photo_view/src/view/photo_view_viewport.dart';

import 'helpers/pump.dart';
import 'helpers/test_image_provider.dart';

const center = Offset(200, 200);

/// Metrics that were not measured in any widget.
PhotoViewMetrics metrics({
  Offset position = Offset.zero,
  double scale = 2,
  double rotation = 0,
  Size childSize = const Size(200, 200),
  Size viewportSize = const Size(200, 200),
  double maxScale = 9,
  Alignment alignment = Alignment.center,
}) {
  return PhotoViewMetrics(
    position: position,
    scale: scale,
    rotation: rotation,
    scaleState: PhotoViewScaleState.zoomedIn,
    initialScale: 1,
    minScale: 0.1,
    maxScale: maxScale,
    childSize: childSize,
    viewportSize: viewportSize,
    alignment: alignment,
  );
}

Matcher closeToOffset(Offset expected, [double distance = 1e-6]) {
  return within<Offset>(distance: distance, from: expected);
}

RenderPhotoViewViewport viewportOf(WidgetTester tester) {
  return tester.renderObject(find.byType(PhotoViewViewport));
}

/// The matrix that the content was painted with, inside of the clip.
Matrix4 paintedMatrix(WidgetTester tester) {
  final clip = viewportOf(tester).debugLayer!.firstChild! as ClipRectLayer;
  return (clip.firstChild! as TransformLayer).transform!;
}

/// Which point of the content is at [point] of the screen.
Offset pixelAt(WidgetTester tester, Offset point) {
  final box = tester.renderObject<RenderBox>(find.byKey(childKey));
  return box.globalToLocal(point);
}

/// Drags to [direction] in small steps until [hasStarted], and returns how far
/// the finger had to go on the screen.
Future<double> deadZone(
  WidgetTester tester,
  bool Function() hasStarted, {
  Offset direction = const Offset(-1, 0),
}) async {
  final gesture = await tester.startGesture(center);
  var distance = 0.0;
  while (!hasStarted() && distance < 100) {
    await gesture.moveBy(direction / 2);
    distance += 0.5;
  }
  await gesture.up();
  await tester.pumpAndSettle();
  return distance;
}

/// Two pages. The first one has a photo that starts at a scale of 2, unless it
/// has another [childSize].
Widget gallery({
  PhotoViewController? controller,
  PageController? pages,
  Size childSize = const Size(200, 200),
}) {
  return PhotoViewGallery(
    controller: pages,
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

void main() {
  group('the metrics of a controller', () {
    testWidgets('a movement creates a new value instead of changing it',
        (tester) async {
      final controller = PhotoViewController();
      await pumpOnScreen(
        tester,
        PhotoView.customChild(
          controller: controller,
          childSize: const Size(200, 200),
          child: child,
        ),
      );
      final before = controller.value!;
      final copy = before.copyWith();
      controller.jumpTo(scale: 5, position: const Offset(30, 40));
      expect(controller.value, isNot(same(before)));
      expect(before, copy);
      expect(before.scale, 2);
    });
  });

  group('PhotoViewPosition', () {
    testWidgets(
        'everybody moves the photo through it, and everybody hears from it',
        (tester) async {
      final controller = PhotoViewController();
      PhotoViewMetrics? heard;
      PhotoViewMetrics? told;
      await pumpOnScreen(
        tester,
        PhotoViewCallbacks(
          onTransformChanged: (notification) => told = notification.metrics,
          child: PhotoView.customChild(
            controller: controller,
            childSize: const Size(200, 100),
            child: child,
          ),
        ),
      );
      controller
        ..addListener(() => heard = controller.value)
        ..jumpTo(scale: 6);
      await tester.pump();
      final position = viewportOf(tester).position;

      final causes = {
        'fingers': () => tester.dragFrom(center, const Offset(60, 40)),
        'double tap': () => doubleTapAt(tester, center),
        'controller': () async => controller.jumpTo(scale: 7),
        'animation': () async {
          controller.animateTo(position: const Offset(-90, 0)).ignore();
          await tester.pumpAndSettle();
        },
        'layout': () async => setScreenSize(tester, const Size(300, 300)),
      };
      for (final MapEntry(key: cause, value: move) in causes.entries) {
        final before = position.metrics;
        heard = told = null;
        await move();
        await tester.pump();
        final now = position.metrics!;
        expect(now, isNot(before), reason: '$cause moves it');
        expect(paintedMatrix(tester), now.transform, reason: '$cause: paint');
        expect(heard, now, reason: '$cause: the controller');
        expect(told, now, reason: '$cause: the notifications');
      }
    });

    testWidgets('a cause is told even if the photo did not move',
        (tester) async {
      var updates = 0;
      var changes = 0;
      await pumpOnScreen(
        tester,
        PhotoViewCallbacks(
          onScaleUpdate: (_) => updates++,
          onTransformChanged: (_) => changes++,
          // It fits, so there is nowhere to go.
          child: const PhotoView.customChild(child: child),
        ),
      );
      changes = 0;
      final gesture = await tester.startGesture(center);
      for (var i = 0; i < 10; i++) {
        await gesture.moveBy(const Offset(5, 0));
      }
      await gesture.up();
      await tester.pumpAndSettle();
      expect(updates, greaterThan(3));
      expect(changes, 0);
    });
  });

  group('PhotoViewMove', () {
    test('follows the sizes, because it is resolved when it is needed', () {
      const move = PhotoViewMove.toScaleState(PhotoViewScaleState.covering);
      final portrait = metrics(
        childSize: const Size(200, 100),
        viewportSize: const Size(400, 600),
      );
      final landscape = portrait.copyWith(viewportSize: const Size(600, 400));
      expect(move.resolve(portrait).scale, 6);
      expect(move.resolve(landscape).scale, 4);
      expect(move.resolve(landscape.copyWith(maxScale: 3)).scale, 3);
    });

    testWidgets('a double tap ends right if the phone is rotated meanwhile',
        (tester) async {
      final controller = PhotoViewController();
      await pumpOnScreen(
        tester,
        PhotoView.customChild(
          controller: controller,
          childSize: const Size(200, 100),
          child: child,
        ),
        screen: const Size(400, 600),
      );
      await tester.tapAt(center);
      await tester.pump(const Duration(milliseconds: 60));
      await tester.tapAt(center);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(controller.value!.scale, inExclusiveRange(2, 6));

      setScreenSize(tester, const Size(600, 400));
      final scales = <double>[];
      controller.addListener(() => scales.add(controller.value!.scale));
      await tester.pumpAndSettle(const Duration(milliseconds: 16));
      expect(scales, hasLength(greaterThan(5)), reason: 'it goes on');
      expect(controller.value!.scale, 4, reason: 'covering is 6 in portrait');
      expect(childRect(tester).size, const Size(800, 400));
      await tester.pump(kDoubleTapTimeout);
    });

    testWidgets('an animation follows the limits of each moment',
        (tester) async {
      final controller = PhotoViewController();
      Widget build(double maxScale) => PhotoView.customChild(
            controller: controller,
            childSize: const Size(200, 100),
            maxScale: PhotoViewScale.absolute(maxScale),
            child: child,
          );
      await pumpOnScreen(tester, build(9));
      controller.animateToScaleState(PhotoViewScaleState.covering).ignore();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      expect(controller.value!.scale, inExclusiveRange(2, 3));
      await pumpOnScreen(tester, build(3));
      await tester.pumpAndSettle();
      expect(controller.value!.scale, 3, reason: 'to cover would be 4');
    });

    testWidgets('after a pinch, the way back follows limits that change',
        (tester) async {
      final controller = PhotoViewController();
      await pumpOnScreen(
        tester,
        PhotoView.customChild(
          controller: controller,
          childSize: const Size(200, 200),
          maxScale: const PhotoViewScale.contained(1.5),
          child: child,
        ),
      );
      final fingers = await pinch(tester, center, to: 250);
      expect(controller.value!.scale, greaterThan(4));
      for (final finger in fingers) {
        await finger.up();
      }
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      expect(controller.value!.scale, greaterThan(3));
      setScreenSize(tester, const Size(300, 300));
      await tester.pumpAndSettle();
      expect(controller.value!.maxScale, 2.25);
      expect(
        controller.value!.scale,
        2.25,
        reason: 'the limit is 3 on the bigger screen',
      );
    });
  });

  group('PhotoViewViewport', () {
    test('the matrix goes from the alignment point to the place, step by step',
        () {
      const childSize = Size(200, 100);
      for (final alignment in const [
        Alignment.center,
        Alignment.topLeft,
        Alignment(0.5, -0.2),
      ]) {
        final value = metrics(
          position: const Offset(7, 11),
          scale: 3,
          rotation: math.pi / 2,
          childSize: childSize,
          viewportSize: const Size(400, 300),
          alignment: alignment,
        );
        final point = alignment.alongSize(childSize);
        final place = alignment.alongSize(value.boxSize) + const Offset(7, 11);
        expect(
          MatrixUtils.transformPoint(value.transform, point),
          closeToOffset(place),
          reason: 'neither the scale nor the turn moves this point',
        );
        // What is 10 to the right of it is 30 to the right after the scale,
        // and 30 below after the turn.
        expect(
          MatrixUtils.transformPoint(
            value.transform,
            point + const Offset(10, 0),
          ),
          closeToOffset(place + const Offset(0, 30)),
        );
      }
    });

    testWidgets('paint, touches and localToGlobal use the same matrix',
        (tester) async {
      final touches = <Offset>[];
      final content = Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: (event) => touches.add(event.localPosition),
        child: child,
      );
      final controller = PhotoViewController();
      const finger = Offset(230, 170);
      for (final (scale, rotation, position, alignment) in const [
        (1.0, 0.0, Offset.zero, Alignment.center),
        (3.0, 0.0, Offset(60, -30), Alignment.center),
        (3.0, 0.7, Offset(20, 10), Alignment.center),
        (2.5, -2.0, Offset(-20, -10), Alignment(-0.3, 0.4)),
      ]) {
        await pumpOnScreen(
          tester,
          PhotoView.customChild(
            controller: controller,
            childSize: const Size(300, 200),
            alignment: alignment,
            child: content,
          ),
        );
        controller.jumpTo(scale: scale, rotation: rotation, position: position);
        await tester.pump();
        final matrix = controller.value!.transform;
        expect(paintedMatrix(tester), matrix);

        final box = tester.renderObject<RenderBox>(find.byKey(childKey));
        final expected =
            MatrixUtils.transformPoint(Matrix4.inverted(matrix), finger);
        expect(box.localToGlobal(expected), closeToOffset(finger));

        touches.clear();
        final gesture = await tester.startGesture(finger);
        await gesture.cancel();
        expect(touches.single, closeToOffset(expected));
      }
      await tester.pump(kDoubleTapTimeout);
    });

    testWidgets('accessibility tools get the place where something is shown',
        (tester) async {
      final semantics = tester.ensureSemantics();
      final controller = PhotoViewController();
      await pumpOnScreen(
        tester,
        PhotoView.customChild(
          controller: controller,
          childSize: const Size(200, 200),
          child: Center(
            child: Semantics(
              container: true,
              label: 'button',
              child: const SizedBox(width: 50, height: 20),
            ),
          ),
        ),
      );
      Rect rectOnScreen() {
        final button = tester.getSemantics(find.bySemanticsLabel('button'));
        var rect = button.rect;
        for (SemanticsNode? node = button; node != null; node = node.parent) {
          if (node.transform case final transform?) {
            rect = MatrixUtils.transformRect(transform, rect);
          }
        }
        return rect;
      }

      expect(rectOnScreen(), const Rect.fromLTWH(150, 180, 100, 40));
      controller.jumpTo(scale: 3, position: const Offset(100, 60));
      await tester.pump();
      expect(rectOnScreen(), const Rect.fromLTWH(225, 230, 150, 60));
      semantics.dispose();
    });

    testWidgets('a Hero starts to fly from where the photo is shown',
        (tester) async {
      final controller = PhotoViewController();
      await pumpOnScreen(
        tester,
        PhotoView.customChild(
          controller: controller,
          childSize: const Size(200, 200),
          minScale: const PhotoViewScale.absolute(0.5),
          alignment: Alignment.topLeft,
          heroAttributes: const PhotoViewHeroAttributes(tag: 'photo'),
          child: child,
        ),
      );
      controller.jumpTo(scale: 0.5);
      await tester.pump();
      expect(childRect(tester), const Rect.fromLTWH(0, 0, 100, 100));

      const flying = Key('flying');
      tester
          .state<NavigatorState>(find.byType(Navigator))
          .push(
            PageRouteBuilder<void>(
              pageBuilder: (context, _, __) => const Align(
                alignment: Alignment.bottomRight,
                child: Hero(
                  tag: 'photo',
                  child: SizedBox.square(key: flying, dimension: 60),
                ),
              ),
            ),
          )
          .ignore();
      await tester.pump();
      await tester.pump();
      expect(
        tester.getRect(find.byKey(flying)),
        const Rect.fromLTWH(0, 0, 100, 100),
      );
      await tester.pumpAndSettle();
      expect(
        tester.getRect(find.byKey(flying)),
        const Rect.fromLTWH(340, 340, 60, 60),
      );
    });

    testWidgets('it has intrinsic sizes and a dry layout', (tester) async {
      for (final shrinkWrap in [false, true]) {
        await pumpOnScreen(
          tester,
          Center(
            child: PhotoView.customChild(
              childSize: const Size(200, 100),
              shrinkWrap: shrinkWrap,
              child: child,
            ),
          ),
        );
        final box = tester.renderObject<RenderBox>(find.byType(PhotoView));
        expect(box.getMaxIntrinsicWidth(double.infinity), 200);
        expect(box.getMaxIntrinsicHeight(double.infinity), 100);
        // It has to be smaller to fit in this width.
        expect(box.getMaxIntrinsicHeight(100), 50);
        expect(box.getMinIntrinsicWidth(double.infinity), 0);

        expect(box.size, Size(400, shrinkWrap ? 200 : 400));
        expect(box.getDryLayout(box.constraints), box.size);
        expect(
          box.getDryLayout(const BoxConstraints(maxWidth: 300)),
          const Size(300, 150),
        );
      }
    });

    /// Shows a custom child and an image, directly inside of what [build] does.
    Future<void> checkInside(
      WidgetTester tester,
      Widget Function(Widget view) build,
    ) async {
      final image = await createImage(tester, width: 200, height: 100);
      for (final shrinkWrap in [false, true]) {
        final provider = TestImageProvider();
        for (final view in [
          PhotoView.customChild(
            childSize: const Size(200, 100),
            shrinkWrap: shrinkWrap,
            child: child,
          ),
          PhotoView(image: provider, shrinkWrap: shrinkWrap),
        ]) {
          await pumpOnScreen(
            tester,
            KeyedSubtree(key: UniqueKey(), child: build(view)),
          );
          if (view.image != null) {
            expect(tester.takeException(), isNull, reason: 'it is loading');
            provider.completer.emitFrame(image);
            await tester.pump();
          }
          expect(tester.takeException(), isNull);
          final rect = tester.getRect(
            find.byType(view.image == null ? ColoredBox : RawImage).last,
          );
          final viewRect = tester.getRect(find.byType(PhotoView));
          expect(rect.width, greaterThan(150));
          expect(rect.height, moreOrLessEquals(rect.width / 2));
          expect(viewRect.expandToInclude(rect), viewRect);
        }
      }
    }

    testWidgets('it works in an IntrinsicHeight', (tester) async {
      await checkInside(
        tester,
        (view) => Align(
          alignment: Alignment.topCenter,
          child: IntrinsicHeight(child: view),
        ),
      );
    });

    testWidgets('it works in a Table', (tester) async {
      await checkInside(
        tester,
        (view) => Table(
          children: [
            TableRow(children: [view]),
          ],
        ),
      );
    });

    testWidgets('it works in an AlertDialog', (tester) async {
      await checkInside(tester, (view) => AlertDialog(content: view));
    });

    testWidgets('it works directly in a ListView', (tester) async {
      await checkInside(tester, (view) => ListView(children: [view]));
    });

    testWidgets('a pan paints neither what is around nor the content again',
        (tester) async {
      var paintsAround = 0;
      var paintsOfContent = 0;
      final controller = PhotoViewController()..jumpTo(scale: 6);
      await pumpOnScreen(
        tester,
        CustomPaint(
          painter: _Counter(() => paintsAround++),
          child: PhotoView.customChild(
            controller: controller,
            childSize: const Size(200, 200),
            child: CustomPaint(painter: _Counter(() => paintsOfContent++)),
          ),
        ),
      );
      expect((paintsAround, paintsOfContent), (1, 1));

      final gesture = await tester.startGesture(center);
      final matrices = {'${paintedMatrix(tester)}'};
      for (var i = 0; i < 20; i++) {
        await gesture.moveBy(const Offset(5, 3));
        await tester.pump(const Duration(milliseconds: 16));
        matrices.add('${paintedMatrix(tester)}');
      }
      await gesture.up();
      await tester.pumpAndSettle();
      expect(matrices, hasLength(greaterThan(10)), reason: 'its layer moves');
      expect((paintsAround, paintsOfContent), (1, 1));
    });
  });

  group('PhotoViewDrag', () {
    test('grab and dragTo are the inverse of each other', () {
      final random = math.Random(3);
      Offset any() => Offset(
            random.nextDouble() * 400 - 200,
            random.nextDouble() * 400 - 200,
          );
      for (var i = 0; i < 100; i++) {
        final value = metrics(
          position: any(),
          scale: 0.1 + random.nextDouble() * 5,
          rotation: random.nextDouble() * 7 - 3,
          childSize: Size(10 + random.nextDouble() * 500, 80),
          alignment: Alignment(random.nextDouble() * 2 - 1, -1),
        );
        final finger = any();
        final grabbed = value.grab(finger);
        expect(value.dragTo(finger, grabbed), closeToOffset(value.position));

        // After a movement, the same point is under the finger.
        final next = any();
        final moved = value.copyWith(position: value.dragTo(next, grabbed));
        expect(moved.grab(next), closeToOffset(grabbed));

        // It is a vector from the anchor, in the units of the content.
        final anchor = value.alignment.alongSize(value.childSize);
        expect(value.localToChild(finger) - anchor, closeToOffset(grabbed));
      }
      expect(metrics(scale: 0).grab(center), Offset.zero);
    });

    /// Moves two fingers in every way at once, over a photo that is already
    /// turned.
    Future<void> checkFingers(
      WidgetTester tester,
      Widget Function(Widget view) wrap,
    ) async {
      final controller = PhotoViewController();
      await pumpOnScreen(
        tester,
        wrap(
          PhotoView.customChild(
            key: UniqueKey(),
            controller: controller,
            childSize: const Size(200, 200),
            initialScale: const PhotoViewScale.absolute(20),
            rotateEnabled: true,
            child: child,
          ),
        ),
      );
      controller.jumpTo(rotation: 0.3);
      const start = Offset(250, 160);
      Offset arm(double angle, double length) =>
          Offset.fromDirection(angle, length);
      final first = await tester.startGesture(start - arm(0, 50), pointer: 1);
      final second = await tester.startGesture(start + arm(0, 50), pointer: 2);
      final underFirst = pixelAt(tester, start - arm(0, 50));
      final underSecond = pixelAt(tester, start + arm(0, 50));
      for (var i = 1; i <= 10; i++) {
        final middle = start + Offset(i * 3, i * -2);
        final (a, b) = (
          middle - arm(i * 0.08, 50.0 + i * 3),
          middle + arm(i * 0.08, 50.0 + i * 3),
        );
        await first.moveTo(a);
        await second.moveTo(b);
        await tester.pump();
        expect(pixelAt(tester, a), closeToOffset(underFirst));
        expect(pixelAt(tester, b), closeToOffset(underSecond));
      }
      expect(controller.value!.scale, moreOrLessEquals(32));
      expect(controller.value!.rotation, moreOrLessEquals(1.1));
      expect(controller.value!.position, isNot(Offset.zero));
      await lift(tester, [first, second]);
    }

    testWidgets(
        'a pan, a pinch and a twist at once keep their points of the photo',
        (tester) async {
      await checkFingers(tester, (view) => view);
    });

    testWidgets('two fingers keep their points in a rotated or scaled parent',
        (tester) async {
      for (final wrap in <Widget Function(Widget)>[
        (view) => RotatedBox(quarterTurns: 3, child: view),
        (view) => Transform.rotate(angle: 0.4, child: view),
        (view) => Transform.scale(scale: 0.7, child: view),
      ]) {
        await checkFingers(tester, wrap);
      }
    });

    testWidgets(
        'a jumpTo that turns the photo keeps the focalPoint in its place',
        (tester) async {
      final controller = PhotoViewController()..jumpTo(scale: 9);
      await pumpOnScreen(
        tester,
        PhotoView.customChild(
          controller: controller,
          childSize: const Size(200, 200),
          child: child,
        ),
      );
      const point = Offset(250, 180);
      final pixel = pixelAt(tester, point);
      controller.jumpTo(scale: 12, rotation: 0.6, focalPoint: point);
      expect(pixelAt(tester, point), closeToOffset(pixel));
      expect(controller.value!.rotation, 0.6);
    });

    testWidgets('a photo stays zoomed in if the view grows during the pinch',
        (tester) async {
      final states = <PhotoViewScaleState>[];
      final controller = PhotoViewController();
      Widget build(double height) => Align(
            alignment: Alignment.bottomCenter,
            child: SizedBox(
              height: height,
              child: PhotoViewCallbacks(
                onScaleStateChanged: (n) => states.add(n.scaleState),
                child: PhotoView.customChild(
                  controller: controller,
                  // So tall that the height of the view decides its initial
                  // scale.
                  childSize: const Size(100, 400),
                  child: child,
                ),
              ),
            ),
          );
      await pumpOnScreen(tester, build(300));
      expect(controller.value!.initialScale, 0.75);
      final first = await tester.startGesture(
        const Offset(150, 250),
        pointer: 1,
      );
      final second = await tester.startGesture(
        const Offset(250, 250),
        pointer: 2,
      );
      await second.moveBy(const Offset(10, 0));
      await tester.pump();
      expect(controller.value!.scale, moreOrLessEquals(0.825));

      // For example, an app bar hides.
      await pumpOnScreen(tester, build(400));
      expect(controller.value!.initialScale, 1);
      await second.moveBy(const Offset(5, 0));
      await tester.pump();
      expect(controller.value!.scale, moreOrLessEquals(0.8625));
      expect(states, [PhotoViewScaleState.zoomedIn], reason: 'only once');

      await lift(tester, [first, second]);
      expect(controller.value!.isZoomedIn, isTrue);
    });
  });

  group('the limits of a turned photo', () {
    test('they come from the bounding box of the photo as it is turned', () {
      const viewport = Size(300, 200);
      for (final rotation in [0.0, 0.5, math.pi / 2, 2.2, -1.0]) {
        for (final alignment in [Alignment.center, Alignment.bottomLeft]) {
          final value = metrics(
            scale: 3,
            rotation: rotation,
            childSize: const Size(200, 150),
            viewportSize: viewport,
            alignment: alignment,
          );
          Rect boxAt(Offset wanted) => MatrixUtils.transformRect(
                value.copyWith(position: value.clamp(wanted)).transform,
                Offset.zero & value.childSize,
              );
          final start = boxAt(const Offset(9999, 9999));
          final end = boxAt(const Offset(-9999, -9999));
          expect(start.topLeft, closeToOffset(Offset.zero));
          expect(
            end.bottomRight,
            closeToOffset(viewport.bottomRight(Offset.zero)),
          );
        }
      }
    });

    testWidgets('clamp, canMoveTowards and the layout agree', (tester) async {
      final controller = PhotoViewController();
      Widget build(double side) => Center(
            child: SizedBox.square(
              dimension: side,
              child: PhotoView.customChild(
                controller: controller,
                childSize: const Size(400, 100),
                child: child,
              ),
            ),
          );
      const directions = [
        Offset(1, 0),
        Offset(-1, 0),
        Offset(0, 1),
        Offset(0, -1),
      ];
      List<bool> movable() => [
            for (final direction in directions)
              controller.value!.canMoveTowards(direction),
          ];
      Rect box() => MatrixUtils.transformRect(
            controller.value!.transform,
            Offset.zero & controller.value!.childSize,
          );

      await pumpOnScreen(tester, build(300));
      // Tall instead of wide. It cannot move to the sides.
      controller.jumpTo(
        scale: 2,
        rotation: math.pi / 2,
        position: const Offset(999, 999),
      );
      expect(controller.value!.position, const Offset(0, 250));
      expect(box().top, moreOrLessEquals(0));
      expect(movable(), [false, false, false, true]);

      // In a smaller view there is space to go on, to the sides too.
      await pumpOnScreen(tester, build(180));
      expect(controller.value!.position, const Offset(0, 250));
      expect(movable(), [true, true, true, true]);
      controller.jumpTo(position: const Offset(0, 999));
      expect(controller.value!.position, const Offset(0, 310));

      // In a bigger one it would leave a gap, so the layout moves it.
      await pumpOnScreen(tester, build(400));
      expect(controller.value!.position, const Offset(0, 200));
      expect(box().top, moreOrLessEquals(0));
      expect(movable(), [false, false, false, true]);
    });

    test('a movement of less than a thousandth of a pixel does not count', () {
      const right = Offset(1, 0);
      // The content is 200 wider than the view, so it can go 100 to each side.
      expect(
        metrics(position: const Offset(98, 0)).canMoveTowards(right),
        isTrue,
      );
      expect(
        metrics(position: const Offset(99.998, 0)).canMoveTowards(right),
        isTrue,
      );
      expect(
        metrics(position: const Offset(99.9995, 0)).canMoveTowards(right),
        isFalse,
      );
      expect(
        metrics(position: const Offset(100, 0)).canMoveTowards(right),
        isFalse,
      );
    });
  });

  group('PhotoViewGestureRecognizer', () {
    testWidgets('two fingers are for the photo from the first pixel',
        (tester) async {
      for (final wrap in <Widget Function(Widget)>[
        (view) => view,
        (view) => PhotoViewGallery(children: [view, const SizedBox()]),
        (view) => PageView(children: [view, const SizedBox()]),
      ]) {
        final scales = <double>[];
        await pumpOnScreen(
          tester,
          PhotoViewCallbacks(
            key: UniqueKey(),
            onScaleUpdate: (n) => scales.add(n.details.scale),
            child: wrap(
              const PhotoView.customChild(
                childSize: Size(200, 200),
                child: child,
              ),
            ),
          ),
        );
        final first = await tester.startGesture(
          const Offset(150, 200),
          pointer: 1,
        );
        final second = await tester.startGesture(
          const Offset(250, 200),
          pointer: 2,
        );
        expect(scales, isEmpty);
        await second.moveBy(const Offset(1, 0));
        expect(scales, [moreOrLessEquals(1.01)]);
        await lift(tester, [first, second]);
      }
    });

    testWidgets('two fingers are for the page if it was already moving',
        (tester) async {
      for (final (distance, isForPhoto) in [(12, true), (60, false)]) {
        final controller = PhotoViewController();
        final pages = PageController();
        await pumpOnScreen(
          tester,
          KeyedSubtree(
            key: UniqueKey(),
            child: gallery(controller: controller, pages: pages),
          ),
        );
        final first = await tester.startGesture(
          const Offset(150, 200),
          pointer: 1,
        );
        for (var i = 0; i < distance / 4; i++) {
          await first.moveBy(const Offset(-4, 0));
        }
        await tester.pump();
        expect(pages.page, isForPhoto ? 0 : greaterThan(0));

        final second = await tester.startGesture(
          const Offset(250, 200),
          pointer: 2,
        );
        for (var i = 0; i < 20; i++) {
          await second.moveBy(const Offset(4, 0));
        }
        expect(controller.value!.scale, isForPhoto ? greaterThan(3) : 2);
        await lift(tester, [first, second]);
      }
    });

    testWidgets('one finger pans after the distance that a page waits for',
        (tester) async {
      for (final direction in const [Offset(-1, 0), Offset(0, 1)]) {
        var hasStarted = false;
        final controller = PhotoViewController()..jumpTo(scale: 8);
        await pumpOnScreen(
          tester,
          PhotoViewCallbacks(
            key: UniqueKey(),
            onScaleStart: (_) => hasStarted = true,
            child: gallery(controller: controller),
          ),
        );
        expect(
          await deadZone(tester, () => hasStarted, direction: direction),
          moreOrLessEquals(kTouchSlop, epsilon: 0.5),
        );
      }
    });

    testWidgets('a finger that moves less than the touch slop can be a tap',
        (tester) async {
      var taps = 0;
      var starts = 0;
      final controller = PhotoViewController()..jumpTo(scale: 8);
      await pumpOnScreen(
        tester,
        PhotoViewCallbacks(
          onTapUp: (_) => taps++,
          onScaleStart: (_) => starts++,
          child: gallery(controller: controller),
        ),
      );
      for (final distance in [17.0, 19.0]) {
        final gesture = await tester.startGesture(center);
        await gesture.moveBy(Offset(-distance / 2, 0));
        await gesture.moveBy(Offset(-distance / 2, 0));
        await gesture.up();
        await tester.pumpAndSettle(kDoubleTapTimeout);
        expect((taps, starts), distance < 18 ? (1, 0) : (1, 1));
      }
    });

    testWidgets(
        'a photo that cannot follow the finger lets the others go first',
        (tester) async {
      var starts = 0;
      await pumpOnScreen(
        tester,
        PhotoViewCallbacks(
          onScaleStart: (_) => starts++,
          child: gallery(),
        ),
      );
      // The page does not want this one, so the photo gets it in the end.
      final gesture = await tester.startGesture(center);
      await gesture.moveBy(const Offset(0, 60));
      final afterTheFirst = starts;
      await gesture.moveBy(const Offset(0, 60));
      final afterTheSecond = starts;
      await gesture.up();
      await tester.pumpAndSettle();
      expect((afterTheFirst, afterTheSecond), (0, 1));
    });

    testWidgets('a photo that cannot follow the finger waits for 36 pixels',
        (tester) async {
      // Many phones have a slop that is smaller than the default one.
      for (final (scale, expected) in [(2.0, 36.0), (8.0, 8.0)]) {
        var starts = 0;
        final controller = PhotoViewController()..jumpTo(scale: scale);
        await pumpOnScreen(
          tester,
          Builder(
            key: UniqueKey(),
            builder: (context) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                gestureSettings: const DeviceGestureSettings(touchSlop: 8),
              ),
              child: PhotoViewCallbacks(
                onScaleStart: (_) => starts++,
                child: gallery(controller: controller),
              ),
            ),
          ),
        );
        final distance = await deadZone(
          tester,
          () => starts > 0,
          direction: const Offset(0, 1),
        );
        // A photo that can follow the finger only waits for the touch slop.
        expect(distance, moreOrLessEquals(expected, epsilon: 1));
      }
    });

    testWidgets(
        'without a gallery or a scope, a photo does not let others go first',
        (tester) async {
      for (final hasScope in [false, true]) {
        final winners = <String>[];
        const view = PhotoView.customChild(child: child);
        await pumpOnScreen(
          tester,
          GestureDetector(
            key: UniqueKey(),
            onHorizontalDragStart: (_) => winners.add('parent'),
            child: PhotoViewCallbacks(
              onScaleStart: (_) => winners.add('photo'),
              child: hasScope
                  ? const PhotoViewGestureDetectorScope(
                      axis: Axis.horizontal,
                      child: view,
                    )
                  : view,
            ),
          ),
        );
        final gesture = await tester.startGesture(center);
        await gesture.moveBy(const Offset(-60, 0));
        await gesture.up();
        await tester.pumpAndSettle();
        expect(winners, [if (hasScope) 'parent' else 'photo']);
      }
    });

    testWidgets(
        'a drag in a scaled gallery starts after 18 pixels of the screen',
        (tester) async {
      for (final factor in [0.5, 2.0]) {
        for (final isZoomed in [true, false]) {
          final winners = <String>[];
          final controller = PhotoViewController();
          await pumpOnScreen(
            tester,
            Transform.scale(
              key: UniqueKey(),
              scale: factor,
              child: NotificationListener<ScrollStartNotification>(
                onNotification: (_) {
                  winners.add('page');
                  return false;
                },
                child: PhotoViewCallbacks(
                  onScaleStart: (_) => winners.add('photo'),
                  child: gallery(controller: controller),
                ),
              ),
            ),
          );
          if (isZoomed) controller.jumpTo(scale: 8);
          final distance = await deadZone(tester, () => winners.isNotEmpty);
          expect(distance, moreOrLessEquals(kTouchSlop, epsilon: 0.5));
          expect(winners, [if (isZoomed) 'photo' else 'page']);
        }
      }
    });

    /// Swipes to the left until the finger is almost out of the screen.
    Future<void> swipe(WidgetTester tester) async {
      final gesture = await tester.startGesture(const Offset(330, 200));
      for (var i = 0; i < 70; i++) {
        await gesture.moveBy(const Offset(-4, 0));
        await tester.pump(const Duration(milliseconds: 16));
      }
      await tester.pump(const Duration(seconds: 1));
      await gesture.up();
      await tester.pumpAndSettle();
    }

    testWidgets('a PhotoView in a RotatedBox works inside of a gallery',
        (tester) async {
      final controller = PhotoViewController();
      final pages = PageController();
      await pumpOnScreen(
        tester,
        PhotoViewGallery(
          controller: pages,
          children: [
            RotatedBox(
              quarterTurns: 1,
              child: PhotoView.customChild(
                controller: controller,
                childSize: const Size(200, 200),
                child: child,
              ),
            ),
            const SizedBox(),
          ],
        ),
      );
      controller.jumpTo(scale: 4);
      await tester.pump();
      // To the left on the screen is down in the photo.
      await swipe(tester);
      expect(pages.page, 0);
      expect(controller.value!.position, closeToOffset(const Offset(0, 200)));
      // It is at its edge now, although it could still move the other way.
      await swipe(tester);
      expect(pages.page, 1);
    });

    Future<void> checkGallery(
      WidgetTester tester,
      Widget Function(Widget gallery) wrap,
    ) async {
      final controller = PhotoViewController();
      final pages = PageController();
      await pumpOnScreen(
        tester,
        wrap(gallery(controller: controller, pages: pages)),
      );
      controller.jumpTo(scale: controller.value!.scale * 2);
      await tester.pump();
      await swipe(tester);
      expect(pages.page, 0);
      expect(controller.value!.position.dx, lessThan(-100));
      await swipe(tester);
      expect(pages.page, 1);
    }

    testWidgets('a gallery works inside of a Transform.scale', (tester) async {
      await checkGallery(
        tester,
        (gallery) => Transform.scale(scale: 0.8, child: gallery),
      );
    });

    testWidgets('a gallery works inside of a FittedBox', (tester) async {
      await checkGallery(
        tester,
        (gallery) => FittedBox(
          child: SizedBox.square(dimension: 250, child: gallery),
        ),
      );
    });

    testWidgets('a turned gallery shares the drags along its own axis',
        (tester) async {
      final controller = PhotoViewController();
      final pages = PageController();
      await pumpOnScreen(
        tester,
        RotatedBox(
          quarterTurns: 1,
          child: gallery(controller: controller, pages: pages),
        ),
      );
      controller.jumpTo(scale: 4);
      await tester.pump();
      Future<void> swipeUp() async {
        final gesture = await tester.startGesture(const Offset(200, 350));
        for (var i = 0; i < 75; i++) {
          await gesture.moveBy(const Offset(0, -4));
          await tester.pump(const Duration(milliseconds: 16));
        }
        await tester.pump(const Duration(seconds: 1));
        await gesture.up();
        await tester.pumpAndSettle();
      }

      // Up on the screen is to the left in the gallery.
      await swipeUp();
      expect(pages.page, 0);
      expect(controller.value!.position, closeToOffset(const Offset(-200, 0)));
      await swipeUp();
      expect(pages.page, 1);
    });
  });

  group('PhotoViewImageLoader', () {
    testWidgets('resolves the provider once, with the real configuration',
        (tester) async {
      final image = await createImage(tester);
      final provider = _Provider();
      late BuildContext context;
      tester.view.devicePixelRatio = 3;
      tester.view.physicalSize = const Size(1200, 1200);
      addTearDown(tester.view.reset);
      Widget build({required bool isVisible}) => MaterialApp(
            locale: const Locale('en', 'GB'),
            supportedLocales: const [Locale('en', 'GB')],
            home: Directionality(
              textDirection: TextDirection.rtl,
              child: TickerMode(
                enabled: isVisible,
                child: Builder(
                  builder: (inner) {
                    context = inner;
                    return PhotoView(image: provider);
                  },
                ),
              ),
            ),
          );
      await tester.pumpWidget(build(isVisible: true));
      provider.loads.single.emitFrame(image);
      await tester.pumpAndSettle();
      // For example, somebody goes to another screen and comes back.
      await tester.pumpWidget(build(isVisible: false));
      await tester.pumpWidget(build(isVisible: true));

      final configuration = provider.configurations.single;
      expect(configuration, createLocalImageConfiguration(context));
      expect(configuration.devicePixelRatio, 3);
      expect(configuration.locale, const Locale('en', 'GB'));
      expect(configuration.textDirection, TextDirection.rtl);
      expect(configuration.bundle, isNotNull);
    });

    testWidgets('what is measured is what is painted', (tester) async {
      final controller = PhotoViewController();
      final provider = TestImageProvider();
      await pumpOnScreen(
        tester,
        PhotoView(image: provider, controller: controller),
      );
      for (final (width, height) in [(100, 50), (30, 60), (400, 400)]) {
        final image = await createImage(tester, width: width, height: height);
        provider.completer.emitFrame(image);
        await tester.pump();
        final painted = tester.widget<RawImage>(find.byType(RawImage)).image!;
        expect(painted.isCloneOf(image), isTrue);
        final measured = Size(width.toDouble(), height.toDouble());
        expect(controller.value!.childSize, measured);
        expect(tester.getSize(find.byType(RawImage)), measured);
      }
    });

    testWidgets('there is either an image, an error or a loading widget',
        (tester) async {
      final image = await createImage(tester);
      final provider = TestImageProvider();
      final completer = provider.completer;
      await pumpOnScreen(
        tester,
        PhotoView(
          image: provider,
          loadingBuilder: (_, __) => const Text('loading'),
          errorBuilder: (_, __, ___) => const Text('error'),
        ),
      );
      List<String> shown() => [
            if (find.text('loading').evaluate().isNotEmpty) 'loading',
            if (find.text('error').evaluate().isNotEmpty) 'error',
            if (find.byType(RawImage).evaluate().isNotEmpty) 'image',
          ];
      expect(shown(), ['loading']);
      for (final (event, expected) in [
        (() => completer.emitChunk(1, 9), 'loading'),
        (() => completer.fail('offline'), 'error'),
        (() => completer.emitChunk(2, 9), 'loading'),
        (() => completer.emitFrame(image), 'image'),
        (() => completer.emitChunk(3, 9), 'image'),
        (() => completer.fail('a broken frame'), 'error'),
        (() => completer.emitFrame(image), 'image'),
      ]) {
        event();
        await tester.pump();
        expect(shown(), [expected]);
      }
    });

    testWidgets('does not ask again for its image, unless it failed',
        (tester) async {
      final image = await createImage(tester);
      Widget build(ImageProvider provider, {required bool isVisible}) {
        return TickerMode(
          enabled: isVisible,
          child: PhotoView(
            image: provider,
            errorBuilder: (_, __, ___) => const Text('error'),
          ),
        );
      }

      for (final hasFailed in [false, true]) {
        final provider = _Provider();
        await pumpOnScreen(tester, build(provider, isVisible: true));
        if (hasFailed) {
          provider.loads.single.fail('offline');
        } else {
          provider.loads.single.emitFrame(image);
        }
        await tester.pump();
        await pumpOnScreen(tester, build(provider, isVisible: false));
        await pumpOnScreen(tester, build(provider, isVisible: true));
        expect(
          provider.configurations,
          hasFailed ? hasLength(greaterThan(1)) : hasLength(1),
        );
      }
    });

    testWidgets('gives a frame back once it is off the screen, not before',
        (tester) async {
      final image = await createImage(tester);
      final provider = TestImageProvider();
      await pumpOnScreen(tester, PhotoView(image: provider));
      provider.completer.emitFrame(image);
      await tester.pump();
      ui.Image shown() => tester.widget<RawImage>(find.byType(RawImage)).image!;
      for (var i = 0; i < 3; i++) {
        final old = shown();
        provider.completer.emitFrame(image);
        expect(old.debugDisposed, isFalse, reason: 'it is still shown');
        await tester.pump();
        expect(shown(), isNot(same(old)));
        expect(old.debugDisposed, isTrue);
      }
    });

    testWidgets('stops an animated image under another screen', (tester) async {
      final image = await createImage(tester);
      final provider = TestImageProvider.loaded(image);
      await pumpOnScreen(tester, PhotoView(image: provider));
      expect(provider.completer.hasListeners, isTrue);
      final navigator = tester.state<NavigatorState>(find.byType(Navigator));
      navigator
          .push(MaterialPageRoute<void>(builder: (_) => const Scaffold()))
          .ignore();
      await tester.pumpAndSettle();
      expect(provider.completer.hasListeners, isFalse);
      navigator.pop();
      await tester.pumpAndSettle();
      expect(provider.completer.hasListeners, isTrue);
    });

    testWidgets('stops an animated image when the user wants less movement',
        (tester) async {
      final image = await createImage(tester);
      final provider = TestImageProvider();
      Widget build({required bool disableAnimations}) => MediaQuery(
            data: MediaQueryData(disableAnimations: disableAnimations),
            child: PhotoView(image: provider),
          );
      await pumpOnScreen(tester, build(disableAnimations: true));
      expect(provider.completer.hasListeners, isTrue, reason: 'it is loading');
      provider.completer.emitFrame(image);
      await tester.pump();
      expect(find.byType(RawImage), findsOneWidget);
      expect(provider.completer.hasListeners, isFalse);

      await pumpOnScreen(tester, build(disableAnimations: false));
      expect(provider.completer.hasListeners, isTrue);
    });

    testWidgets('only builds one RawImage for each frame', (tester) async {
      final image = await createImage(tester);
      final provider = TestImageProvider.loaded(image);
      await pumpOnScreen(tester, PhotoView(image: provider));
      await tester.pump();

      final built = <Element>[];
      debugOnRebuildDirtyWidget = (element, _) => built.add(element);
      for (var i = 0; i < 5; i++) {
        provider.completer.emitFrame(image);
        await tester.pump(const Duration(milliseconds: 16));
      }
      debugOnRebuildDirtyWidget = null;
      expect(built, hasLength(5));
      for (final element in built) {
        element.visitChildren((child) => expect(child.widget, isA<RawImage>()));
      }
    });
  });

  // These tests do not use this package. They show what Flutter does in the
  // places where the package relies on it or works around it. If one of them
  // fails with another version of Flutter, the class that its comment names
  // needs another look.
  group('Flutter', () {
    testWidgets('makes a scale gesture wait for twice the distance of a page',
        (tester) async {
      // That is why a PhotoViewGestureRecognizer has to accept a pan by itself.
      Future<double> wait(Widget Function(VoidCallback onStart) build) async {
        var hasStarted = false;
        await pumpOnScreen(
          tester,
          // A recognizer that is alone wins at once, so there is a second one.
          GestureDetector(
            key: UniqueKey(),
            onVerticalDragStart: (_) {},
            child: build(() => hasStarted = true),
          ),
        );
        return await deadZone(tester, () => hasStarted);
      }

      final page = await wait(
        (onStart) => NotificationListener<ScrollStartNotification>(
          onNotification: (_) {
            onStart();
            return false;
          },
          child: PageView(children: const [child, SizedBox()]),
        ),
      );
      final scale = await wait(
        (onStart) => GestureDetector(
          onScaleStart: (_) => onStart(),
          child: child,
        ),
      );
      expect(page, moreOrLessEquals(kTouchSlop, epsilon: 0.5));
      expect(scale, moreOrLessEquals(2 * kTouchSlop, epsilon: 0.5));
    });

    testWidgets('only starts a scale gesture once a pinch is big, with a jump',
        (tester) async {
      // That is why a PhotoViewGestureRecognizer has to accept a pinch by
      // itself.
      final scales = <double>[];
      await pumpOnScreen(
        tester,
        PageView(
          children: [
            // A GestureDetector would give it another dragStartBehavior.
            RawGestureDetector(
              gestures: {
                ScaleGestureRecognizer: GestureRecognizerFactoryWithHandlers<
                    ScaleGestureRecognizer>(
                  ScaleGestureRecognizer.new,
                  (recognizer) => recognizer.onUpdate =
                      (details) => scales.add(details.scale),
                ),
              },
              child: child,
            ),
            const SizedBox(),
          ],
        ),
      );
      final first = await tester.startGesture(
        const Offset(150, 200),
        pointer: 1,
      );
      final second = await tester.startGesture(
        const Offset(250, 200),
        pointer: 2,
      );
      var distance = 0;
      while (scales.isEmpty && distance < 200) {
        await first.moveBy(const Offset(-1, 0));
        await second.moveBy(const Offset(1, 0));
        distance += 2;
      }
      expect(distance, greaterThan(30));
      expect(scales.first, greaterThan(1.3));
      await lift(tester, [first, second]);
    });

    testWidgets('lets the inner of two detectors win a drag that both accept',
        (tester) async {
      // That is why a PhotoViewGestureRecognizer lets the others go first with
      // a drag that the photo cannot follow. Otherwise a page would never get a
      // fast flick.
      final winners = <String>[];
      await pumpOnScreen(
        tester,
        GestureDetector(
          onHorizontalDragStart: (_) => winners.add('outer'),
          child: GestureDetector(
            onHorizontalDragStart: (_) => winners.add('inner'),
            child: child,
          ),
        ),
      );
      final gesture = await tester.startGesture(center);
      await gesture.moveBy(const Offset(-60, 0));
      await gesture.up();
      expect(winners, ['inner']);
    });

    testWidgets('can report a twist of 5 degrees as one of -355 degrees',
        (tester) async {
      // That is why a PhotoViewDrag adds up small angles.
      var rotation = 0.0;
      await pumpOnScreen(
        tester,
        GestureDetector(
          onScaleUpdate: (details) => rotation = details.rotation,
          child: child,
        ),
      );
      Offset arm(double degrees) {
        return Offset.fromDirection(degrees * math.pi / 180, 60);
      }

      Future<double> twist({required double from, required double by}) async {
        final a = await tester.startGesture(center - arm(from), pointer: 1);
        final b = await tester.startGesture(center + arm(from), pointer: 2);
        // Far enough to be noticed.
        await b.moveBy(arm(from));
        await b.moveBy(-arm(from));
        await a.moveTo(center - arm(from + by));
        await b.moveTo(center + arm(from + by));
        await lift(tester, [a, b]);
        return rotation * 180 / math.pi;
      }

      // The first finger is on the left.
      expect(await twist(from: 0, by: 5), moreOrLessEquals(-355));
      expect(await twist(from: 0, by: -5), moreOrLessEquals(-5));
      // The first finger is on the right, and then at the top.
      expect(await twist(from: 180, by: 5), moreOrLessEquals(5));
      expect(await twist(from: 90, by: 5), moreOrLessEquals(5));
    });

    testWidgets('gives each listener an image that it has to dispose of',
        (tester) async {
      // That is why a PhotoViewImageLoader disposes of every frame.
      final image = await createImage(tester);
      final infos = <ImageInfo>[];
      final stream =
          TestImageProvider.loaded(image).resolve(ImageConfiguration.empty);
      for (var i = 0; i < 2; i++) {
        final listener = ImageStreamListener((info, _) => infos.add(info));
        stream
          ..addListener(listener)
          ..removeListener(listener);
      }
      expect(infos, hasLength(2));
      List<bool> disposed() => [
            for (final info in infos) info.image.debugDisposed,
          ];
      expect(disposed(), [false, false], reason: 'nobody else does it');
      infos.first.dispose();
      expect(disposed(), [true, false], reason: 'each one has its own');
      infos.last.dispose();
    });

    testWidgets('loads an image that is too big for its cache again',
        (tester) async {
      // That is why a PhotoViewImageLoader does not ask again for the image
      // that it has. For example, somebody goes to another screen and back.
      imageCache.maximumSizeBytes = 100;
      addTearDown(() => imageCache.maximumSizeBytes = 100 << 20);
      final image = await createImage(tester);
      final provider = _Provider();
      await pumpOnScreen(tester, Image(image: provider));
      provider.loads.single.emitFrame(image);
      await tester.pumpAndSettle();
      final navigator = tester.state<NavigatorState>(find.byType(Navigator));
      navigator
          .push(MaterialPageRoute<void>(builder: (_) => const Scaffold()))
          .ignore();
      await tester.pumpAndSettle();
      navigator.pop();
      await tester.pumpAndSettle();
      expect(provider.loads, hasLength(2));
    });
  });
}

/// Counts how many times it is painted.
class _Counter extends CustomPainter {
  const _Counter(this.onPaint);

  final VoidCallback onPaint;

  @override
  void paint(Canvas canvas, Size size) => onPaint();

  @override
  bool shouldRepaint(_Counter oldDelegate) => false;
}

/// Knows how many times it was asked for the image, and with what.
class _Provider extends ImageProvider<_Provider> {
  final configurations = <ImageConfiguration>[];
  final loads = <TestImageStreamCompleter>[];

  @override
  Future<_Provider> obtainKey(ImageConfiguration configuration) {
    configurations.add(configuration);
    return SynchronousFuture(this);
  }

  @override
  ImageStreamCompleter loadImage(_Provider key, ImageDecoderCallback decode) {
    final completer = TestImageStreamCompleter();
    loads.add(completer);
    return completer;
  }
}

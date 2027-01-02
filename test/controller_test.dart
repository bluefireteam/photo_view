import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:photo_view/photo_view.dart';

import 'helpers/pump.dart';
import 'helpers/test_image_provider.dart';

const center = Offset(200, 200);

/// On the usual screen of 400x400, it is contained at 2 and covered at 4.
Widget view(
  PhotoViewController? controller, {
  Key? key,
  Size childSize = const Size(200, 100),
  PhotoViewScale initialScale = const PhotoViewScale.contained(),
  PhotoViewScale minScale = const PhotoViewScale.absolute(0),
  PhotoViewScale maxScale = const PhotoViewScale.absolute(double.infinity),
  AlignmentGeometry alignment = Alignment.center,
  Size? viewportSize,
  bool shrinkWrap = false,
}) {
  return PhotoView.customChild(
    key: key,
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

/// Which point of the photo is painted at a point of the screen.
Offset pixelAt(WidgetTester tester, Offset screenPoint) {
  final box = tester.renderObject<RenderBox>(find.byKey(childKey));
  return box.globalToLocal(screenPoint);
}

Matcher closeToOffset(Offset expected) {
  return within<Offset>(distance: 1e-6, from: expected);
}

void main() {
  late PhotoViewController controller;
  setUp(() => controller = PhotoViewController());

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

  group('value', () {
    testWidgets('is null until the first layout, and listeners know',
        (tester) async {
      final scales = <double?>[];
      expect(controller.value, isNull);
      expect(controller.isAttached, isFalse);
      await pumpOnScreen(
        tester,
        Column(
          children: [
            ValueListenableBuilder(
              valueListenable: controller,
              builder: (context, metrics, child) {
                scales.add(metrics?.scale);
                return const SizedBox();
              },
            ),
            Expanded(child: view(controller)),
          ],
        ),
      );
      await tester.pump();
      expect(controller.isAttached, isTrue);
      expect(scales, [null, 2.0]);
    });

    testWidgets('follows a double tap to the end', (tester) async {
      await pumpOnScreen(tester, view(controller));
      final scales = <double>[];
      controller.addListener(() => scales.add(controller.value!.scale));
      await doubleTapAt(tester, center);
      expect(scales.length, greaterThan(5));
      expect(scales, orderedEquals([...scales]..sort()));
      expect(scales.last, 4.0);
    });
  });

  group('jumpTo', () {
    testWidgets('updates the scale state (#222, #62)', (tester) async {
      await pumpOnScreen(tester, view(controller));
      controller.jumpTo(scale: 3);
      expect(controller.value?.scaleState, PhotoViewScaleState.zoomedIn);
      controller.jumpTo(scale: 1);
      expect(controller.value?.scaleState, PhotoViewScaleState.zoomedOut);
      controller.jumpTo(scale: 2);
      expect(controller.value?.scaleState, PhotoViewScaleState.initial);
    });

    testWidgets('updates the scale state when it also has to move back',
        (tester) async {
      await pumpOnScreen(tester, view(controller));
      controller.jumpTo(scale: 6, position: const Offset(400, 100));
      expect(controller.value?.position, const Offset(400, 100));
      controller.jumpTo(scale: 1.5);
      expect(controller.value?.position, Offset.zero);
      expect(controller.value?.scaleState, PhotoViewScaleState.zoomedOut);
    });

    testWidgets('keeps the focal point in its place', (tester) async {
      await pumpOnScreen(tester, view(controller));
      const point = Offset(250, 180);
      final before = controller.value!.localToChild(point);
      controller.jumpTo(scale: 7, focalPoint: point);
      final after = controller.value!.localToChild(point);
      expect((after - before).distance, lessThan(1e-9));
    });

    testWidgets('stops an animation', (tester) async {
      await pumpOnScreen(tester, view(controller));
      var isDone = false;
      controller.animateTo(scale: 8).then((_) => isDone = true);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      controller.jumpTo(scale: 3);
      await tester.pumpAndSettle();
      expect(controller.value?.scale, 3);
      expect(isDone, isTrue);
    });

    testWidgets('stops a fling', (tester) async {
      await pumpOnScreen(
        tester,
        view(controller, initialScale: const PhotoViewScale.absolute(8)),
      );
      await tester.flingFrom(center, const Offset(60, 0), 1000);
      await tester.pump(const Duration(milliseconds: 50));
      controller.jumpTo(position: const Offset(-300, 0));
      await tester.pumpAndSettle();
      expect(controller.value?.position, const Offset(-300, 0));
    });

    testWidgets('during a build waits for the end of the frame',
        (tester) async {
      var isJumping = false;
      late StateSetter rebuild;
      await pumpOnScreen(
        tester,
        Column(
          children: [
            ValueListenableBuilder(
              valueListenable: controller,
              builder: (context, metrics, child) => Text('${metrics?.scale}'),
            ),
            Expanded(child: view(controller)),
            StatefulBuilder(
              builder: (context, setState) {
                rebuild = setState;
                if (isJumping) controller.jumpTo(scale: 7);
                return const SizedBox();
              },
            ),
          ],
        ),
      );
      rebuild(() => isJumping = true);
      await tester.pump();
      isJumping = false;
      await tester.pump();
      expect(find.text('7.0'), findsOneWidget);
      expect(childRect(tester).width, 1400);
    });

    testWidgets('before there is any content, sets how it starts',
        (tester) async {
      controller
        ..jumpTo(scale: 5)
        ..jumpTo(position: const Offset(30, 20));
      await pumpOnScreen(tester, view(controller));
      expect(controller.value?.scale, 5);
      expect(controller.value?.scaleState, PhotoViewScaleState.zoomedIn);
      expect(controller.value?.position, const Offset(30, 20));
      expect(childRect(tester).center, center + const Offset(30, 20));
    });

    test('rejects what makes no sense', () {
      expect(
        () => controller.jumpTo(
          position: Offset.zero,
          focalPoint: Offset.zero,
        ),
        throwsAssertionError,
      );
      expect(() => controller.jumpTo(scale: -1), throwsAssertionError);
      expect(() => controller.jumpTo(scale: double.nan), throwsAssertionError);
    });
  });

  group('animateTo', () {
    testWidgets('goes there and completes', (tester) async {
      await pumpOnScreen(tester, view(controller));
      var isDone = false;
      controller
          .animateTo(
            scale: 6,
            position: const Offset(100, 50),
            rotation: 0.5,
            duration: const Duration(seconds: 1),
            curve: Curves.linear,
          )
          .then((_) => isDone = true);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(controller.value?.scale, moreOrLessEquals(4));
      expect(controller.value?.position, const Offset(50, 25));
      expect(controller.value?.rotation, moreOrLessEquals(0.25));
      expect(isDone, isFalse);
      await tester.pumpAndSettle();
      expect(controller.value?.scale, 6);
      expect(isDone, isTrue);
    });

    testWidgets('keeps the focal point still all the way', (tester) async {
      await pumpOnScreen(tester, view(controller));
      const point = Offset(250, 180);
      final pixel = controller.value!.localToChild(point);
      final distances = <double>[];
      controller
        ..addListener(() {
          final now = controller.value!.localToChild(point);
          distances.add((now - pixel).distance);
        })
        ..animateTo(scale: 7, focalPoint: point);
      await tester.pumpAndSettle(const Duration(milliseconds: 16));
      expect(distances, hasLength(greaterThan(5)));
      // Vertically, the content does not fill the view until it is at 4.
      expect(distances.last, lessThan(1e-9));
    });

    testWidgets('without any time, jumps', (tester) async {
      await pumpOnScreen(tester, view(controller));
      await controller.animateTo(scale: 6, duration: Duration.zero);
      expect(controller.value?.scale, 6);
      expect(tester.hasRunningAnimations, isFalse);
    });

    testWidgets('without any content, jumps', (tester) async {
      await controller.animateTo(scale: 6);
      await pumpOnScreen(tester, view(controller));
      expect(controller.value?.scale, 6);
    });

    testWidgets('completes when the view goes away', (tester) async {
      await pumpOnScreen(tester, view(controller));
      var isDone = false;
      controller.animateTo(scale: 6).then((_) => isDone = true);
      await tester.pump(const Duration(milliseconds: 50));
      await pumpOnScreen(tester, const SizedBox());
      await tester.pump();
      expect(isDone, isTrue);
    });

    testWidgets('animates from didUpdateWidget', (tester) async {
      Widget build({required bool isSelected}) => Column(
            children: [
              // It would throw if the controller told it to build in a build.
              ValueListenableBuilder(
                valueListenable: controller,
                builder: (context, metrics, child) => const SizedBox(),
              ),
              Expanded(
                child: _ZoomOnSelect(
                  controller: controller,
                  isSelected: isSelected,
                ),
              ),
            ],
          );
      await pumpOnScreen(tester, build(isSelected: false));
      await pumpOnScreen(tester, build(isSelected: true));
      expect(tester.takeException(), isNull);
      await tester.pump(const Duration(milliseconds: 16));
      expect(controller.value!.scale, lessThan(3));
      await tester.pumpAndSettle();
      expect(controller.value!.scale, 3);
    });
  });

  group('animateToScaleState', () {
    testWidgets('only takes the states that have a scale', (tester) async {
      await pumpOnScreen(tester, view(controller));
      expect(
        () => controller.animateToScaleState(PhotoViewScaleState.zoomedIn),
        throwsAssertionError,
      );
    });

    testWidgets(
        'ends at the right scale if the view is resized meanwhile (#421)',
        (tester) async {
      await pumpOnScreen(tester, view(controller));
      controller.animateToScaleState(PhotoViewScaleState.covering);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      setScreenSize(tester, const Size(300, 200));
      await tester.pump(const Duration(milliseconds: 16));
      expect(
        controller.value?.scale,
        greaterThan(2),
        reason: 'it does not jump to the end',
      );
      await tester.pumpAndSettle();
      expect(controller.value?.scale, 2);
      expect(controller.value?.scaleState, PhotoViewScaleState.covering);
      expect(childRect(tester).size, const Size(400, 200));
    });

    testWidgets('keeps a state that has the scale of the initial one',
        (tester) async {
      await pumpOnScreen(
        tester,
        view(controller, childSize: const Size(200, 200)),
      );
      controller.animateToScaleState(PhotoViewScaleState.covering);
      await tester.pumpAndSettle();
      expect(controller.value?.scaleState, PhotoViewScaleState.covering);
      await pumpOnScreen(
        tester,
        view(controller, childSize: const Size(200, 200)),
        screen: const Size(800, 400),
      );
      expect(controller.value?.scale, 4);
    });

    testWidgets('takes the short way back from a rotation', (tester) async {
      await pumpOnScreen(tester, view(controller));
      controller.jumpTo(rotation: 2 * math.pi - 0.2);
      final rotations = <double>[];
      controller
        ..addListener(() => rotations.add(controller.value!.rotation))
        ..animateToScaleState(PhotoViewScaleState.initial);
      await tester.pumpAndSettle();
      expect(rotations, everyElement(inInclusiveRange(-0.2001, 0)));
      expect(rotations.last, 0);
    });

    testWidgets('goes back to the initial rotation', (tester) async {
      final controller = PhotoViewController(initialRotation: math.pi / 2);
      addTearDown(controller.dispose);
      await pumpOnScreen(
        tester,
        PhotoView.customChild(controller: controller, child: child),
      );
      controller
        ..jumpTo(scale: 5)
        ..reset();
      expect(controller.value!.rotation, math.pi / 2);

      controller
        ..jumpTo(scale: 5)
        ..animateToScaleState(PhotoViewScaleState.initial).ignore();
      await tester.pumpAndSettle();
      expect(controller.value!.rotation, math.pi / 2);
    });
  });

  group('reset', () {
    testWidgets('goes back to the start (#222, #62)', (tester) async {
      controller = PhotoViewController(
        initialPosition: const Offset(20, 10),
        initialRotation: 0.1,
      );
      await pumpOnScreen(
        tester,
        view(controller, initialScale: const PhotoViewScale.absolute(5)),
      );
      final start = controller.value;
      expect(start?.position, const Offset(20, 10));
      expect(start?.rotation, 0.1);
      controller
        ..jumpTo(scale: 8, position: const Offset(100, 100), rotation: 2)
        ..reset();
      expect(controller.value, start);
      expect(controller.value?.scaleState, PhotoViewScaleState.initial);
    });

    testWidgets('lets the next double tap zoom in', (tester) async {
      await pumpOnScreen(tester, view(controller));
      controller
        ..jumpTo(scale: 3)
        ..reset();
      await doubleTapAt(tester, center);
      expect(controller.value?.scale, 4);
    });

    testWidgets('stops an animation to another scale state', (tester) async {
      await pumpOnScreen(tester, view(controller));
      controller.animateToScaleState(PhotoViewScaleState.covering);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      controller.reset();
      await tester.pumpAndSettle();
      expect(controller.value?.scale, 2);
    });

    test('before there is any content, forgets the jumps', () {
      controller
        ..jumpTo(scale: 3)
        ..reset();
      expect(controller.value, isNull);
    });
  });

  group('life', () {
    testWidgets('a view cannot use a controller that is disposed of',
        (tester) async {
      controller.dispose();
      await pumpOnScreen(tester, view(controller));
      expect(
        tester.takeException(),
        isFlutterError.having(
          (error) => error.message,
          'message',
          contains('used after being disposed'),
        ),
      );
    });

    testWidgets('the next view starts where the previous one was',
        (tester) async {
      await pumpOnScreen(tester, view(controller));
      controller.jumpTo(scale: 6, position: const Offset(50, 60), rotation: 1);
      await pumpOnScreen(tester, const SizedBox());
      expect(controller.isAttached, isFalse);
      expect(controller.value?.scale, 6);

      await pumpOnScreen(tester, view(controller));
      expect(controller.value?.scale, 6);
      expect(controller.value?.position, const Offset(50, 60));
      final context = tester.element(find.byKey(childKey));
      final box = context.findRenderObject()! as RenderBox;
      expect(
        box.localToGlobal(const Offset(100, 50)),
        within<Offset>(distance: 1e-6, from: center + const Offset(50, 60)),
        reason: 'it is also painted there',
      );
    });

    testWidgets('can be moved while no view uses it', (tester) async {
      await pumpOnScreen(tester, view(controller));
      await pumpOnScreen(tester, const SizedBox());
      var calls = 0;
      controller
        ..addListener(() => calls++)
        ..jumpTo(scale: 6);
      expect(calls, 1);
      await pumpOnScreen(tester, view(controller));
      expect(childRect(tester).width, 1200);
    });

    testWidgets('can be disposed of before the view (#443)', (tester) async {
      await pumpOnScreen(tester, view(controller));
      controller.dispose();
      await doubleTapAt(tester, center);
      expect(childRect(tester).width, 800, reason: 'it goes on without it');
      await pumpOnScreen(tester, const SizedBox());
      expect(tester.takeException(), isNull);
    });

    testWidgets('can be disposed of in the same frame as the view',
        (tester) async {
      await pumpOnScreen(tester, const _Owner());
      await pumpOnScreen(tester, const SizedBox());
      expect(tester.takeException(), isNull);
    });

    testWidgets('leaves no listener behind (#71, #78)', (tester) async {
      for (var i = 0; i < 3; i++) {
        await pumpOnScreen(tester, view(controller));
        await pumpOnScreen(tester, const SizedBox());
      }
      expect(controller.isAttached, isFalse);
      // Only this protected member tells whether a listener was left behind.
      // ignore: invalid_use_of_protected_member
      expect(controller.hasListeners, isFalse);
    });

    testWidgets('remembers the end of an animation that nobody sees end',
        (tester) async {
      await pumpOnScreen(tester, view(controller));
      controller
        ..jumpTo(scale: 6, rotation: 0.5, position: const Offset(150, 100))
        ..animateToScaleState(PhotoViewScaleState.initial).ignore();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      await pumpOnScreen(tester, const SizedBox());
      await pumpOnScreen(tester, view(controller));
      expect(controller.value?.scale, 2);
      expect(controller.value?.rotation, 0);
      expect(controller.value?.position, Offset.zero);
    });

    testWidgets('a view goes on through a GlobalKey move', (tester) async {
      final key = GlobalKey();
      await pumpOnScreen(tester, view(controller, key: key));
      controller.jumpTo(scale: 3);
      await pumpOnScreen(tester, Center(child: view(controller, key: key)));
      controller.jumpTo(scale: 6);
      await tester.pump();
      expect(childRect(tester).width, 1200);
      expect(tester.takeException(), isNull);
    });
  });

  group('another controller', () {
    testWidgets('gets all the calls and tells its listeners', (tester) async {
      final other = PhotoViewController();
      var calls = 0;
      await pumpOnScreen(tester, view(controller));
      other.addListener(() => calls++);
      await pumpOnScreen(tester, view(other));
      expect(controller.isAttached, isFalse);
      expect(other.value?.scale, 2);
      expect(calls, 1);

      other.jumpTo(scale: 6);
      controller.jumpTo(scale: 1);
      await tester.pump();
      expect(childRect(tester).width, 1200);
      other.jumpTo(position: const Offset(9999, 0));
      expect(other.value?.position, const Offset(400, 0));

      await doubleTapAt(tester, center);
      expect(other.value?.scale, 2);
    });

    testWidgets('brings what it remembers', (tester) async {
      final other = PhotoViewController()..jumpTo(scale: 5);
      await pumpOnScreen(tester, view(controller));
      controller.jumpTo(rotation: 1);
      await pumpOnScreen(tester, view(other));
      expect(childRect(tester).width, 1000);
      await pumpOnScreen(tester, view(controller));
      expect(controller.value?.rotation, 1);
      expect(controller.value?.scale, 2);
    });

    testWidgets('can replace one that is animating', (tester) async {
      final other = PhotoViewController();
      await pumpOnScreen(tester, view(controller));
      controller.animateTo(scale: 6);
      await tester.pump(const Duration(milliseconds: 100));
      await pumpOnScreen(tester, view(other));
      await tester.pumpAndSettle();
      expect(other.value?.scale, 2);
    });

    testWidgets('replaces the one that the view created, which is disposed of',
        (tester) async {
      PhotoViewController? own;
      Widget view(PhotoViewController? controller) => PhotoViewCallbacks(
            onTransformChanged: (n) => own ??= n.controller,
            child: PhotoView.customChild(
              childSize: const Size(100, 200),
              controller: controller,
              child: child,
            ),
          );
      await pumpOnScreen(tester, view(null));
      final first = own!;
      final controller = PhotoViewController();
      await pumpOnScreen(tester, view(controller));
      expect(() => first.addListener(() {}), throwsFlutterError);
      await pumpOnScreen(tester, const SizedBox());
      expect(controller.dispose, returnsNormally);
    });

    testWidgets('can come after the first one is disposed of', (tester) async {
      final key = GlobalKey();
      await pumpOnScreen(tester, view(controller, key: key));
      controller.dispose();
      await pumpOnScreen(tester, Center(child: view(controller, key: key)));
      expect(tester.takeException(), isNull);
      await pumpOnScreen(tester, view(PhotoViewController(), key: key));
      expect(tester.takeException(), isNull);
    });

    testWidgets('null leaves the content as it is', (tester) async {
      await pumpOnScreen(tester, view(controller));
      controller.jumpTo(scale: 5);
      await pumpOnScreen(tester, view(null));
      expect(childRect(tester).width, 1000);
      controller.dispose();
      await doubleTapAt(tester, center);
      expect(childRect(tester).width, 400);
    });

    testWidgets('cannot be the one of another view', (tester) async {
      await pumpOnScreen(
        tester,
        Column(
          children: [
            Expanded(child: view(controller)),
            Expanded(child: view(controller)),
          ],
        ),
      );
      expect(
        tester.takeException(),
        isFlutterError.having(
          (error) => error.message,
          'message',
          contains('more than one PhotoView'),
        ),
      );
    });

    testWidgets('may go from one view to another in one frame', (tester) async {
      await pumpOnScreen(tester, view(controller, key: const ValueKey(1)));
      await pumpOnScreen(tester, view(controller, key: const ValueKey(2)));
      expect(tester.takeException(), isNull);
      controller.jumpTo(scale: 6);
      await tester.pump();
      expect(childRect(tester).width, 1200);
    });
  });

  group('a finger on the photo', () {
    const target = Offset(-300, 0);
    final moves =
        <String, Future<void> Function(WidgetTester, PhotoViewController)>{
      'jumpTo': (tester, controller) async {
        controller.jumpTo(position: target);
      },
      'an animateTo that has ended': (tester, controller) async {
        controller.animateTo(position: target).ignore();
        await tester.pumpAndSettle();
      },
      'an animateTo without a duration': (tester, controller) async {
        controller
            .animateTo(position: target, duration: Duration.zero)
            .ignore();
        await tester.pump();
      },
    };
    for (final MapEntry(key: name, value: move) in moves.entries) {
      testWidgets('does not take it back after $name', (tester) async {
        final controller = PhotoViewController();
        addTearDown(controller.dispose);
        await pumpOnScreen(
          tester,
          PhotoView.customChild(
            childSize: const Size(200, 200),
            initialScale: const PhotoViewScale.absolute(8),
            controller: controller,
            child: child,
          ),
        );
        final finger = await tester.startGesture(const Offset(200, 200));
        await finger.moveBy(const Offset(40, 0));
        await finger.moveBy(const Offset(50, 0));
        expect(controller.value!.position.dx, greaterThan(0));
        await move(tester, controller);
        expect(controller.value!.position, target);
        await finger.moveBy(const Offset(1, 0));
        expect(controller.value!.position, target);
        await lift(tester, [finger]);
        expect(controller.value!.position, target);

        // The next touch can move the photo again.
        await tester.dragFrom(const Offset(200, 200), const Offset(100, 0));
        await tester.pumpAndSettle();
        expect(controller.value!.position.dx, greaterThan(target.dx + 50));
      });
    }

    testWidgets('does not undo a reset in the middle of a pinch',
        (tester) async {
      final controller = PhotoViewController();
      addTearDown(controller.dispose);
      await pumpOnScreen(
        tester,
        PhotoView.customChild(
          childSize: const Size(200, 100),
          controller: controller,
          child: child,
        ),
      );
      final fingers = await pinch(tester, const Offset(200, 200));
      expect(controller.value!.scale, greaterThan(3));
      controller.reset();
      await fingers.first.moveBy(const Offset(-10, 0));
      await tester.pump();
      expect(controller.value!.scale, 2);
      await lift(tester, fingers);
      expect(controller.value!.scale, 2);
    });
  });

  testWidgets(
      'a photo that loses its controller during an animation gets to its end',
      (tester) async {
    final controller = PhotoViewController();
    addTearDown(controller.dispose);
    Widget view(PhotoViewController? controller) => PhotoView.customChild(
          controller: controller,
          childSize: const Size(200, 100),
          child: child,
        );
    await pumpOnScreen(tester, view(controller));
    controller
      ..jumpTo(scale: 6, rotation: 0.5, position: const Offset(150, 100))
      ..animateToScaleState(PhotoViewScaleState.initial).ignore();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    await pumpOnScreen(tester, view(null));
    await tester.pumpAndSettle();
    expect(childRect(tester), const Rect.fromLTWH(0, 100, 400, 200));
    // The controller that was removed also has the values of the end.
    expect(controller.value!.scale, 2);
    expect(controller.value!.rotation, 0);
    expect(controller.value!.position, Offset.zero);
  });

  group('calls while another image loads', () {
    Future<PhotoViewController> showNext(
      WidgetTester tester,
      void Function(PhotoViewController controller) call, {
      Size size = const Size(400, 200),
    }) async {
      final small = await createImage(tester, width: 200);
      final next = await createImage(
        tester,
        width: size.width.toInt(),
        height: size.height.toInt(),
      );
      final controller = PhotoViewController();
      addTearDown(controller.dispose);
      Future<void> show(ImageProvider image) =>
          pumpOnScreen(tester, PhotoView(image: image, controller: controller));

      await show(TestImageProvider.loaded(small));
      final provider = TestImageProvider();
      await show(provider);
      call(controller);
      provider.completer.emitFrame(next);
      await tester.pump();
      return controller;
    }

    testWidgets('decide how it starts', (tester) async {
      final controller = await showNext(tester, (c) => c.jumpTo(scale: 3));
      expect(controller.value!.scale, 3);
    });

    testWidgets('add up, and the last call for each value counts',
        (tester) async {
      final controller = await showNext(tester, (c) {
        c
          ..jumpTo(scale: 3)
          ..jumpTo(scale: 5, position: Offset.zero, rotation: 0)
          ..jumpTo(rotation: 1);
      });
      expect(controller.value!.scale, 5);
      expect(controller.value!.rotation, 1);
    });

    testWidgets('can go back to the start', (tester) async {
      final controller = await showNext(tester, (c) {
        c
          ..jumpTo(scale: 3)
          ..reset();
      });
      expect(controller.value!.scale, 1);
      expect(controller.value!.scaleState, PhotoViewScaleState.initial);
    });

    testWidgets('zoom at a point only once', (tester) async {
      const point = Offset(300, 200);
      late final Offset grabbed;
      final controller = await showNext(
        tester,
        size: const Size(200, 100),
        (c) {
          grabbed = c.value!.localToChild(point);
          c.jumpTo(scale: 6, focalPoint: point);
        },
      );
      expect(
        controller.value!.localToChild(point),
        within<Offset>(distance: 1e-6, from: grabbed),
      );
    });
  });

  group('the way to covering', () {
    testWidgets('counts as zoomed in from the start', (tester) async {
      final controller = PhotoViewController();
      addTearDown(controller.dispose);
      await pumpOnScreen(
        tester,
        PhotoView.customChild(
          controller: controller,
          childSize: const Size(200, 100),
          child: child,
        ),
      );
      // It is smaller than at the start, and it is going to cover the view.
      controller.jumpTo(scale: 1);
      final isZoomedIn = <bool>[];
      controller
        ..addListener(() => isZoomedIn.add(controller.value!.isZoomedIn))
        ..animateToScaleState(PhotoViewScaleState.covering).ignore();
      await tester.pumpAndSettle(const Duration(milliseconds: 16));
      expect(controller.value!.scale, 4);
      expect(isZoomedIn, everyElement(isTrue));

      // The original size is smaller than the initial one.
      isZoomedIn.clear();
      controller.animateToScaleState(PhotoViewScaleState.originalSize).ignore();
      await tester.pumpAndSettle(const Duration(milliseconds: 16));
      expect(controller.value!.scale, 1);
      expect(isZoomedIn, everyElement(isFalse));
    });
  });

  for (final isRemoved in [true, false]) {
    testWidgets(
        'the listeners hear where an animation went '
        '${isRemoved ? 'if the view goes away' : 'if it loses its space'}',
        (tester) async {
      final controller = PhotoViewController();
      addTearDown(controller.dispose);
      double? heard;
      controller.addListener(() => heard = controller.value?.scale);
      Widget build({required double height}) => Center(
            child: SizedBox(
              height: height,
              child: PhotoView.customChild(
                childSize: const Size(200, 100),
                controller: controller,
                child: child,
              ),
            ),
          );
      await pumpOnScreen(tester, build(height: 400));
      controller.animateToScaleState(PhotoViewScaleState.covering).ignore();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(heard, controller.value!.scale);

      await pumpOnScreen(
        tester,
        isRemoved ? const SizedBox() : build(height: 0),
      );
      expect(controller.value!.scale, 4);
      expect(heard, 4);
    });
  }

  group('what a controller remembers and allows', () {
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

    testWidgets('another key starts again, unless the controller remembers',
        (tester) async {
      final image = await createImage(tester);
      Widget view(Key? key, {PhotoViewController? controller}) => PhotoView(
            key: key,
            image: TestImageProvider.loaded(image),
            controller: controller,
          );
      Rect rect() => tester.getRect(find.byType(RawImage));
      await pumpOnScreen(tester, view(null));
      await lift(tester, await pinch(tester, center));
      final zoomed = rect();
      expect(zoomed.width, greaterThan(500));
      await pumpOnScreen(tester, view(null));
      expect(rect(), zoomed);
      await pumpOnScreen(tester, view(const ValueKey(1)));
      expect(rect(), const Rect.fromLTWH(0, 0, 400, 400));

      await pumpOnScreen(
        tester,
        view(const ValueKey(2), controller: controller),
      );
      controller.jumpTo(scale: 8);
      await pumpOnScreen(
        tester,
        view(const ValueKey(3), controller: controller),
      );
      expect(rect().width, 800);
    });

    testWidgets('a controller can go past the limits, and a gesture comes back',
        (tester) async {
      await pumpOnScreen(
        tester,
        view(
          minScale: const PhotoViewScale.absolute(1.5),
          maxScale: const PhotoViewScale.absolute(3),
        ),
      );
      for (final (scale, limit) in [(6.0, 3.0), (0.5, 1.5)]) {
        controller.jumpTo(scale: scale);
        await tester.pumpAndSettle();
        expect(childRect(tester).width, 200 * scale);
        await tester.dragFrom(center, const Offset(60, 0));
        await tester.pumpAndSettle();
        expect(childRect(tester).width, 200 * limit);
      }
    });
  });

  group('state and resizing', () {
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

    /// Double taps, and returns while the animation after it is halfway.
    Future<void> startDoubleTap(WidgetTester tester) async {
      await tester.tapAt(center);
      await tester.pump(const Duration(milliseconds: 60));
      await tester.tapAt(center);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
    }

    /// Starts an animation from [start], and returns while it is halfway.
    ///
    /// From initial it goes to covering, and from any other state to initial.
    Future<void> startAnimation(
      WidgetTester tester,
      PhotoViewScaleState start,
    ) async {
      controller.animateToScaleState(start).ignore();
      await tester.pumpAndSettle();
      if (start == PhotoViewScaleState.initial) {
        await startDoubleTap(tester);
      } else {
        controller.animateToScaleState(PhotoViewScaleState.initial).ignore();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(controller.value!.scale, inExclusiveRange(2, 4));
    }

    /// How wide the photo ends if the phone is turned on the way.
    Future<double> widthOnATurnedPhone(
      WidgetTester tester,
      PhotoViewScaleState start,
    ) async {
      final widget = view(childSize: const Size(200, 100));
      await pumpOnScreen(tester, widget);
      await startAnimation(tester, start);
      await pumpOnScreen(tester, widget, screen: const Size(300, 200));
      await tester.pumpAndSettle();
      await tester.pump(kDoubleTapTimeout);
      return childRect(tester).width;
    }

    /// How wide the photo ends if it gets another image during the animation
    /// from [start].
    Future<double> widthOfAnotherImage(
      WidgetTester tester,
      PhotoViewScaleState start,
    ) async {
      final small = await createImage(tester, width: 200, height: 100);
      final big = await createImage(tester, width: 800, height: 200);
      Widget build(ui.Image image) => PhotoView(
            image: TestImageProvider.loaded(image),
            controller: controller,
          );
      await pumpOnScreen(tester, build(small));
      await startAnimation(tester, start);
      await pumpOnScreen(tester, build(big));
      await tester.pumpAndSettle();
      await tester.pump(kDoubleTapTimeout);
      final image = find.byType(RawImage);
      expect(
        tester.getSize(image),
        const Size(800, 200),
        reason: 'the other image',
      );
      return tester.getRect(image).width;
    }

    testWidgets('a photo that comes back is where its controller remembers',
        (tester) async {
      final taps = <PhotoViewMetrics?>[];
      Widget build() => PhotoViewCallbacks(
            onTapUp: (notification) => taps.add(notification.metrics),
            child: view(initialScale: const PhotoViewScale.absolute(4)),
          );
      await pumpOnScreen(tester, build());
      final finger = await tester.startGesture(center);
      await finger.moveBy(const Offset(40, 0));
      await finger.moveBy(const Offset(50, 0));
      await finger.moveBy(const Offset(50, 0));
      await tester.pump(const Duration(seconds: 1));
      await lift(tester, [finger]);
      expect(childRect(tester).center, center + const Offset(100, 0));

      await pumpOnScreen(tester, const SizedBox());
      await pumpOnScreen(tester, build());
      expect(childRect(tester).center, center + const Offset(100, 0));
      await tester.tapAt(center);
      await tester.pump(kDoubleTapTimeout);
      expect(taps.single?.position, const Offset(100, 0));
      expect(taps.single, controller.value);
    });

    testWidgets('after reset(), the photo adapts when the phone is turned',
        (tester) async {
      final widget = view(childSize: const Size(200, 100));
      await pumpOnScreen(tester, widget);
      await lift(tester, await pinch(tester, center));
      expect(childRect(tester).width, greaterThan(500));
      controller.reset();
      await tester.pump();
      expect(childRect(tester).width, 400);
      await pumpOnScreen(tester, widget, screen: const Size(800, 400));
      expect(childRect(tester).width, 800);
    });

    testWidgets('reset() works from every scale state', (tester) async {
      await pumpOnScreen(tester, view(childSize: const Size(200, 100)));
      final initial = controller.value!;
      final goTo = <PhotoViewScaleState, VoidCallback>{
        for (final state in [
          PhotoViewScaleState.initial,
          PhotoViewScaleState.covering,
          PhotoViewScaleState.originalSize,
        ])
          state: () => controller.animateToScaleState(state).ignore(),
        PhotoViewScaleState.zoomedIn: () => controller.jumpTo(scale: 3),
        PhotoViewScaleState.zoomedOut: () => controller.jumpTo(scale: 1.5),
      };
      for (final state in PhotoViewScaleState.values) {
        goTo[state]!();
        await tester.pumpAndSettle();
        expect(controller.value!.scaleState, state);
        controller.reset();
        await tester.pumpAndSettle();
        expect(controller.value, initial, reason: '$state');
        expect(childRect(tester).width, 400);
      }
    });

    testWidgets('nothing is told about a PhotoView that is gone',
        (tester) async {
      final events = <PhotoViewNotification>[];
      Widget build({required bool isThere}) =>
          NotificationListener<PhotoViewNotification>(
            onNotification: (notification) {
              events.add(notification);
              return false;
            },
            child: isThere ? view() : const SizedBox(),
          );

      // The view goes away during the animation of a double tap.
      await pumpOnScreen(tester, build(isThere: true));
      await startDoubleTap(tester);
      expect(events.last, isA<PhotoViewTransformNotification>());
      events.clear();
      await pumpOnScreen(tester, build(isThere: false));
      await tester.pumpAndSettle();
      await tester.pump(kDoubleTapTimeout);
      controller.jumpTo(scale: 5);
      await tester.pump();
      expect(events, isEmpty);

      // The view goes away while two fingers are on it.
      await pumpOnScreen(tester, build(isThere: true));
      final fingers = await pinch(tester, center);
      expect(events.last, isA<PhotoViewTransformNotification>());
      events.clear();
      await pumpOnScreen(tester, build(isThere: false));
      await fingers.first.moveBy(const Offset(-20, 0));
      await lift(tester, fingers);
      expect(events, isEmpty);
    });

    testWidgets('a double tap ends at the scale for a phone that was turned',
        (tester) async {
      expect(
        await widthOnATurnedPhone(tester, PhotoViewScaleState.initial),
        moreOrLessEquals(400),
      );
    });

    testWidgets(
        'going back to initial ends at the scale for a phone that was turned',
        (tester) async {
      expect(
        await widthOnATurnedPhone(tester, PhotoViewScaleState.covering),
        moreOrLessEquals(300),
      );
    });

    testWidgets('a double tap ends at the scale for an image that came later',
        (tester) async {
      expect(
        await widthOfAnotherImage(tester, PhotoViewScaleState.initial),
        moreOrLessEquals(1600),
      );
    });

    testWidgets(
        'going back to initial ends at the scale for an image that came later',
        (tester) async {
      expect(
        await widthOfAnotherImage(tester, PhotoViewScaleState.covering),
        moreOrLessEquals(400),
      );
    });

    testWidgets(
        'moving a photo with an initialScale below its minScale is not a zoom',
        (tester) async {
      final states = <PhotoViewScaleState>[];
      await pumpOnScreen(
        tester,
        PhotoViewCallbacks(
          onScaleStateChanged: (n) => states.add(n.scaleState),
          child: view(
            childSize: const Size(200, 100),
            initialScale: const PhotoViewScale.contained(0.5),
            minScale: const PhotoViewScale.absolute(3),
          ),
        ),
      );
      expect(controller.value!.scale, 3);
      await tester.dragFrom(center, const Offset(60, 0));
      await tester.pumpAndSettle();
      await tester.pump(kDoubleTapTimeout);
      expect(controller.value!.position.dx, greaterThan(0));
      expect(states, isEmpty);

      await doubleTapAt(tester, center);
      expect(states, [PhotoViewScaleState.covering]);
      expect(controller.value!.scale, 4);
    });

    testWidgets(
        'jumpTo before the photo is there does not change the initial scale',
        (tester) async {
      controller.jumpTo(scale: 2);
      await pumpOnScreen(tester, view(childSize: const Size(400, 400)));
      expect(childRect(tester).width, 800);
      expect(controller.value!.initialScale, 1);
      await doubleTapAt(tester, center);
      expect(childRect(tester).width, 400);
      expect(controller.value!.scaleState, PhotoViewScaleState.initial);
    });

    testWidgets('after another controller, the photo waits for another touch',
        (tester) async {
      final other = PhotoViewController()..jumpTo(scale: 6);
      addTearDown(other.dispose);
      await pumpOnScreen(tester, view());
      final [a, b] = await pinch(tester, center);
      await pumpOnScreen(tester, view(other: other));
      final remembered = other.value;
      for (var i = 0; i < 10; i++) {
        await a.moveBy(const Offset(-10, 0));
        await b.moveBy(const Offset(4, 6));
        await tester.pump();
      }
      expect(other.value, remembered);
      expect(childRect(tester).width, 1200);

      final c = await tester.startGesture(const Offset(200, 300), pointer: 3);
      await c.moveBy(const Offset(0, 60));
      expect(other.value, isNot(remembered));
      await lift(tester, [a, b, c]);
    });

    testWidgets('after a controller took the photo, a new touch pans it',
        (tester) async {
      await pumpOnScreen(
        tester,
        view(initialScale: const PhotoViewScale.absolute(8)),
      );
      final finger = await tester.startGesture(center);
      await finger.moveBy(const Offset(40, 0));
      await finger.moveBy(const Offset(50, 0));
      controller.animateTo(position: const Offset(-300, 0)).ignore();
      await tester.pump();
      for (var i = 0; i < 40; i++) {
        await finger.moveBy(const Offset(2, 0));
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(controller.value!.position, const Offset(-300, 0));
      await lift(tester, [finger]);

      final again = await tester.startGesture(center);
      await again.moveBy(const Offset(40, 0));
      await again.moveBy(const Offset(50, 0));
      expect(controller.value!.position, const Offset(-250, 0));
      await lift(tester, [again]);
    });

    testWidgets('two double taps end at the initialRotation', (tester) async {
      final controller = PhotoViewController(initialRotation: math.pi / 2);
      addTearDown(controller.dispose);
      await pumpOnScreen(
        tester,
        view(
          other: controller,
          childSize: const Size(200, 100),
          scaleStateCycle: (state) => state == PhotoViewScaleState.initial
              ? PhotoViewScaleState.covering
              : PhotoViewScaleState.initial,
        ),
      );
      await doubleTapAt(tester, center);
      expect(controller.value!.scale, 4);
      await doubleTapAt(tester, center);
      expect(controller.value!.scale, 2);
      expect(controller.value!.rotation, math.pi / 2);
      expect(
        childRect(tester),
        rectMoreOrLessEquals(const Rect.fromLTRB(100, 0, 300, 400)),
      );
    });
  });

  group('a PhotoViewController', () {
    testWidgets('has the scale state of the photo', (tester) async {
      final controller = newController();
      await pumpOnScreen(tester, view(controller));
      controller.jumpTo(
        scale: 6,
        position: const Offset(50, 60),
        rotation: 1,
      );
      expect(controller.value?.scale, 6);
      expect(controller.value?.position, const Offset(50, 60));
      expect(controller.value?.rotation, 1);
      expect(controller.value?.scaleState, PhotoViewScaleState.zoomedIn);

      controller.animateToScaleState(PhotoViewScaleState.originalSize);
      await tester.pumpAndSettle();
      expect(controller.value?.scale, 1);
      expect(controller.value?.scaleState, PhotoViewScaleState.originalSize);
    });

    testWidgets('the scale state agrees with the scale', (tester) async {
      final controller = newController();
      await pumpOnScreen(tester, view(controller));

      void expectAgreement(PhotoViewMetrics metrics) {
        expect(
          metrics.scale,
          switch (metrics.scaleState) {
            PhotoViewScaleState.initial => 2,
            PhotoViewScaleState.covering => 4,
            PhotoViewScaleState.originalSize => 1,
            PhotoViewScaleState.zoomedIn => greaterThan(2),
            PhotoViewScaleState.zoomedOut => lessThan(2),
          },
          reason: '$metrics',
        );
      }

      // Without an animation, they agree in each value that a listener hears.
      final heard = <PhotoViewMetrics>[];
      void listen() => heard.add(controller.value!);
      controller
        ..addListener(listen)
        ..jumpTo(scale: 3)
        ..jumpTo(scale: 1)
        ..jumpTo(scale: 2)
        ..jumpTo(scale: 5)
        ..reset();
      await lift(tester, await pinch(tester, center));
      await lift(tester, await pinch(tester, center, from: 200, to: 50));
      controller.removeListener(listen);
      expect(
        heard.map((metrics) => metrics.scaleState).toSet(),
        {
          PhotoViewScaleState.zoomedIn,
          PhotoViewScaleState.zoomedOut,
          PhotoViewScaleState.initial,
        },
      );
      heard.forEach(expectAgreement);

      // With an animation, they agree at the end.
      final states = <PhotoViewScaleState>[];
      for (var i = 0; i < 4; i++) {
        await doubleTapAt(tester, center);
        states.add(controller.value!.scaleState);
        expectAgreement(controller.value!);
      }
      expect(states, [
        PhotoViewScaleState.initial,
        PhotoViewScaleState.covering,
        PhotoViewScaleState.originalSize,
        PhotoViewScaleState.initial,
      ]);
    });

    testWidgets('the scale state says where an animation goes', (tester) async {
      final controller = newController();
      await pumpOnScreen(tester, view(controller));
      final heard = <PhotoViewMetrics>[];
      controller
        ..addListener(() => heard.add(controller.value!))
        ..animateToScaleState(PhotoViewScaleState.covering);
      await tester.pumpAndSettle();
      expect(heard.first.scale, 2);
      expect(heard.last.scale, 4);
      expect(
        heard.map((metrics) => metrics.scaleState).toSet(),
        {PhotoViewScaleState.covering},
      );
    });

    testWidgets('tells an app the scale state and the scale', (tester) async {
      await pumpOnScreen(tester, const _ZoomLabel());
      await tester.pump();
      expect(find.text('initial 2.0'), findsOneWidget);
      await doubleTapAt(tester, center);
      expect(find.text('covering 4.0'), findsOneWidget);
      await pumpOnScreen(tester, const SizedBox());
      expect(tester.takeException(), isNull);
    });

    testWidgets('jumpTo changes the scale', (tester) async {
      final controller = newController();
      await pumpOnScreen(
        tester,
        view(controller, initialScale: const PhotoViewScale.absolute(5)),
      );
      expect(childRect(tester).width, 1000);
      controller.jumpTo(scale: 2);
      await tester.pump();
      expect(childRect(tester), const Rect.fromLTWH(0, 100, 400, 200));
    });

    testWidgets('jumpTo changes several values with one call', (tester) async {
      final controller = newController();
      await pumpOnScreen(
        tester,
        view(controller, initialScale: const PhotoViewScale.absolute(5)),
      );
      var calls = 0;
      controller
        ..addListener(() => calls++)
        ..jumpTo(scale: 2, rotation: 1);
      await tester.pump();
      expect(calls, 1);
      // The middle of the right side is 100 pixels away from the center.
      expect(
        screenAt(tester, const Offset(200, 50)),
        closeToOffset(center + Offset.fromDirection(1, 100.0 * 2)),
      );
    });

    testWidgets('a listener hears every kind of change', (tester) async {
      final controller = newController();
      await pumpOnScreen(tester, view(controller));
      final heard = <PhotoViewMetrics>[];
      controller
        ..addListener(() => heard.add(controller.value!))
        ..jumpTo(scale: 8);
      expect(heard.single.scale, 8);
      heard.clear();
      await tester.dragFrom(center, const Offset(60, 0));
      expect(heard.last.position.dx, greaterThan(30));
      controller.jumpTo(rotation: 1);
      expect(heard.last.rotation, 1);
      await tester.pumpAndSettle();
    });

    testWidgets('a ValueListenableBuilder follows the photo', (tester) async {
      final controller = newController();
      await pumpOnScreen(
        tester,
        Column(
          children: [
            Expanded(child: view(controller)),
            ValueListenableBuilder(
              valueListenable: controller,
              builder: (context, metrics, child) {
                return Text('${metrics?.scale} at ${metrics?.position.dx}');
              },
            ),
          ],
        ),
      );
      controller.jumpTo(scale: 6, position: const Offset(50, 0));
      await tester.pump();
      expect(find.text('6.0 at 50.0'), findsOneWidget);
    });

    testWidgets('animateToScaleState moves the photo to the scale of a state',
        (tester) async {
      final controller = newController();
      await pumpOnScreen(tester, view(controller));
      controller.animateToScaleState(PhotoViewScaleState.covering);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(childRect(tester).width, inExclusiveRange(400, 800));
      await tester.pumpAndSettle();
      expect(childRect(tester), const Rect.fromLTWH(-200, 0, 800, 400));
    });

    testWidgets('value has the scale state', (tester) async {
      final controller = newController();
      expect(controller.value?.scaleState, isNull);
      await pumpOnScreen(tester, view(controller));
      expect(controller.value?.scaleState, PhotoViewScaleState.initial);
      await doubleTapAt(tester, center);
      expect(controller.value?.scaleState, PhotoViewScaleState.covering);
      await lift(tester, await pinch(tester, center));
      expect(controller.value?.scaleState, PhotoViewScaleState.zoomedIn);
    });

    testWidgets('a listener and onScaleStateChanged tell the scale state',
        (tester) async {
      final controller = newController();
      final heard = <PhotoViewScaleState>[];
      final called = <PhotoViewScaleState>[];
      await pumpOnScreen(
        tester,
        PhotoViewCallbacks(
          onScaleStateChanged: (n) => called.add(n.scaleState),
          child: view(controller),
        ),
      );
      controller.addListener(() {
        final state = controller.value!.scaleState;
        if (heard.isEmpty || heard.last != state) heard.add(state);
      });
      for (var i = 0; i < 3; i++) {
        await doubleTapAt(tester, center);
      }
      expect(called, [
        PhotoViewScaleState.covering,
        PhotoViewScaleState.originalSize,
        PhotoViewScaleState.initial,
      ]);
      expect(heard, called);
    });

    testWidgets(
        'jumpTo, animateTo, animateToScaleState and reset move the photo',
        (tester) async {
      final controller = newController();
      // Contained at 1. The middle of its right side is 200 pixels away from
      // the center.
      const childSize = Size(400, 300);
      await pumpOnScreen(tester, view(controller, childSize: childSize));

      controller.jumpTo(scale: 2);
      await tester.pump();
      expect(childRect(tester).size, childSize * 2);

      controller.jumpTo(
        scale: 2,
        position: const Offset(40, 0),
        rotation: 0.5,
      );
      await tester.pump();
      final middle = center + const Offset(40, 0);
      expect(
        screenAt(tester, childSize.center(Offset.zero)),
        closeToOffset(middle),
      );
      expect(
        screenAt(tester, childSize.centerRight(Offset.zero)),
        closeToOffset(middle + Offset.fromDirection(0.5, 200.0 * 2)),
      );

      const focalPoint = Offset(120, 80);
      final pixel = pixelAt(tester, focalPoint);
      controller.jumpTo(scale: 3, focalPoint: const Offset(120, 80));
      await tester.pump();
      expect(controller.value?.scale, 3);
      expect(pixelAt(tester, focalPoint), closeToOffset(pixel));

      controller.jumpTo(scale: 2);
      var isDone = false;
      controller
          .animateTo(
            scale: 3,
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOut,
          )
          .then((_) => isDone = true);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(
        controller.value?.scale,
        moreOrLessEquals(2 + Curves.easeOut.transform(0.5)),
      );
      expect(isDone, isFalse);
      await tester.pump(const Duration(milliseconds: 101));
      expect(controller.value?.scale, 3);
      expect(isDone, isTrue);

      controller.animateToScaleState(PhotoViewScaleState.covering);
      await tester.pumpAndSettle();
      expect(childRect(tester).height, moreOrLessEquals(400));
      expect(childRect(tester).width, greaterThan(400));

      controller.reset();
      await tester.pump();
      expect(childRect(tester), const Rect.fromLTWH(0, 50, 400, 300));
    });

    testWidgets('what is not passed stays as it is', (tester) async {
      final controller = newController();
      await pumpOnScreen(tester, view(controller));
      (double, Offset, double) now() {
        final metrics = controller.value!;
        return (metrics.scale, metrics.position, metrics.rotation);
      }

      controller.jumpTo(
        scale: 8,
        position: const Offset(30, 20),
        rotation: 0.5,
      );
      expect(now(), (8.0, const Offset(30, 20), 0.5));
      controller.jumpTo(scale: 7);
      expect(now(), (7.0, const Offset(30, 20), 0.5));
      controller.jumpTo(position: const Offset(-10, 0));
      expect(now(), (7.0, const Offset(-10, 0), 0.5));
      controller.jumpTo(rotation: 0.25);
      expect(now(), (7.0, const Offset(-10, 0), 0.25));

      controller.animateTo(scale: 8);
      await tester.pumpAndSettle();
      expect(now(), (8.0, const Offset(-10, 0), 0.25));
      controller.animateTo(rotation: 0);
      await tester.pumpAndSettle();
      expect(now(), (8.0, const Offset(-10, 0), 0.0));
    });

    testWidgets('focalPoint stays as much as the limits allow', (tester) async {
      final controller = newController();
      await pumpOnScreen(tester, view(controller));
      const point = Offset(120, 180);
      final pixel = pixelAt(tester, point);
      controller.jumpTo(scale: 3, focalPoint: point);
      await tester.pump();
      // It is 600x300 now. It is not as tall as the view, so it stays in the
      // middle, and cannot move down to keep the point.
      expect(childRect(tester).top, 50);
      expect(screenAt(tester, pixel).dx, moreOrLessEquals(point.dx));
      expect(screenAt(tester, pixel).dy, moreOrLessEquals(170));

      controller.jumpTo(scale: 8, focalPoint: point);
      final filled = controller.value!.localToChild(point);
      controller.jumpTo(scale: 5, focalPoint: point);
      await tester.pump();
      expect(screenAt(tester, filled), closeToOffset(point));
    });

    testWidgets('animateTo does not take a position and a focalPoint',
        (tester) async {
      final controller = newController();
      await pumpOnScreen(tester, view(controller));
      expect(
        () => controller.animateTo(
          scale: 3,
          position: Offset.zero,
          focalPoint: center,
        ),
        throwsAssertionError,
      );
    });

    testWidgets('animateTo completes when something else moves the photo',
        (tester) async {
      final others = <String, Future<void> Function(PhotoViewController)>{
        'a jump': (controller) async => controller.jumpTo(scale: 7),
        'a reset': (controller) async => controller.reset(),
        'another animation': (controller) async =>
            controller.animateTo(scale: 7).ignore(),
        'a scale state': (controller) async => controller
            .animateToScaleState(PhotoViewScaleState.covering)
            .ignore(),
        'a finger': (_) => tester.dragFrom(center, const Offset(60, 0)),
        'a double tap': (_) => doubleTapAt(tester, center),
        'another controller': (_) =>
            pumpOnScreen(tester, view(newController())),
      };
      for (final MapEntry(key: name, value: move) in others.entries) {
        await pumpOnScreen(tester, const SizedBox());
        final controller = newController()..jumpTo(scale: 6);
        await pumpOnScreen(tester, view(controller));
        var isDone = false;
        controller
            .animateTo(scale: 8, duration: const Duration(minutes: 1))
            .then((_) => isDone = true);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
        expect(isDone, isFalse, reason: name);
        await move(controller);
        await tester.pump();
        expect(isDone, isTrue, reason: name);
        await tester.pumpAndSettle();
      }
    });

    testWidgets(
        'animateTo completes if there is no photo yet or if the controller is '
        'disposed of', (tester) async {
      var isDone = false;
      final loading = newController();
      await pumpOnScreen(
        tester,
        PhotoView(image: TestImageProvider(), controller: loading),
      );
      loading.animateTo(scale: 3).then((_) => isDone = true);
      await tester.pump();
      expect(isDone, isTrue, reason: 'there is nothing to move yet');

      isDone = false;
      final disposed = PhotoViewController();
      await pumpOnScreen(tester, view(disposed));
      disposed.animateTo(scale: 3).then((_) => isDone = true);
      await tester.pump();
      disposed.dispose();
      await tester.pumpAndSettle();
      expect(isDone, isTrue, reason: 'the photo arrives without it');
    });

    testWidgets('animateTo waits while another screen covers the photo',
        (tester) async {
      final controller = newController();
      await pumpOnScreen(tester, view(controller));
      final navigator = tester.state<NavigatorState>(find.byType(Navigator))
        ..push(MaterialPageRoute<void>(builder: (_) => const SizedBox()));
      await tester.pumpAndSettle();
      var isDone = false;
      controller.animateTo(scale: 6).then((_) => isDone = true);
      await tester.pump();
      await tester.pump(const Duration(minutes: 1));
      expect(isDone, isFalse);

      navigator.pop();
      await tester.pumpAndSettle();
      expect(isDone, isTrue);
      expect(controller.value?.scale, 6);
    });

    testWidgets('reset jumps to the start without an animation',
        (tester) async {
      final controller = newController(
        initialPosition: const Offset(20, 10),
        initialRotation: 0.1,
      );
      await pumpOnScreen(
        tester,
        view(controller, initialScale: const PhotoViewScale.absolute(5)),
      );
      final start = controller.value!;
      expect(start.scale, 5);
      expect(start.position, const Offset(20, 10));
      expect(start.rotation, 0.1);

      void moveAway() => controller.jumpTo(
            scale: 8,
            position: const Offset(100, 100),
            rotation: 1,
          );

      moveAway();
      controller.reset();
      expect(controller.value, start);
      await tester.pump();
      expect(tester.hasRunningAnimations, isFalse);

      final scales = <double>{};
      controller.addListener(() => scales.add(controller.value!.scale));
      moveAway();
      scales.clear();
      controller.animateToScaleState(PhotoViewScaleState.initial);
      await tester.pumpAndSettle(const Duration(milliseconds: 16));
      expect(controller.value, start);
      expect(scales, hasLength(greaterThan(5)));

      moveAway();
      scales.clear();
      await doubleTapAt(tester, center);
      expect(controller.value, start);
      expect(scales, hasLength(greaterThan(5)));
    });

    testWidgets('after animateTo the fingers have to touch the photo again',
        (tester) async {
      final controller = newController()..jumpTo(scale: 8);
      await pumpOnScreen(tester, view(controller));
      final finger = await tester.startGesture(center);
      await finger.moveBy(const Offset(40, 0));
      await finger.moveBy(const Offset(30, 0));
      expect(controller.value?.position, const Offset(30, 0));

      controller.animateTo(position: const Offset(-300, 0));
      await tester.pump();
      for (var i = 0; i < 40; i++) {
        await finger.moveBy(const Offset(1, 0));
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(controller.value?.position, const Offset(-300, 0));
      await finger.up();
      await tester.pumpAndSettle();
      expect(controller.value?.position, const Offset(-300, 0));

      final again = await tester.startGesture(center);
      await again.moveBy(const Offset(40, 0));
      await again.moveBy(const Offset(30, 0));
      expect(controller.value?.position, const Offset(-270, 0));
      await again.up();
      await tester.pumpAndSettle();
    });
  });

  group('the value of a PhotoViewController', () {
    test('the controller is a ValueListenable of the metrics', () {
      expect(
        newController(),
        isA<ValueListenable<PhotoViewMetrics?>>(),
      );
    });

    testWidgets('a ValueListenableBuilder can show the scale', (tester) async {
      final image = await createImage(tester, width: 200);
      final provider = TestImageProvider();
      final controller = newController();
      await pumpOnScreen(
        tester,
        Column(
          children: [
            Expanded(child: PhotoView(image: provider, controller: controller)),
            ValueListenableBuilder(
              valueListenable: controller,
              builder: (context, metrics, child) {
                return Text('Scale: ${metrics?.scale ?? 'still loading'}');
              },
            ),
          ],
        ),
      );
      expect(find.text('Scale: still loading'), findsOneWidget);
      provider.completer.emitFrame(image);
      await tester.pumpAndSettle();
      expect(find.text('Scale: 2.0'), findsOneWidget);
      controller.jumpTo(scale: 3);
      await tester.pump();
      expect(find.text('Scale: 3.0'), findsOneWidget);
    });

    testWidgets('the value is null until the photo is shown', (tester) async {
      final image = await createImage(tester, width: 200);
      final provider = TestImageProvider();
      final controller = newController();
      expect(controller.value, isNull);
      await pumpOnScreen(
        tester,
        PhotoView(image: provider, controller: controller),
      );
      provider.completer.emitChunk(1, 2);
      await tester.pump();
      expect(controller.value, isNull);
      provider.completer.emitFrame(image);
      await tester.pump();
      expect(find.byType(RawImage), findsOneWidget);
      expect(controller.value, isNotNull);
    });

    testWidgets('a listener hears about a value before the call returns',
        (tester) async {
      final controller = newController();
      await pumpOnScreen(tester, view(controller));
      final heard = <double>[];
      controller
        ..addListener(() => heard.add(controller.value!.scale))
        ..jumpTo(scale: 3);
      expect(heard, [3]);
      controller.jumpTo(scale: 4);
      expect(heard, [3, 4]);
    });
  });

  group('a PhotoViewController before the photo is shown', () {
    testWidgets('calls made while the image loads decide how it starts',
        (tester) async {
      final image = await createImage(tester, width: 200);
      Future<PhotoViewMetrics> startAfter(
        void Function(PhotoViewController controller) call,
      ) async {
        final provider = TestImageProvider();
        final controller = newController();
        await pumpOnScreen(
          tester,
          PhotoView(
            key: UniqueKey(),
            image: provider,
            controller: controller,
          ),
        );
        call(controller);
        await tester.pump();
        expect(controller.value, isNull, reason: 'it is still loading');
        provider.completer.emitFrame(image);
        await tester.pump();
        final metrics = controller.value!;
        expect(
          tester.getRect(find.byType(RawImage)),
          Rect.fromCenter(
            center: center + metrics.position,
            width: 200 * metrics.scale,
            height: 100 * metrics.scale,
          ),
          reason: 'it is also painted there',
        );
        expect(tester.hasRunningAnimations, isFalse);
        return metrics;
      }

      final jumped = await startAfter(
        (controller) => controller
          ..jumpTo(scale: 3)
          ..jumpTo(position: const Offset(50, 0)),
      );
      expect(jumped.scale, 3);
      expect(jumped.position, const Offset(50, 0));

      final animated = await startAfter(
        (controller) => controller.animateTo(scale: 3),
      );
      expect(animated.scale, 3);

      final covering = await startAfter(
        (controller) =>
            controller.animateToScaleState(PhotoViewScaleState.covering),
      );
      expect(covering.scale, 4);
      expect(covering.scaleState, PhotoViewScaleState.covering);
    });

    testWidgets('jumpTo decides the scale that it starts with', (tester) async {
      final image = await createImage(tester, width: 200);
      final controller = PhotoViewController()..jumpTo(scale: 3);
      addTearDown(controller.dispose);
      await pumpOnScreen(
        tester,
        PhotoView(
          image: TestImageProvider.loaded(image),
          controller: controller,
        ),
      );
      expect(tester.getSize(find.byType(RawImage)), const Size(200, 100));
      expect(
        tester.getRect(find.byType(RawImage)),
        const Rect.fromLTWH(-100, 50, 600, 300),
      );
    });

    testWidgets('a double tap goes back to the scale of the PhotoView',
        (tester) async {
      final jumped = newController()..jumpTo(scale: 3);
      await pumpOnScreen(tester, view(jumped));
      await doubleTapAt(tester, center);
      expect(childRect(tester).width, 400, reason: 'not to where it started');

      final initial = newController();
      await pumpOnScreen(
        tester,
        view(initial, initialScale: const PhotoViewScale.absolute(3)),
      );
      expect(childRect(tester).width, 600);
      await lift(tester, await pinch(tester, center));
      expect(childRect(tester).width, greaterThan(800));
      await doubleTapAt(tester, center);
      expect(childRect(tester).width, 600);
    });
  });

  group('a PhotoViewController and its view', () {
    testWidgets('a page comes back without its image in memory',
        (tester) async {
      final image = await createImage(tester, width: 200);
      final other = await createImage(tester, width: 200);
      addTearDown(() {
        imageCache
          ..clear()
          ..clearLiveImages();
      });
      int handles() => image.debugGetOpenHandleStackTraces()!.length;
      final before = handles();

      final images = [
        _DecodedImage(image),
        _DecodedImage(other),
        _DecodedImage(other),
      ];
      final controllers = [for (final _ in images) newController()];
      final pages = PageController();
      addTearDown(pages.dispose);
      await pumpOnScreen(
        tester,
        PhotoViewGallery.builder(
          controller: pages,
          itemCount: images.length,
          itemBuilder: (context, index) => PhotoView(
            image: images[index],
            controller: controllers[index],
          ),
        ),
      );
      controllers.first.jumpTo(scale: 5, position: const Offset(100, 50));
      await tester.pump();
      final rect = tester.getRect(find.byType(RawImage));
      expect(handles(), greaterThan(before));

      pages.jumpToPage(2);
      await tester.pumpAndSettle();
      // The cache of Flutter is the only one that may still have it. It lets
      // go of it after a frame.
      imageCache.clear();
      tester.binding.scheduleFrame();
      await tester.pump();
      expect(handles(), before);

      pages.jumpToPage(0);
      await tester.pumpAndSettle();
      expect(tester.getRect(find.byType(RawImage)), rect);
    });

    testWidgets('another controller shows its own photo or starts again',
        (tester) async {
      final first = newController();
      final fresh = newController();
      final zoomed = newController();
      await pumpOnScreen(tester, view(zoomed));
      zoomed.jumpTo(scale: 5, position: const Offset(100, 50));
      await pumpOnScreen(tester, view(first));
      first.jumpTo(scale: 8, position: const Offset(30, 20), rotation: 1);

      await pumpOnScreen(tester, view(fresh));
      expect(childRect(tester), const Rect.fromLTWH(0, 100, 400, 200));
      expect(fresh.value?.rotation, 0);

      await pumpOnScreen(tester, view(zoomed));
      expect(
        childRect(tester),
        Rect.fromCenter(
          center: center + const Offset(100, 50),
          width: 1000,
          height: 500,
        ),
      );
    });

    testWidgets('without its controller the photo stays where it was',
        (tester) async {
      final controller = newController();
      await pumpOnScreen(tester, view(controller));
      controller.jumpTo(
        scale: 6,
        position: const Offset(100, 50),
        rotation: 0.5,
      );
      await tester.pump();
      const corners = [Offset.zero, Offset(200, 0), Offset(200, 100)];
      final before = [for (final point in corners) screenAt(tester, point)];
      await pumpOnScreen(tester, view(null));
      for (final (index, point) in corners.indexed) {
        expect(screenAt(tester, point), closeToOffset(before[index]));
      }
    });

    testWidgets('two views with one controller are told what to do',
        (tester) async {
      final controller = newController();
      await pumpOnScreen(
        tester,
        Row(
          children: [
            Expanded(child: view(controller)),
            Expanded(child: view(controller)),
          ],
        ),
      );
      expect(
        tester.takeException(),
        isFlutterError.having(
          (error) => error.toStringDeep().replaceAll(RegExp(r'\s+'), ' '),
          'explanation',
          allOf(
            contains('Create a controller for each PhotoView'),
            contains('To keep two of them in sync, see https://'),
          ),
        ),
      );
    });

    testWidgets('a call in didUpdateWidget waits for the end of the frame',
        (tester) async {
      final calls = <String, void Function(PhotoViewController)>{
        'jumpTo': (controller) => controller.jumpTo(scale: 1),
        'reset': (controller) => controller.reset(),
        'animateTo': (controller) => controller.animateTo(scale: 1),
        'animateToScaleState': (controller) =>
            controller.animateToScaleState(PhotoViewScaleState.covering),
      };
      const ends = {
        'jumpTo': 1,
        'reset': 2,
        'animateTo': 1,
        'animateToScaleState': 4,
      };
      for (final MapEntry(key: name, value: call) in calls.entries) {
        await pumpOnScreen(tester, const SizedBox());
        final controller = newController()..jumpTo(scale: 3);
        PhotoViewMetrics? inFrame;
        Widget build(int count) {
          return _CallOnUpdate(
            count: count,
            onUpdate: () {
              call(controller);
              inFrame = controller.value;
            },
            child: view(controller),
          );
        }

        await pumpOnScreen(tester, build(0));
        final before = controller.value;
        await pumpOnScreen(tester, build(1));
        expect(inFrame, before, reason: '$name waits');
        expect(controller.value, isNot(before), reason: '$name starts then');
        final isAnimated = name.startsWith('animate');
        expect(controller.value?.scale, isAnimated ? 3 : ends[name]);
        await tester.pumpAndSettle();
        expect(controller.value?.scale, ends[name], reason: name);
        expect(tester.takeException(), isNull, reason: name);
      }
    });
  });

  group('a photo on its way to a smaller scale', () {
    final stops =
        <String, Future<void> Function(WidgetTester, PhotoViewController)>{
      'a jump': (tester, controller) async => controller.jumpTo(),
      'a turn': (tester, controller) async {
        controller.animateTo(rotation: 0.3).ignore();
      },
      'a pan': (tester, controller) {
        return tester.dragFrom(const Offset(200, 200), const Offset(-60, 0));
      },
    };

    for (final MapEntry(key: name, value: stop) in stops.entries) {
      testWidgets(
          'a photo that $name stops while it zooms out is still zoomed in',
          (tester) async {
        final controller = PhotoViewController();
        addTearDown(controller.dispose);
        await pumpOnScreen(
          tester,
          PhotoView.customChild(
            controller: controller,
            childSize: const Size(200, 100),
            child: child,
          ),
        );
        controller.jumpTo(scale: 6);
        controller.animateTo(scale: 1).ignore();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 60));
        await stop(tester, controller);
        await tester.pumpAndSettle();

        final metrics = controller.value!;
        expect(metrics.scale, inExclusiveRange(3, 6));
        expect(metrics.initialScale, 2);
        expect(metrics.scaleState, PhotoViewScaleState.zoomedIn);
        expect(metrics.isZoomedIn, isTrue);
      });
    }
  });

  testWidgets('jumpTo and animateTo zoom at the same point with shrinkWrap',
      (tester) async {
    const point = Offset(100, 100);
    final positions = <Offset>[];
    for (final isAnimated in [true, false]) {
      final controller = PhotoViewController();
      addTearDown(controller.dispose);
      await pumpOnScreen(
        tester,
        Align(
          alignment: Alignment.topLeft,
          child: PhotoView.customChild(
            key: ValueKey(isAnimated),
            controller: controller,
            childSize: const Size(200, 100),
            shrinkWrap: true,
            child: child,
          ),
        ),
      );
      expect(controller.value!.localToChild(point), const Offset(50, 50));
      if (isAnimated) {
        controller.animateTo(scale: 6, focalPoint: point).ignore();
      } else {
        controller.jumpTo(scale: 6, focalPoint: point);
      }
      await tester.pumpAndSettle();
      expect(controller.value!.scale, 6);
      positions.add(controller.value!.childToLocal(const Offset(50, 50)));
    }
    expect(positions, [point, point]);
  });

  for (final milliseconds in [300, 15, 0]) {
    testWidgets(
        'animateTo keeps the focalPoint with shrinkWrap in $milliseconds ms',
        (tester) async {
      final controller = PhotoViewController();
      addTearDown(controller.dispose);
      await pumpOnScreen(
        tester,
        Align(
          alignment: Alignment.topLeft,
          child: PhotoView.customChild(
            controller: controller,
            childSize: const Size(200, 200),
            initialScale: const PhotoViewScale.absolute(1),
            shrinkWrap: true,
            child: child,
          ),
        ),
      );
      const point = Offset(120, 80);
      final before = controller.value!.localToChild(point);
      controller
          .animateTo(
            scale: 4,
            focalPoint: point,
            // With "reduce motion", Flutter makes 300 ms take 15 ms.
            duration: Duration(milliseconds: milliseconds),
          )
          .ignore();
      await tester.pumpAndSettle(const Duration(milliseconds: 16));
      expect(controller.value!.scale, 4);
      expect(
        controller.value!.localToChild(point),
        within<Offset>(distance: 1, from: before),
      );
    });
  }

  testWidgets('a jumpTo without values stops an animation', (tester) async {
    await pumpOnScreen(
      tester,
      PhotoView.customChild(controller: controller, child: child),
    );
    controller.animateTo(rotation: 1).ignore();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    final rotation = controller.value!.rotation;
    expect(rotation, inExclusiveRange(0, 1));
    controller.jumpTo();
    await tester.pumpAndSettle();
    expect(controller.value!.rotation, rotation);
  });

  testWidgets(
      'an animateTo that only turns the photo stops a double tap where it is',
      (tester) async {
    await pumpOnScreen(
      tester,
      PhotoView.customChild(
        controller: controller,
        childSize: const Size(200, 100),
        maxScale: const PhotoViewScale.absolute(8),
        unboundedPan: true,
        child: child,
      ),
    );
    controller.jumpTo(scale: 8, position: const Offset(-300, 0));
    controller.animateToScaleState(PhotoViewScaleState.initial).ignore();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    final PhotoViewMetrics(:scale, :position) = controller.value!;
    expect(scale, inExclusiveRange(2, 8));
    controller.animateTo(rotation: 1).ignore();
    await tester.pumpAndSettle();
    expect(controller.value!.scale, scale);
    expect(controller.value!.position, position);
    expect(controller.value!.rotation, 1);
  });

  testWidgets('a photo of scale 0 goes to its minScale if the limits change',
      (tester) async {
    PhotoView view(double maxScale) => PhotoView.customChild(
          controller: controller,
          childSize: const Size(200, 100),
          minScale: const PhotoViewScale.absolute(4),
          maxScale: PhotoViewScale.absolute(maxScale),
          child: child,
        );
    await pumpOnScreen(tester, view(8));
    controller.jumpTo(scale: 0);
    await pumpOnScreen(tester, view(9));
    expect(controller.value!.scale, 4);
    expect(controller.value!.position, Offset.zero);
  });

  testWidgets('an animateTo to where the photo is now stops an animation',
      (tester) async {
    await pumpOnScreen(
      tester,
      PhotoView.customChild(controller: controller, child: child),
    );
    controller.animateTo(rotation: 1).ignore();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    final rotation = controller.value!.rotation;
    expect(rotation, inExclusiveRange(0, 1));
    controller.animateTo(rotation: rotation).ignore();
    await tester.pumpAndSettle();
    expect(controller.value!.rotation, rotation);
  });
}

class _Owner extends StatefulWidget {
  const _Owner();

  @override
  State<_Owner> createState() => _OwnerState();
}

class _OwnerState extends State<_Owner> {
  final _controller = PhotoViewController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => view(_controller);
}

class _ZoomOnSelect extends StatefulWidget {
  const _ZoomOnSelect({required this.controller, required this.isSelected});

  final PhotoViewController controller;
  final bool isSelected;

  @override
  State<_ZoomOnSelect> createState() => _ZoomOnSelectState();
}

class _ZoomOnSelectState extends State<_ZoomOnSelect> {
  @override
  void didUpdateWidget(_ZoomOnSelect oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isSelected != oldWidget.isSelected) {
      widget.controller.animateTo(scale: widget.isSelected ? 3 : 1).ignore();
    }
  }

  @override
  Widget build(BuildContext context) {
    return PhotoView.customChild(controller: widget.controller, child: child);
  }
}

/// A photo, and a label with its scale state and its scale.
class _ZoomLabel extends StatefulWidget {
  const _ZoomLabel();

  @override
  State<_ZoomLabel> createState() => _ZoomLabelState();
}

class _ZoomLabelState extends State<_ZoomLabel> {
  final _controller = PhotoViewController();
  String _label = '';

  @override
  void initState() {
    super.initState();
    _controller.addListener(() {
      final metrics = _controller.value!;
      setState(() => _label = '${metrics.scaleState.name} ${metrics.scale}');
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(children: [view(_controller), Text(_label)]);
  }
}

/// Calls [onUpdate] while it is updated with another [count].
class _CallOnUpdate extends StatefulWidget {
  const _CallOnUpdate({
    required this.count,
    required this.onUpdate,
    required this.child,
  });

  final int count;
  final VoidCallback onUpdate;
  final Widget child;

  @override
  State<_CallOnUpdate> createState() => _CallOnUpdateState();
}

class _CallOnUpdateState extends State<_CallOnUpdate> {
  @override
  void didUpdateWidget(_CallOnUpdate oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.count != oldWidget.count) widget.onUpdate();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// An image that has to be decoded again when nobody has it anymore.
class _DecodedImage extends ImageProvider<_DecodedImage> {
  _DecodedImage(this.image);

  final ui.Image image;

  @override
  Future<_DecodedImage> obtainKey(ImageConfiguration configuration) {
    return SynchronousFuture<_DecodedImage>(this);
  }

  @override
  ImageStreamCompleter loadImage(
    _DecodedImage key,
    ImageDecoderCallback decode,
  ) {
    return OneFrameImageStreamCompleter(
      SynchronousFuture(ImageInfo(image: image.clone())),
    );
  }
}

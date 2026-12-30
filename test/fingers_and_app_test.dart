// What happens when the fingers and the app move the same photo at the same
// time.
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

  /// Contained at a scale of 2.
  PhotoView view({
    PhotoViewController? controller,
    double? initialScale,
    bool wantKeepAlive = false,
  }) {
    return PhotoView.customChild(
      childSize: const Size(200, 100),
      controller: controller,
      initialScale: initialScale == null
          ? const PhotoViewScale.contained()
          : PhotoViewScale.absolute(initialScale),
      wantKeepAlive: wantKeepAlive,
      child: child,
    );
  }

  /// Moves [finger] by [offset] in 10 steps, one per frame.
  Future<void> move(
    WidgetTester tester,
    TestGesture finger,
    Offset offset,
  ) async {
    for (var i = 0; i < 10; i++) {
      await finger.moveBy(offset / 10);
      await tester.pump(const Duration(milliseconds: 16));
    }
  }

  group('a callback that moves the photo during a drag', () {
    testWidgets('can keep it on one axis', (tester) async {
      await pumpOnScreen(
        tester,
        PhotoViewCallbacks(
          onTransformChanged: (notification) {
            final position = notification.metrics.position;
            if (position.dy == 0) return;
            notification.controller.jumpTo(position: Offset(position.dx, 0));
          },
          child: view(controller: controller, initialScale: 8),
        ),
      );
      final finger = await tester.startGesture(center);
      await finger.moveBy(const Offset(30, 0));
      final start = controller.value!.position.dx;
      await move(tester, finger, const Offset(150, 50));
      expect(controller.value!.position, Offset(start + 150, 0));
      await lift(tester, [finger]);
    });

    testWidgets('can stop it at a scale', (tester) async {
      await pumpOnScreen(
        tester,
        PhotoViewCallbacks(
          onScaleUpdate: (notification) {
            if (notification.metrics.scale <= 3) return;
            notification.controller.jumpTo(scale: 3);
          },
          child: view(controller: controller),
        ),
      );
      final fingers = await pinch(tester, center, to: 400);
      expect(controller.value!.scale, 3);
      // Closer again, to three quarters of the distance.
      for (var i = 0; i < 10; i++) {
        await fingers.first.moveBy(const Offset(5, 0));
        await fingers.last.moveBy(const Offset(-5, 0));
      }
      expect(controller.value!.scale, moreOrLessEquals(3 * 0.75));
      await lift(tester, fingers);
    });

    testWidgets('leaves it to the fingers from there on', (tester) async {
      await pumpOnScreen(
        tester,
        PhotoViewCallbacks(
          onScaleStateChanged: (notification) {
            if (!notification.isZoomedIn) return;
            notification.controller.jumpTo(scale: 5);
          },
          child: view(controller: controller),
        ),
      );
      final fingers = await pinch(tester, center, to: 110);
      final scale = controller.value!.scale;
      expect(scale, greaterThanOrEqualTo(5));
      // Twice as far from each other.
      await fingers.first.moveBy(const Offset(-55, 0));
      await fingers.last.moveBy(const Offset(55, 0));
      expect(controller.value!.scale, moreOrLessEquals(2 * scale));
      await lift(tester, fingers);
    });

    testWidgets('takes it from the fingers with an animation', (tester) async {
      await pumpOnScreen(
        tester,
        PhotoViewCallbacks(
          onScaleUpdate: (notification) {
            if (notification.metrics.scale > 3) {
              controller.animateTo(scale: 2).ignore();
            }
          },
          child: view(controller: controller),
        ),
      );
      final fingers = await pinch(tester, center, to: 400);
      await tester.pumpAndSettle();
      expect(controller.value!.scale, 2);
      await lift(tester, fingers);
    });
  });

  testWidgets('a jump that changes nothing leaves the photo to the fingers',
      (tester) async {
    await pumpOnScreen(tester, view(controller: controller, initialScale: 8));
    final finger = await tester.startGesture(center);
    await finger.moveBy(const Offset(30, 0));
    final start = controller.value!.position.dx;
    controller.jumpTo(rotation: 0);
    await finger.moveBy(const Offset(30, 0));
    expect(controller.value!.position.dx, start + 30);
    await lift(tester, [finger]);
  });

  group('an animateTo during a pinch', () {
    testWidgets('gets there if the fingers leave one after the other',
        (tester) async {
      await pumpOnScreen(tester, view(controller: controller));
      final [first, last] = await pinch(tester, center);
      controller.animateTo(scale: 8).ignore();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      await first.up();
      await last.moveBy(const Offset(3, 0));
      await tester.pump(const Duration(milliseconds: 16));
      await last.up();
      await tester.pumpAndSettle();
      expect(controller.value!.scale, 8);
    });

    testWidgets('stops if another finger touches the photo', (tester) async {
      await pumpOnScreen(tester, view(controller: controller));
      final [first, last] = await pinch(tester, center);
      controller.animateTo(scale: 8).ignore();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      await first.up();
      final another = await tester.startGesture(
        center - const Offset(100, 0),
        pointer: 13,
      );
      await another.moveBy(const Offset(-10, 0));
      await tester.pumpAndSettle();
      expect(controller.value!.scale, lessThan(8));
      final before = controller.value!.scale;
      await another.moveBy(const Offset(-50, 0));
      expect(controller.value!.scale, greaterThan(before));
      await lift(tester, [last, another]);
    });

    testWidgets('that starts when the first finger leaves gets there',
        (tester) async {
      await pumpOnScreen(
        tester,
        PhotoViewCallbacks(
          onScaleEnd: (notification) => notification.controller
              .animateToScaleState(PhotoViewScaleState.initial)
              .ignore(),
          child: view(controller: controller),
        ),
      );
      final [first, last] = await pinch(tester, center);
      await first.up();
      await tester.pump(const Duration(milliseconds: 16));
      await last.moveBy(const Offset(3, 0));
      await tester.pumpAndSettle();
      expect(controller.value!.scale, 2);
      await lift(tester, [last]);
    });
  });

  testWidgets('a double tap that a callback stops does not count as zoomed',
      (tester) async {
    await pumpOnScreen(
      tester,
      PhotoViewCallbacks(
        onScaleStateChanged: (notification) => notification.controller.jumpTo(),
        child: view(controller: controller),
      ),
    );
    await doubleTapAt(tester, center);
    expect(controller.value!.scale, 2);
    expect(controller.value!.isZoomedIn, isFalse);
  });

  testWidgets('a drag goes on after a moment without space', (tester) async {
    Widget screen(double height) => Align(
          alignment: Alignment.topCenter,
          child: SizedBox(
            height: height,
            child: view(controller: controller, initialScale: 8),
          ),
        );
    await pumpOnScreen(tester, screen(400));
    final finger = await tester.startGesture(center);
    await finger.moveBy(const Offset(30, 0));
    final start = controller.value!.position.dx;
    await pumpOnScreen(tester, screen(0));
    await finger.moveBy(const Offset(10, 0));
    await pumpOnScreen(tester, screen(400));
    await finger.moveBy(const Offset(10, 0));
    expect(controller.value!.position.dx, start + 20);
    await lift(tester, [finger]);
  });

  testWidgets(
      'a page with wantKeepAlive keeps its position if the app changes the '
      'page during a drag', (tester) async {
    final pages = PageController();
    addTearDown(pages.dispose);
    await pumpOnScreen(
      tester,
      PhotoViewGallery(
        controller: pages,
        children: [
          view(controller: controller, initialScale: 8, wantKeepAlive: true),
          view(),
          view(),
        ],
      ),
    );
    final finger = await tester.startGesture(center);
    await finger.moveBy(const Offset(30, 0));
    await finger.moveBy(const Offset(10, 0));
    final before = controller.value!.position;
    pages.jumpToPage(2);
    await tester.pump();
    await finger.moveBy(const Offset(1, 0));
    expect(controller.value!.position, before);
    await lift(tester, [finger]);
    expect(controller.value!.position, before);
  });

  group('a gesture that a rebuild ends', () {
    for (final (name, next) in [
      ('another controller', () => view(controller: PhotoViewController())),
      (
        'no gestures',
        () => const PhotoView.customChild(
              childSize: Size(200, 100),
              panEnabled: false,
              scaleEnabled: false,
              child: child,
            ),
      ),
    ]) {
      testWidgets('calls onScaleEnd, with $name', (tester) async {
        final log = <String>[];
        Widget screen(PhotoView view) => PhotoViewCallbacks(
              onScaleStart: (_) => log.add('start'),
              onScaleEnd: (_) => log.add('end'),
              child: view,
            );
        await pumpOnScreen(tester, screen(view(controller: controller)));
        final finger = await tester.startGesture(center);
        await finger.moveBy(const Offset(30, 0));
        await finger.moveBy(const Offset(30, 0));
        expect(log, ['start']);
        await pumpOnScreen(tester, screen(next()));
        expect(log, ['start', 'end']);
        await finger.moveBy(const Offset(30, 0));
        await lift(tester, [finger]);
        expect(log, ['start', 'end']);
      });
    }
  });

  testWidgets(
      'two fingers that stop a double tap halfway leave the photo zoomed in',
      (tester) async {
    final controller = PhotoViewController();
    addTearDown(controller.dispose);
    final states = <PhotoViewScaleState>[];
    await pumpOnScreen(
      tester,
      PhotoViewCallbacks(
        onScaleStateChanged: (notification) {
          states.add(notification.scaleState);
        },
        child: PhotoView.customChild(
          controller: controller,
          childSize: const Size(200, 100),
          child: child,
        ),
      ),
    );
    const center = Offset(200, 200);
    await tester.tapAt(center);
    await tester.pump(const Duration(milliseconds: 60));
    await tester.tapAt(center);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));

    final first = await tester.startGesture(center - const Offset(50, 0));
    final second = await tester.startGesture(center + const Offset(50, 0));
    await tester.pump(const Duration(milliseconds: 16));
    await first.up();
    await second.up();
    await tester.pump(kDoubleTapTimeout);
    await tester.pumpAndSettle();

    // It stopped between the initial scale, 2, and the covering one, 4.
    final scale = controller.value!.scale;
    expect(scale, inExclusiveRange(2.1, 3.9));
    // It is not at the scale of any state.
    expect(controller.value!.scaleState, PhotoViewScaleState.zoomedIn);
    expect(states.last, PhotoViewScaleState.zoomedIn);
    // So a new size of the view does not zoom it.
    setScreenSize(tester, const Size(400, 420));
    await tester.pumpAndSettle();
    expect(controller.value!.scale, scale);
  });

  testWidgets('a jumpTo takes the photo from the finger, even without space',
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
    await tester.pump();
    final finger = await tester.startGesture(const Offset(200, 200));
    for (var i = 0; i < 6; i++) {
      await finger.moveBy(const Offset(10, 0));
      await tester.pump(const Duration(milliseconds: 16));
    }

    // For example, a panel closes and opens again.
    setScreenSize(tester, const Size(400, 0));
    await tester.pump();
    controller.jumpTo(position: const Offset(-200, 0));
    setScreenSize(tester, const Size(400, 400));
    await tester.pump();
    expect(controller.value!.position, const Offset(-200, 0));

    // The finger lost the photo until it touches it again.
    for (var i = 0; i < 3; i++) {
      await finger.moveBy(const Offset(10, 0));
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(controller.value!.position, const Offset(-200, 0));
    await lift(tester, [finger]);
  });

  testWidgets(
      'onScaleEnd is called if the fingers leave when there is no space',
      (tester) async {
    final log = <String>[];
    await pumpOnScreen(
      tester,
      PhotoViewCallbacks(
        onScaleStart: (_) => log.add('start'),
        onScaleEnd: (_) => log.add('end'),
        child: const PhotoView.customChild(
          childSize: Size(200, 100),
          child: child,
        ),
      ),
    );
    final fingers = await pinch(tester, const Offset(200, 200));
    expect(log, ['start']);
    setScreenSize(tester, const Size(400, 0));
    await tester.pump();
    for (final finger in fingers) {
      await finger.up();
    }
    setScreenSize(tester, const Size(400, 400));
    await tester.pumpAndSettle();
    expect(log.where((event) => event == 'end'), isNotEmpty);
  });

  testWidgets(
      'an animateTo right after a finger left a pinch gets there, although '
      'the other finger is still on the photo', (tester) async {
    final controller = PhotoViewController();
    await pumpOnScreen(
      tester,
      PhotoViewCallbacks(
        // The same as calling it at once, but one microtask later. For example,
        // an app that awaits something first.
        onScaleEnd: (_) async {
          await null;
          await controller.animateToScaleState(PhotoViewScaleState.initial);
        },
        child: PhotoView.customChild(
          childSize: const Size(200, 100),
          controller: controller,
          child: child,
        ),
      ),
    );
    final [first, last] = await pinch(tester, const Offset(200, 200));
    expect(controller.value!.scale, 4);
    await first.up();
    await tester.pump(const Duration(milliseconds: 16));
    // The other finger has not touched the photo again. It only moves a bit
    // before it leaves.
    await last.moveBy(const Offset(3, 0));
    await tester.pumpAndSettle();
    expect(controller.value!.scale, 2);
    await lift(tester, [last]);
  });

  testWidgets(
      'a photo past maxScale comes back when a rebuild turns the gestures off',
      (tester) async {
    final controller = PhotoViewController();
    Widget view({required bool isLocked}) => PhotoView.customChild(
          childSize: const Size(200, 100),
          controller: controller,
          maxScale: const PhotoViewScale.absolute(3),
          panEnabled: !isLocked,
          scaleEnabled: !isLocked,
          child: child,
        );
    await pumpOnScreen(tester, view(isLocked: false));
    final fingers = await pinch(tester, const Offset(200, 200), to: 400);
    expect(controller.value!.scale, 8);
    await pumpOnScreen(tester, view(isLocked: true));
    await lift(tester, fingers);
    await tester.pumpAndSettle();
    expect(controller.value!.scale, 3);
  });

  testWidgets(
      'a photo past maxScale comes back when the fingers leave, although it is '
      'being turned by an animateTo', (tester) async {
    final controller = PhotoViewController();
    await pumpOnScreen(
      tester,
      PhotoView.customChild(
        childSize: const Size(200, 100),
        controller: controller,
        maxScale: const PhotoViewScale.absolute(3),
        child: child,
      ),
    );
    final fingers = await pinch(tester, const Offset(200, 200), to: 300);
    expect(controller.value!.scale, 6);
    controller.animateTo(rotation: math.pi / 2).ignore();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    await lift(tester, fingers);
    await tester.pumpAndSettle();
    expect(controller.value!.scale, 3);
    expect(controller.value!.rotation, math.pi / 2);
  });

  testWidgets(
      'a page with wantKeepAlive does not jump if a finger leaves while the '
      'app shows another page', (tester) async {
    final controller = PhotoViewController();
    final pages = PageController();
    addTearDown(pages.dispose);
    await pumpOnScreen(
      tester,
      PhotoViewGallery(
        controller: pages,
        children: [
          PhotoView.customChild(
            childSize: const Size(200, 100),
            controller: controller,
            initialScale: const PhotoViewScale.absolute(8),
            wantKeepAlive: true,
            child: child,
          ),
          const SizedBox(),
          const SizedBox(),
        ],
      ),
    );
    final [first, last] = await pinch(
      tester,
      const Offset(200, 200),
      to: 110,
    );
    final before = controller.value!.position;
    pages.jumpToPage(2);
    await tester.pump();
    await first.up();
    await last.moveBy(const Offset(1, 0));
    await tester.pump(const Duration(milliseconds: 16));
    pages.jumpToPage(0);
    await tester.pump();
    expect(controller.value!.position, before);
    // The finger only moves by 1 px, so the photo must not jump.
    await last.moveBy(const Offset(1, 0));
    expect(
      controller.value!.position,
      within<Offset>(distance: 3, from: before),
    );
    await lift(tester, [last]);
  });

  group('a photo that the fingers left past maxScale', () {
    Widget view(
      PhotoViewController controller, {
      bool isLocked = false,
    }) {
      return PhotoView.customChild(
        childSize: const Size(200, 100),
        controller: controller,
        maxScale: const PhotoViewScale.absolute(3),
        panEnabled: !isLocked,
        scaleEnabled: !isLocked,
        child: child,
      );
    }

    testWidgets('stays there if onScaleEnd says so, also after a rebuild',
        (tester) async {
      Widget screen({required bool isLocked}) => PhotoViewCallbacks(
            onScaleEnd: (n) => n.controller.jumpTo(scale: 5),
            child: view(controller, isLocked: isLocked),
          );
      await pumpOnScreen(tester, screen(isLocked: false));
      final fingers = await pinch(tester, center, to: 400);
      await pumpOnScreen(tester, screen(isLocked: true));
      await lift(tester, fingers);
      expect(controller.value!.scale, 5);
    });

    /// Pinches it to a scale of 6, and leaves while it is being turned.
    Future<void> leaveWhileTurning(WidgetTester tester) async {
      final fingers = await pinch(tester, center, to: 300);
      controller.animateTo(rotation: 1).ignore();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      for (final finger in fingers) {
        await finger.up();
      }
      expect(controller.value!.scale, 6);
    }

    testWidgets('goes where a callback wants at the end of a turn',
        (tester) async {
      await pumpOnScreen(
        tester,
        PhotoViewCallbacks(
          onTransformChanged: (n) {
            if (n.metrics.rotation == 1 && n.metrics.scale == 6) {
              n.controller.jumpTo(scale: 5);
            }
          },
          child: view(controller),
        ),
      );
      await leaveWhileTurning(tester);
      await tester.pumpAndSettle();
      expect(controller.value!.scale, 5);
    });

    testWidgets('stays where a later call puts it', (tester) async {
      await pumpOnScreen(tester, view(controller));
      await leaveWhileTurning(tester);
      controller.jumpTo(scale: 5);
      controller.animateTo(rotation: 0).ignore();
      await tester.pumpAndSettle();
      expect(controller.value!.scale, 5);
      expect(controller.value!.rotation, 0);
    });

    testWidgets('goes to another scale past it if onScaleEnd says so',
        (tester) async {
      await pumpOnScreen(
        tester,
        PhotoViewCallbacks(
          onScaleEnd: (n) => n.controller.animateTo(scale: 5),
          child: view(controller),
        ),
      );
      await lift(tester, await pinch(tester, center, to: 400));
      expect(controller.value!.scale, 5);
    });

    testWidgets('goes on to the scale that the app chose during the pinch',
        (tester) async {
      await pumpOnScreen(tester, view(controller));
      final fingers = await pinch(tester, center, to: 400);
      controller.animateTo(scale: 5).ignore();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      await lift(tester, fingers);
      expect(controller.value!.scale, 5);
    });

    testWidgets('comes back in time if a callback keeps it straight',
        (tester) async {
      await pumpOnScreen(
        tester,
        PhotoViewCallbacks(
          onTransformChanged: (n) => n.controller.animateTo(rotation: 0),
          child: view(controller),
        ),
      );
      for (final finger in await pinch(tester, center, to: 300)) {
        await finger.up();
      }
      for (var i = 0; i < 25; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(controller.value!.scale, 3);
    });

    testWidgets('stops turning if a later call wants it as it is',
        (tester) async {
      await pumpOnScreen(
        tester,
        PhotoViewCallbacks(
          onScaleEnd: (n) => n.controller.animateTo(rotation: 1),
          child: view(controller),
        ),
      );
      for (final finger in await pinch(tester, center, to: 300)) {
        await finger.up();
      }
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      final rotation = controller.value!.rotation;
      expect(rotation, inExclusiveRange(0, 1));
      controller.animateTo(rotation: rotation).ignore();
      await tester.pumpAndSettle();
      expect(controller.value!.rotation, rotation);
      expect(controller.value!.scale, 3);
    });

    testWidgets('stops moving if a later call says nothing about its position',
        (tester) async {
      await pumpOnScreen(
        tester,
        PhotoViewCallbacks(
          onScaleEnd: (n) {
            n.controller.animateTo(position: const Offset(100, 0));
          },
          child: view(controller),
        ),
      );
      for (final finger in await pinch(tester, center, to: 300)) {
        await finger.up();
      }
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(controller.value!.position.dx, inExclusiveRange(0, 50));
      controller.animateTo(rotation: 0).ignore();
      await tester.pumpAndSettle();
      expect(controller.value!.position.dx, inExclusiveRange(0, 50));
      expect(controller.value!.scale, 3);
    });

    testWidgets('comes back around the last pinch', (tester) async {
      await pumpOnScreen(tester, view(controller));
      for (final finger
          in await pinch(tester, const Offset(150, 200), to: 300)) {
        await finger.up();
      }
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(controller.value!.scale, inExclusiveRange(3, 6));

      const point = Offset(250, 200);
      final fingers = await pinch(tester, point);
      // It waits until the fingers leave, also if the app turns the photo.
      controller.animateTo(rotation: 0.01).ignore();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(controller.value!.scale, greaterThan(6));
      final pinched = controller.value!.localToChild(point);
      await lift(tester, fingers);
      expect(controller.value!.scale, 3);
      expect(
        controller.value!.childToLocal(pinched),
        within<Offset>(distance: 1, from: point),
      );
    });
  });

  group('a photo that is thrown', () {
    for (final (name, call) in <(String, void Function(PhotoViewController))>[
      ('a jumpTo', (controller) => controller.jumpTo(rotation: 0)),
      ('a jumpTo without values', (controller) => controller.jumpTo()),
    ]) {
      testWidgets('stays if there is $name in onScaleEnd', (tester) async {
        controller.jumpTo(scale: 8);
        late Offset position;
        await pumpOnScreen(
          tester,
          PhotoViewCallbacks(
            onScaleEnd: (n) {
              position = n.metrics.position;
              call(n.controller);
            },
            child: view(controller: controller),
          ),
        );
        await tester.flingFrom(center, const Offset(60, 0), 2000);
        await tester.pumpAndSettle();
        expect(controller.value!.position, position);
      });
    }
  });

  testWidgets('an animateTo that changes nothing leaves the photo to a finger',
      (tester) async {
    controller.jumpTo(scale: 8);
    await pumpOnScreen(tester, view(controller: controller));
    final finger = await tester.startGesture(center);
    await finger.moveBy(const Offset(30, 0));
    await finger.moveBy(const Offset(30, 0));
    final start = controller.value!.position.dx;
    controller.animateTo(rotation: 0).ignore();
    await finger.moveBy(const Offset(30, 0));
    expect(controller.value!.position.dx, start + 30);
    await lift(tester, [finger]);
  });

  group('after the gestures were turned off and on again,', () {
    Widget view({required bool isLocked}) {
      return PhotoView.customChild(
        childSize: const Size(200, 100),
        controller: controller,
        panEnabled: !isLocked,
        scaleEnabled: !isLocked,
        child: child,
      );
    }

    testWidgets('the first pinch zooms', (tester) async {
      await pumpOnScreen(tester, view(isLocked: false));
      await lift(tester, await pinch(tester, center));
      expect(controller.value!.scale, 4);

      // The app locks the photo and shows it as it was at the start.
      await pumpOnScreen(tester, view(isLocked: true));
      controller.reset();
      await tester.pumpAndSettle();
      await pumpOnScreen(tester, view(isLocked: false));
      expect(controller.value!.scale, 2);

      final fingers = await pinch(tester, center);
      expect(controller.value!.scale, 4);
      await lift(tester, fingers);
    });

    testWidgets('the first drag moves the photo', (tester) async {
      controller.jumpTo(scale: 8);
      await pumpOnScreen(tester, view(isLocked: false));
      await tester.timedDragFrom(
        center,
        const Offset(60, 0),
        const Duration(milliseconds: 600),
      );
      await tester.pumpAndSettle();

      await pumpOnScreen(tester, view(isLocked: true));
      controller.jumpTo(position: Offset.zero);
      await tester.pumpAndSettle();
      await pumpOnScreen(tester, view(isLocked: false));

      await tester.timedDragFrom(
        center,
        const Offset(60, 0),
        const Duration(milliseconds: 600),
      );
      await tester.pumpAndSettle();
      expect(controller.value!.position.dx, greaterThan(20));
    });
  });

  group('a photo past maxScale comes back around the fingers', () {
    const point = Offset(320, 200);

    Widget view({bool isLocked = false}) => PhotoView.customChild(
          childSize: const Size(400, 400),
          controller: controller,
          maxScale: const PhotoViewScale.absolute(6),
          panEnabled: !isLocked,
          scaleEnabled: !isLocked,
          rotateEnabled: !isLocked,
          child: child,
        );

    /// Zooms to a scale of 12 around [point], and turns the photo by [angle].
    Future<List<TestGesture>> pinchAndTwist(
      WidgetTester tester, {
      required double angle,
    }) async {
      Offset arm(double t) =>
          Offset.fromDirection(angle * t, (30 + 330 * t) / 2);
      final first = await tester.startGesture(point - arm(0), pointer: 1);
      final second = await tester.startGesture(point + arm(0), pointer: 2);
      for (var i = 1; i <= 20; i++) {
        await first.moveTo(point - arm(i / 20));
        await second.moveTo(point + arm(i / 20));
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(controller.value!.scale, moreOrLessEquals(12));
      return [first, second];
    }

    testWidgets('after onScaleEnd straightens it', (tester) async {
      await pumpOnScreen(
        tester,
        PhotoViewCallbacks(
          // Turns the photo to the closest quarter of a turn.
          onScaleEnd: (notification) {
            const quarter = math.pi / 2;
            final quarters = notification.metrics.rotation / quarter;
            notification.controller
                .animateTo(rotation: quarters.roundToDouble() * quarter)
                .ignore();
          },
          child: view(),
        ),
      );
      final fingers = await pinchAndTwist(tester, angle: 0.02);
      final pixel = controller.value!.localToChild(point);
      await lift(tester, fingers);
      expect(controller.value!.scale, 6);
      expect(controller.value!.rotation, 0);
      expect(
        controller.value!.childToLocal(pixel),
        within<Offset>(distance: 1, from: point),
      );
    });

    testWidgets('when a rebuild turns the gestures off', (tester) async {
      await pumpOnScreen(tester, view());
      final fingers = await pinchAndTwist(tester, angle: 0);
      final pixel = controller.value!.localToChild(point);
      await pumpOnScreen(tester, view(isLocked: true));
      await lift(tester, fingers);
      expect(controller.value!.scale, 6);
      expect(
        controller.value!.childToLocal(pixel),
        within<Offset>(distance: 1, from: point),
      );
    });
  });

  testWidgets(
      'a second finger that touches the photo can pinch, although onScaleEnd '
      'sends the photo back', (tester) async {
    await pumpOnScreen(
      tester,
      PhotoViewCallbacks(
        // The photo goes back when the fingers leave (#486). This app awaits
        // something first, so the photo starts to go back after onScaleEnd.
        onScaleEnd: (_) async {
          await null;
          await controller.animateToScaleState(PhotoViewScaleState.initial);
        },
        child: PhotoView.customChild(
          childSize: const Size(200, 100),
          controller: controller,
          initialScale: const PhotoViewScale.absolute(4),
          child: child,
        ),
      ),
    );
    // One finger pans.
    final first = await tester.startGesture(const Offset(150, 200), pointer: 1);
    for (var i = 0; i < 6; i++) {
      await first.moveBy(const Offset(-10, 0));
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(controller.value!.position.dx, lessThan(0));

    // Another one comes, and goes twice as far from the first one.
    final second =
        await tester.startGesture(const Offset(190, 200), pointer: 2);
    await tester.pump(const Duration(milliseconds: 16));
    for (var i = 0; i < 10; i++) {
      await second.moveBy(const Offset(10, 0));
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(controller.value!.scale, moreOrLessEquals(8));
    await lift(tester, [first, second]);
  });

  group('between two gestures,', () {
    Widget view() => PhotoView.customChild(
          childSize: const Size(200, 100),
          controller: controller,
          initialScale: const PhotoViewScale.absolute(4),
          child: child,
        );

    /// Moves [finger] by 50 px to the right.
    Future<void> drag(WidgetTester tester, TestGesture finger) async {
      for (var i = 0; i < 5; i++) {
        await finger.moveBy(const Offset(10, 0));
        await tester.pump(const Duration(milliseconds: 16));
      }
    }

    /// For example, a panel takes all the space and gives it back.
    Future<void> hideAndShow(WidgetTester tester) async {
      setScreenSize(tester, const Size(400, 0));
      await tester.pump();
      setScreenSize(tester, const Size(400, 400));
      await tester.pump();
    }

    testWidgets(
        'the last finger of a pinch keeps the photo, also after a moment '
        'without space', (tester) async {
      await pumpOnScreen(tester, view());
      final [first, last] = await pinch(tester, center);
      await first.up();
      await hideAndShow(tester);
      final start = controller.value!.position.dx;
      await drag(tester, last);
      expect(controller.value!.position.dx, greaterThan(start + 30));
      await lift(tester, [last]);
    });

    testWidgets('a second finger can pinch after a moment without space',
        (tester) async {
      await pumpOnScreen(tester, view());
      final first =
          await tester.startGesture(const Offset(150, 200), pointer: 1);
      await first.moveBy(const Offset(-40, 0));
      await tester.pump(const Duration(milliseconds: 16));
      final second =
          await tester.startGesture(const Offset(210, 200), pointer: 2);
      await hideAndShow(tester);
      await drag(tester, second);
      await drag(tester, second);
      expect(controller.value!.scale, moreOrLessEquals(8));
      await lift(tester, [first, second]);
    });

    testWidgets(
        'a jumpTo that changes nothing leaves the photo to the last finger '
        'of a pinch', (tester) async {
      await pumpOnScreen(tester, view());
      final [first, last] = await pinch(tester, center);
      await first.up();
      controller.jumpTo(rotation: 0);
      final start = controller.value!.position.dx;
      await drag(tester, last);
      expect(controller.value!.position.dx, greaterThan(start + 30));
      await lift(tester, [last]);
    });
  });

  group('a photo past maxScale comes back, although onScaleEnd straightens it,',
      () {
    Widget screen({bool isLocked = false}) => PhotoViewCallbacks(
          // Turns the photo to the closest quarter of a turn.
          onScaleEnd: (notification) {
            const quarter = math.pi / 2;
            final quarters = notification.metrics.rotation / quarter;
            notification.controller
                .animateTo(rotation: quarters.roundToDouble() * quarter)
                .ignore();
          },
          child: PhotoView.customChild(
            childSize: const Size(200, 100),
            controller: controller,
            maxScale: const PhotoViewScale.absolute(3),
            panEnabled: !isLocked,
            scaleEnabled: !isLocked,
            rotateEnabled: !isLocked,
            child: child,
          ),
        );

    testWidgets('if there is nothing to straighten', (tester) async {
      await pumpOnScreen(tester, screen());
      final hand = await tester.createGesture(kind: PointerDeviceKind.trackpad);
      await hand.panZoomStart(center);
      for (var i = 1; i <= 10; i++) {
        await hand.panZoomUpdate(center, scale: 1 + i / 10);
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(controller.value!.scale, 4);
      await hand.panZoomEnd();
      await tester.pumpAndSettle();
      expect(controller.value!.scale, 3);
    });

    testWidgets('if the last finger leaves half a second after the first one',
        (tester) async {
      await pumpOnScreen(tester, screen());
      final [first, last] = await pinch(tester, center, to: 300);
      // A bit of a twist.
      await last.moveBy(const Offset(0, 10));
      await first.up();
      for (var i = 0; i < 27; i++) {
        await last.moveBy(const Offset(0.5, 0));
        await tester.pump(const Duration(milliseconds: 16));
      }
      await lift(tester, [last]);
      expect(controller.value!.scale, 3);
    });

    testWidgets('when a rebuild turns the gestures off', (tester) async {
      await pumpOnScreen(tester, screen());
      final fingers = await pinch(tester, center, to: 300);
      // A bit of a twist.
      await fingers.last.moveBy(const Offset(0, 10));
      await pumpOnScreen(tester, screen(isLocked: true));
      await lift(tester, fingers);
      expect(controller.value!.rotation, 0);
      expect(controller.value!.scale, 3);
    });

    /// Pinches to about 3 times the size with a small twist.
    Future<(TestGesture, TestGesture)> pinchAndTwist(
      WidgetTester tester,
    ) async {
      final first = await tester.startGesture(center - const Offset(50, 0));
      final last = await tester.startGesture(center + const Offset(50, 0));
      for (var i = 1; i <= 20; i++) {
        final arm = Offset(50 + 5.0 * i, i / 2);
        await first.moveTo(center - arm);
        await last.moveTo(center + arm);
        await tester.pump(const Duration(milliseconds: 16));
      }
      return (first, last);
    }

    for (final (name, turn)
        in <(String, Future<void> Function(PhotoViewController))>[
      ('at once', (controller) => controller.animateTo(rotation: 0)),
      (
        'one microtask later',
        (controller) async {
          await null;
          await controller.animateTo(rotation: 0);
        }
      ),
    ]) {
      testWidgets(
          'if the last finger leaves later and onScaleEnd turns it $name',
          (tester) async {
        await pumpOnScreen(
          tester,
          PhotoViewCallbacks(
            onScaleEnd: (n) => turn(n.controller).ignore(),
            child: PhotoView.customChild(
              controller: controller,
              childSize: const Size(400, 400),
              rotateEnabled: true,
              maxScale: const PhotoViewScale.covered(2),
              child: child,
            ),
          ),
        );
        final (first, last) = await pinchAndTwist(tester);
        await first.up();
        // The photo is upright and back at its maxScale by now.
        for (var i = 0; i < 25; i++) {
          await tester.pump(const Duration(milliseconds: 16));
        }
        // The other finger leaves later, and moves a bit until then.
        await last.moveBy(const Offset(1, 0));
        await tester.pump(const Duration(milliseconds: 16));
        await lift(tester, [last]);
        expect(controller.value!.rotation, 0);
        expect(controller.value!.scale, lessThanOrEqualTo(2));
      });
    }
  });

  group('two callbacks at the end of a pinch leave it within the limits:', () {
    final photo = Builder(
      builder: (context) => PhotoView.customChild(
        controller: controller,
        childSize: const Size(200, 200),
        minScale: const PhotoViewScale.contained(0.8),
        maxScale: const PhotoViewScale.contained(3),
        rotateEnabled: true,
        child: child,
      ),
    );

    /// Two fingers that go from [from] to [to] pixels from the middle, and turn
    /// a bit if [turns].
    Future<void> twoFingers(
      WidgetTester tester, {
      required double from,
      required double to,
      bool turns = false,
    }) async {
      const middle = Offset(200, 200);
      final left = await tester.startGesture(middle - Offset(from, 0));
      final right = await tester.startGesture(middle + Offset(from, 0));
      for (var i = 1; i <= 20; i++) {
        final arm =
            Offset(from + (to - from) * i / 20, turns ? i.toDouble() : 0);
        await left.moveTo(middle - arm);
        await right.moveTo(middle + arm);
        await tester.pump(const Duration(milliseconds: 8));
      }
      await left.up();
      await right.up();
      await tester.pumpAndSettle();
    }

    void expectWithinLimits() {
      final metrics = controller.value!;
      expect(
        metrics.scale,
        inInclusiveRange(metrics.minScale - 1e-9, metrics.maxScale + 1e-9),
      );
    }

    testWidgets('one that zooms to maxScale and one that straightens the photo',
        (tester) async {
      await pumpOnScreen(
        tester,
        PhotoViewCallbacks(
          // The screen, for all of its photos.
          onScaleEnd: (notification) {
            notification.controller.animateTo(rotation: 0);
          },
          child: PhotoViewCallbacks(
            // This photo.
            onScaleEnd: (notification) {
              final metrics = notification.metrics;
              if (metrics.scale > metrics.maxScale) {
                notification.controller.animateTo(scale: metrics.maxScale);
              }
            },
            child: photo,
          ),
        ),
      );
      await twoFingers(tester, from: 20, to: 180, turns: true);
      expect(controller.value!.rotation, 0);
      expectWithinLimits();
    });

    testWidgets('one that shows the whole photo and one that straightens it',
        (tester) async {
      await pumpOnScreen(
        tester,
        PhotoViewCallbacks(
          onScaleEnd: (notification) {
            final metrics = notification.metrics;
            if (metrics.scale < metrics.initialScale) {
              notification.controller.animateTo(scale: metrics.initialScale);
            }
          },
          onScaleStateChanged: (notification) {
            if (!notification.isZoomedIn) {
              notification.controller.animateTo(rotation: 0);
            }
          },
          child: photo,
        ),
      );
      await twoFingers(tester, from: 180, to: 40);
      expectWithinLimits();
    });
  });

  testWidgets(
      'an animateTo to the middle at the end of a pinch ends in the middle, '
      'also if the photo has to grow back to minScale', (tester) async {
    final controller = PhotoViewController();
    addTearDown(controller.dispose);
    await pumpOnScreen(
      tester,
      PhotoViewCallbacks(
        onScaleEnd: (notification) {
          notification.controller.animateTo(position: Offset.zero);
        },
        // The photo always covers the view, as in a screen to crop it.
        child: PhotoView.customChild(
          controller: controller,
          childSize: const Size(200, 100),
          initialScale: const PhotoViewScale.covered(),
          minScale: const PhotoViewScale.covered(),
          child: child,
        ),
      ),
    );
    const middle = Offset(260, 200);
    final left = await tester.startGesture(middle - const Offset(100, 0));
    final right = await tester.startGesture(middle + const Offset(100, 0));
    for (var i = 1; i <= 20; i++) {
      final arm = Offset(100 - 3.5 * i, 0);
      await left.moveTo(middle - arm);
      await right.moveTo(middle + arm);
      await tester.pump(const Duration(milliseconds: 8));
    }
    await left.up();
    await right.up();
    await tester.pumpAndSettle();
    expect(controller.value!.scale, 4);
    expect(controller.value!.position, Offset.zero);
  });

  testWidgets(
      'an animateTo to a position during a pinch ends there, although the '
      'fingers leave on the way', (tester) async {
    final controller = PhotoViewController();
    addTearDown(controller.dispose);
    var hasSprungBack = false;
    await pumpOnScreen(
      tester,
      PhotoViewCallbacks(
        // The photo springs back to the middle when it is dragged too far.
        onScaleUpdate: (notification) {
          if (hasSprungBack) return;
          if (notification.metrics.position.distance < 100) return;
          hasSprungBack = true;
          notification.controller.animateTo(position: Offset.zero).ignore();
        },
        child: PhotoView.customChild(
          controller: controller,
          childSize: const Size(400, 400),
          minScale: const PhotoViewScale.contained(),
          unboundedPan: true,
          child: child,
        ),
      ),
    );
    // Two fingers that come closer to each other while they go down.
    final first = await tester.startGesture(const Offset(100, 200));
    final last = await tester.startGesture(const Offset(300, 200));
    for (var i = 1; i <= 20; i++) {
      await first.moveTo(Offset(100 + i * 4, 200 + i * 10));
      await last.moveTo(Offset(300 - i * 4, 200 + i * 10));
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(hasSprungBack, isTrue);
    // They leave before the photo gets there.
    await first.up();
    await tester.pump(const Duration(milliseconds: 16));
    await last.up();
    await tester.pumpAndSettle();

    expect(controller.value!.scale, 1);
    expect(
      controller.value!.position,
      within<Offset>(distance: 0.01, from: Offset.zero),
    );
  });

  testWidgets('a photo flings although a bar goes away when the drag starts',
      (tester) async {
    final controller = PhotoViewController();
    addTearDown(controller.dispose);
    var isBarVisible = true;
    await pumpOnScreen(
      tester,
      StatefulBuilder(
        builder: (context, setState) => PhotoViewCallbacks(
          onScaleStart: (_) => setState(() => isBarVisible = false),
          child: Column(
            children: [
              if (isBarVisible) const SizedBox(height: 56),
              Expanded(
                child: PhotoView.customChild(
                  controller: controller,
                  childSize: const Size(900, 300),
                  initialScale: const PhotoViewScale.covered(),
                  child: child,
                ),
              ),
            ],
          ),
        ),
      ),
    );
    // A flick to the left at 1250 logical pixels per second.
    final finger = await tester.createGesture();
    await finger.down(const Offset(300, 200));
    for (var i = 1; i <= 8; i++) {
      final time = Duration(milliseconds: 8 * i);
      await finger.moveTo(Offset(300 - i * 10, 200), timeStamp: time);
      await tester.pump(const Duration(milliseconds: 8));
    }
    await finger.up(timeStamp: const Duration(milliseconds: 64));
    final start = controller.value!.position.dx;
    await tester.pumpAndSettle();
    expect(controller.value!.position.dx, lessThan(start - 50));
  });

  testWidgets('a pinch does not jump if a bar goes away when it starts',
      (tester) async {
    var isBarVisible = true;
    await pumpOnScreen(
      tester,
      StatefulBuilder(
        builder: (context, setState) => PhotoViewCallbacks(
          onScaleStart: (_) => setState(() => isBarVisible = false),
          child: Column(
            children: [
              if (isBarVisible) const SizedBox(height: 200),
              Expanded(
                child: PhotoView.customChild(
                  controller: controller,
                  childSize: const Size(900, 300),
                  initialScale: const PhotoViewScale.covered(),
                  child: child,
                ),
              ),
            ],
          ),
        ),
      ),
    );
    final fingers = await pinch(tester, const Offset(200, 300), to: 100);
    // The scale that covers the view without the bar.
    final scale = controller.value!.scale;
    expect(scale, moreOrLessEquals(400 / 300));
    await fingers.last.moveBy(const Offset(-10, 0));
    await tester.pump();
    expect(controller.value!.scale, moreOrLessEquals(scale * 0.9));
    expect(controller.value!.scaleState, PhotoViewScaleState.zoomedOut);
    await lift(tester, fingers);
  });

  testWidgets('a photo flings although a bar goes away right before the finger',
      (tester) async {
    var isBarVisible = true;
    late StateSetter setBar;
    await pumpOnScreen(
      tester,
      StatefulBuilder(
        builder: (context, setState) {
          setBar = setState;
          return Column(
            children: [
              if (isBarVisible) const SizedBox(height: 56),
              Expanded(
                child: PhotoView.customChild(
                  controller: controller,
                  childSize: const Size(900, 300),
                  initialScale: const PhotoViewScale.covered(),
                  child: child,
                ),
              ),
            ],
          );
        },
      ),
      screen: const Size(400, 520),
    );
    final finger = await tester.createGesture();
    await finger.down(const Offset(300, 200));
    for (var i = 1; i <= 8; i++) {
      final time = Duration(milliseconds: 8 * i);
      await finger.moveTo(Offset(300 - i * 10, 200), timeStamp: time);
      await tester.pump(const Duration(milliseconds: 8));
    }
    setBar(() => isBarVisible = false);
    await tester.pump();
    await finger.up(timeStamp: const Duration(milliseconds: 64));
    final start = controller.value!.position.dx;
    await tester.pumpAndSettle();
    expect(controller.value!.position.dx, lessThan(start - 50));
  });

  testWidgets(
      'a pinch goes back the way it came, also if a bar appears at minScale',
      (tester) async {
    controller.jumpTo(scale: 2);
    var isBarVisible = false;
    await pumpOnScreen(
      tester,
      StatefulBuilder(
        builder: (context, setState) => Column(
          children: [
            if (isBarVisible) const SizedBox(height: 100),
            Expanded(
              child: PhotoViewCallbacks(
                onScaleStateChanged: (n) {
                  setState(() => isBarVisible = !n.isZoomedIn);
                },
                child: PhotoView.customChild(
                  controller: controller,
                  childSize: const Size(400, 400),
                  minScale: const PhotoViewScale.contained(),
                  strictScale: true,
                  child: child,
                ),
              ),
            ),
          ],
        ),
      ),
    );
    final fingers = await pinch(tester, center, from: 300);
    Future<void> spread(double distance) async {
      final arm = Offset(distance / 2, 0);
      await fingers.first.moveTo(center - arm);
      await fingers.last.moveTo(center + arm);
      await tester.pump(const Duration(milliseconds: 16));
    }

    await spread(75);
    await spread(74);
    expect(isBarVisible, isTrue);
    expect(controller.value!.scale, 0.75);
    await spread(300);
    // Twice the scale at which it fits, as at the start.
    expect(controller.value!.scale, moreOrLessEquals(1.5));
    await lift(tester, fingers);
  });

  group('a bar that is there while nothing is zoomed', () {
    late bool isBarVisible;
    late int changes;

    Future<void> show(WidgetTester tester, {bool strictScale = true}) async {
      isBarVisible = true;
      changes = 0;
      await pumpOnScreen(
        tester,
        StatefulBuilder(
          builder: (context, setState) => Column(
            children: [
              if (isBarVisible) const SizedBox(height: 56),
              Expanded(
                child: PhotoViewCallbacks(
                  onScaleStateChanged: (n) {
                    if (isBarVisible == !n.isZoomedIn) return;
                    changes++;
                    setState(() => isBarVisible = !n.isZoomedIn);
                  },
                  child: PhotoView.customChild(
                    controller: controller,
                    childSize: const Size(400, 600),
                    minScale: const PhotoViewScale.contained(),
                    maxScale: const PhotoViewScale.covered(3),
                    strictScale: strictScale,
                    child: child,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    /// Two fingers that go through these distances without leaving the screen.
    Future<void> pinchThrough(
      WidgetTester tester,
      List<double> distances,
    ) async {
      const middle = Offset(200, 350);
      var distance = distances.first;
      Offset arm() => Offset(distance / 2, 0);
      final first = await tester.startGesture(middle - arm());
      final last = await tester.startGesture(middle + arm());
      for (final goal in distances.skip(1)) {
        final start = distance;
        for (var i = 1; i <= 20; i++) {
          distance = start + (goal - start) * i / 20;
          await first.moveTo(middle - arm());
          await last.moveTo(middle + arm());
          await tester.pump(const Duration(milliseconds: 16));
        }
      }
      await first.up();
      await last.up();
      await tester.pumpAndSettle();
    }

    for (final (name, scale, distances) in [
      ('zoomed', 2.0, [300.0, 120.0, 160.0, 60.0]),
      ('not zoomed', null, [100.0, 200.0, 60.0]),
    ]) {
      testWidgets(
          'comes back at minScale if the photo was $name before the pinch',
          (tester) async {
        await show(tester);
        if (scale != null) {
          controller.jumpTo(scale: scale);
          await tester.pumpAndSettle();
          expect(isBarVisible, isFalse);
        }
        await pinchThrough(tester, distances);
        expect(controller.value!.scale, controller.value!.minScale);
        expect(isBarVisible, isTrue);
      });
    }

    testWidgets('goes away and stays away if a pinch zooms in a bit',
        (tester) async {
      await show(tester);
      await pinchThrough(tester, [100, 106]);
      expect(isBarVisible, isFalse);
      expect(changes, 1);
    });

    for (final strictScale in [true, false]) {
      final name = strictScale ? 'with strictScale' : 'without strictScale';

      testWidgets('comes back once if a pinch ends near the start, $name',
          (tester) async {
        await show(tester, strictScale: strictScale);
        controller.jumpTo(scale: 2);
        await tester.pumpAndSettle();
        expect(isBarVisible, isFalse);
        // A bit less than the scale at which it fits without the bar.
        final distance = 200 * controller.value!.initialScale / 2 * 0.97;
        await pinchThrough(tester, [200, distance, distance * 0.99]);
        expect(isBarVisible, isTrue);
        expect(changes, 2);
      });
    }

    // Without the bar, the photo is smaller than its minScale.
    testWidgets('comes back once if the photo is too small without it',
        (tester) async {
      await show(tester, strictScale: false);
      await pinchThrough(tester, [100, 106]);
      expect(isBarVisible, isTrue);
      expect(changes, 2);
      final metrics = controller.value!;
      expect(metrics.scaleState, PhotoViewScaleState.initial);
      expect(metrics.scale, metrics.initialScale);
    });
  });

  testWidgets(
      'an animateTo at the end of a pinch makes a full turn, also if the photo '
      'has to grow back to its initialScale', (tester) async {
    await pumpOnScreen(
      tester,
      PhotoViewCallbacks(
        onScaleEnd: (n) => n.controller.animateTo(rotation: 2 * math.pi),
        child: PhotoView.customChild(
          controller: controller,
          childSize: const Size(400, 400),
          minScale: const PhotoViewScale.contained(),
          child: child,
        ),
      ),
    );
    for (final finger in await pinch(tester, center, from: 200, to: 100)) {
      await finger.up();
    }
    await tester.pump();
    expect(controller.value!.scale, 0.5);
    var highest = 0.0;
    var lowest = 2 * math.pi;
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 16));
      highest = math.max(highest, controller.value!.rotation);
      lowest = math.min(lowest, controller.value!.rotation);
    }
    expect(lowest, lessThan(math.pi));
    expect(highest, moreOrLessEquals(2 * math.pi));
    expect(controller.value!.scale, 1);
  });
}

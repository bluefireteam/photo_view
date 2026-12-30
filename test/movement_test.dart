// How a photo moves, and what the metrics, the frames and the gallery show of
// it.
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:photo_view/photo_view.dart';
import 'package:photo_view/src/controller/photo_view_geometry.dart';
import 'package:photo_view/src/view/photo_view_viewport.dart';

import 'helpers/pump.dart';
import 'helpers/test_image_provider.dart';

const center = Offset(200, 200);

/// Photos of common cameras and screens, and some odd ones.
const imageSizes = [
  Size(1080, 1920),
  Size(1920, 1080),
  Size(4032, 3024),
  Size(533, 800),
  Size(1023, 767),
  Size(1333, 2000),
];

/// How far a flick goes between two touch events, in pixels.
const flickSteps = [10.0, 20.0, 30.0, 40.0, 60.0, 90.0, 120.0];

/// The names of the widgets that are built while [body] runs.
Future<List<String>> buildsDuring(Future<void> Function() body) async {
  final builds = <String>[];
  debugOnRebuildDirtyWidget = (element, _) {
    builds.add(element.widget.toStringShort());
  };
  try {
    await body();
  } finally {
    debugOnRebuildDirtyWidget = null;
  }
  return builds;
}

/// Where the last frame painted a [point] of a photo that fills the screen.
Offset paintedAt(WidgetTester tester, Offset point) {
  final layer = tester.layers.whereType<TransformLayer>().last;
  return MatrixUtils.transformPoint(layer.transform!, point);
}

Matcher closeToOffset(Offset expected, [double distance = 1e-6]) {
  return within<Offset>(distance: distance, from: expected);
}

void main() {
  late PhotoViewController controller;
  late PageController pages;
  setUp(() {
    controller = PhotoViewController();
    pages = PageController();
  });

  PhotoView view({
    Size childSize = const Size(400, 400),
    double? initialScale,
    PhotoViewScale maxScale = const PhotoViewScale.absolute(double.infinity),
    AlignmentGeometry alignment = Alignment.center,
    bool strictScale = false,
    bool rotateEnabled = false,
    bool unboundedPan = false,
    Widget content = child,
  }) {
    return PhotoView.customChild(
      childSize: childSize,
      controller: controller,
      initialScale: initialScale == null
          ? const PhotoViewScale.contained()
          : PhotoViewScale.absolute(initialScale),
      maxScale: maxScale,
      alignment: alignment,
      strictScale: strictScale,
      rotateEnabled: rotateEnabled,
      unboundedPan: unboundedPan,
      child: content,
    );
  }

  /// The [first] photo and two empty pages.
  Widget gallery(Widget first) {
    return PhotoViewGallery(
      controller: pages,
      children: [first, const SizedBox(), const SizedBox()],
    );
  }

  /// Drags in small steps, like a finger does, and stops before it leaves.
  Future<void> dragSlowly(
    WidgetTester tester,
    Offset offset, {
    Offset from = center,
  }) async {
    const steps = 60;
    final finger = await tester.startGesture(from);
    for (var i = 0; i < steps; i++) {
      await finger.moveBy(offset / steps.toDouble());
      await tester.pump(const Duration(milliseconds: 8));
    }
    await tester.pump(const Duration(seconds: 1));
    await lift(tester, [finger]);
  }

  group('a PhotoView in a gallery', () {
    testWidgets('does the same as one without a gallery', (tester) async {
      final gestures = <Future<void> Function()>[
        // With strictScale, a pinch stops at the limit.
        () async {
          final fingers = await pinch(tester, center, to: 400);
          expect(controller.value!.scale, 2);
          await lift(tester, fingers);
          expect(controller.value!.scale, 2);
        },
        // With unboundedPan, a photo that fits can be dragged away.
        () async {
          await dragSlowly(tester, const Offset(0, 120));
          expect(controller.value!.position.dy, inInclusiveRange(60, 120));
        },
        // With rotateEnabled, it turns with the fingers.
        () async {
          final [a, b] = await pinch(tester, center, to: 100);
          await a.moveBy(const Offset(0, 50));
          await b.moveBy(const Offset(0, -50));
          await lift(tester, [a, b]);
          expect(controller.value!.rotation, moreOrLessEquals(-math.pi / 4));
        },
        () async {
          await doubleTapAt(tester, center);
          expect(controller.value!.scaleState, PhotoViewScaleState.covering);
        },
      ];
      for (final isInGallery in [false, true]) {
        for (final gesture in gestures) {
          controller = PhotoViewController();
          final photo = view(
            childSize: const Size(400, 200),
            maxScale: const PhotoViewScale.absolute(2),
            strictScale: true,
            rotateEnabled: true,
            unboundedPan: true,
          );
          await pumpOnScreen(
            tester,
            KeyedSubtree(
              key: UniqueKey(),
              child: isInGallery ? gallery(photo) : photo,
            ),
          );
          await gesture();
        }
      }
    });

    testWidgets('can hide an app bar while it is zoomed', (tester) async {
      final image = await createImage(tester, width: 400, height: 400);
      final images = [
        for (var i = 0; i < 2; i++) TestImageProvider.loaded(image),
      ];
      final log = <String>[];
      var isAppBarVisible = true;
      await pumpOnScreen(
        tester,
        StatefulBuilder(
          builder: (context, setState) => Scaffold(
            appBar: isAppBarVisible ? AppBar() : null,
            body: PhotoViewCallbacks(
              onScaleStateChanged: (notification) {
                setState(() => isAppBarVisible = !notification.isZoomedIn);
              },
              onTapUp: (notification) {
                log.add('tapped ${notification.pageIndex}');
              },
              child: PhotoViewGallery.builder(
                controller: pages,
                physics: const BouncingScrollPhysics(),
                itemCount: images.length,
                itemBuilder: (context, index) => PhotoView(
                  image: images[index],
                  controller: controller,
                  minScale: const PhotoViewScale.contained(0.8),
                  maxScale: const PhotoViewScale.covered(2),
                ),
              ),
            ),
          ),
        ),
      );
      expect(find.byType(AppBar), findsOneWidget);
      await lift(tester, await pinch(tester, center, to: 400));
      expect(find.byType(AppBar), findsNothing);
      expect(
        controller.value?.scale,
        2,
        reason: 'twice the scale that covers the view',
      );
      await doubleTapAt(tester, center);
      expect(find.byType(AppBar), findsOneWidget);
      // Smaller is not zoomed in.
      await lift(tester, await pinch(tester, center, from: 200, to: 50));
      expect(find.byType(AppBar), findsOneWidget);
      expect(
        controller.value?.scale,
        moreOrLessEquals(controller.value!.initialScale * 0.8),
      );

      pages.jumpToPage(1);
      await tester.pumpAndSettle();
      await tester.tapAt(center);
      await tester.pump(kDoubleTapTimeout);
      expect(log, ['tapped 1']);
    });
  });

  group('the state of a photo', () {
    /// Moves a photo in all the ways there are, and calls [check] every time
    /// that something can have changed.
    Future<void> moveInEveryWay(
      WidgetTester tester, {
      required Widget Function(Widget view) wrap,
      required Future<void> Function(String cause) check,
    }) async {
      Future<void> settle(String cause) async {
        await check(cause);
        while (tester.hasRunningAnimations) {
          await tester.pump(const Duration(milliseconds: 16));
          await check(cause);
        }
        await tester.pump(kDoubleTapTimeout);
        await check(cause);
      }

      Future<void> show({
        Size childSize = const Size(300, 200),
        Size screen = const Size(400, 400),
      }) {
        return pumpOnScreen(
          tester,
          wrap(
            view(
              childSize: childSize,
              maxScale: const PhotoViewScale.covered(3),
              rotateEnabled: true,
            ),
          ),
          screen: screen,
        );
      }

      await show();
      await settle('the first layout');
      final [a, b] = await pinch(tester, const Offset(150, 250));
      await check('a pinch');
      await a.moveBy(const Offset(5, 30));
      await check('a twist');
      await b.moveBy(const Offset(300, 0));
      await check('a pinch past the limit');
      for (final finger in [a, b]) {
        await finger.up();
      }
      await settle('the way back to the limit');
      final finger = await tester.startGesture(center);
      for (var i = 1; i <= 10; i++) {
        await finger.moveBy(
          const Offset(-15, 5),
          timeStamp: Duration(milliseconds: 8 * i),
        );
        await check('a drag');
      }
      await finger.up(timeStamp: const Duration(milliseconds: 81));
      await settle('a fling');
      await show(screen: const Size(300, 500));
      await settle('another screen');
      await show(childSize: const Size(100, 700));
      await settle('another child');
      await tester.tapAt(center);
      await tester.pump(const Duration(milliseconds: 60));
      await tester.tapAt(center);
      await settle('a double tap');
      controller.jumpTo(scale: 2, focalPoint: const Offset(10, 20));
      await settle('a jump');
      controller.animateTo(position: const Offset(0, 50), rotation: 1).ignore();
      await settle('an animation');
      controller.reset();
      await settle('a reset');
    }

    testWidgets('is one object, which everybody shares', (tester) async {
      PhotoViewMetrics? told;
      final causes = <String>{};
      await moveInEveryWay(
        tester,
        wrap: (view) => PhotoViewCallbacks(
          onTransformChanged: (n) => told = n.metrics,
          child: view,
        ),
        check: (cause) async {
          final value = controller.value!;
          if (told != value) causes.add('$cause: another notification');
          await tester.pump();
          expect(controller.value, value);
          // Two points tell where it is, how big it is and how it is turned.
          for (final point in const [Offset.zero, Offset(90, 40)]) {
            final painted = paintedAt(tester, point);
            final expected = value.childToLocal(point);
            if ((painted - expected).distance > 1e-6) {
              causes.add('$cause: painted at $painted, not at $expected');
            }
          }
        },
      );
      expect(causes, isEmpty);
    });

    test('cannot be changed from outside', () {
      // It could not be a constant if one of its fields was not final.
      const metrics = PhotoViewMetrics(
        position: Offset(1, 2),
        scale: 3,
        rotation: 0.5,
        scaleState: PhotoViewScaleState.zoomedIn,
        initialScale: 1,
        minScale: 0.5,
        maxScale: 4,
        childSize: Size(200, 100),
        viewportSize: Size(400, 400),
      );
      final other = metrics.copyWith(scale: 2, position: Offset.zero);
      expect((metrics.scale, metrics.position), (3.0, const Offset(1, 2)));
      expect((other.scale, other.position), (2.0, Offset.zero));
    });

    testWidgets('a photo on the screen never changes without telling',
        (tester) async {
      PhotoViewMetrics? heard;
      controller.addListener(() => heard = controller.value);
      final secrets = <String>[];
      await moveInEveryWay(
        tester,
        wrap: (view) => view,
        check: (cause) async {
          if (heard != controller.value) secrets.add(cause);
        },
      );
      expect(secrets, isEmpty);
    });

    testWidgets('reading writes nothing, not even in a build', (tester) async {
      final read = <double?>[];
      late StateSetter rebuild;
      var calls = 0;
      controller.addListener(() => calls++);
      expect(controller.value, isNull);
      expect(controller.value, isNull);
      expect(calls, 0);

      await pumpOnScreen(
        tester,
        StatefulBuilder(
          builder: (context, setState) {
            rebuild = setState;
            read.add(controller.value?.scale);
            return view(childSize: const Size(200, 100));
          },
        ),
      );
      final value = controller.value;
      calls = 0;
      for (var i = 0; i < 3; i++) {
        rebuild(() {});
        await tester.pump();
      }
      expect(read, [null, 2, 2, 2]);
      expect(controller.value, same(value));
      expect(calls, 0);
      expect(tester.binding.hasScheduledFrame, isFalse);
    });
  });

  group('the limits of a photo', () {
    testWidgets('a drag, a controller, the layout and a gallery agree',
        (tester) async {
      for (final alignment in const [
        Alignment.center,
        Alignment.centerLeft,
        Alignment(0.4, -1),
      ]) {
        for (final rotation in [0.0, 0.6, math.pi / 2]) {
          final reason = '$alignment, turned by $rotation';
          controller = PhotoViewController();
          pages = PageController();
          final widget = KeyedSubtree(
            key: UniqueKey(),
            child: gallery(view(alignment: alignment)),
          );
          await pumpOnScreen(tester, widget);
          // Moves the photo to both of its ends from code.
          controller
            ..jumpTo(scale: 2, rotation: rotation)
            ..jumpTo(position: const Offset(9999, 0));
          final start = controller.value!.position;
          controller.jumpTo(position: const Offset(-9999, 0));
          final end = controller.value!.position;
          expect(start.dx - end.dx, greaterThan(399), reason: reason);
          expect(controller.value!.clamp(end), end, reason: reason);

          // Moves the photo to the same end with a finger. The page stays.
          controller.jumpTo(position: end + const Offset(150, 0));
          await dragSlowly(tester, const Offset(-300, 0));
          expect(
            controller.value!.position,
            closeToOffset(end),
            reason: reason,
          );
          expect(pages.page, 0, reason: reason);

          // A bigger view brings it to the end that it has there.
          await pumpOnScreen(tester, widget, screen: const Size(500, 400));
          final end500 = controller.value!.position;
          expect(end500.dx, greaterThan(end.dx + 1), reason: reason);
          controller.jumpTo(position: const Offset(-9999, 0));
          expect(
            controller.value!.position.dx,
            moreOrLessEquals(end500.dx),
            reason: reason,
          );
          await pumpOnScreen(tester, widget);

          // The photo is at its end, so the next drag moves the page.
          controller.jumpTo(position: const Offset(-9999, 0));
          await tester.pump();
          await dragSlowly(tester, const Offset(-300, 0));
          expect(pages.page, 1, reason: reason);
        }
      }
    });

    testWidgets('a photo that is 0.00000000001 px too wide fits',
        (tester) async {
      await pumpOnScreen(
        tester,
        gallery(
          view(childSize: const Size(400.00000000001, 100), initialScale: 1),
        ),
      );
      await dragSlowly(tester, const Offset(-250, 0));
      expect(pages.page, 1);
    });
  });

  group('a movement', () {
    testWidgets('builds no widgets', (tester) async {
      await pumpOnScreen(tester, view());
      await tester.pump();
      final movements = <String, Future<void> Function()>{
        'pinch': () async {
          await lift(tester, await pinch(tester, center));
        },
        'pan': () => dragSlowly(tester, const Offset(80, 50)),
        'fling': () async {
          await tester.flingFrom(center, const Offset(-60, 0), 1000);
          await tester.pumpAndSettle();
        },
        'double tap': () => doubleTapAt(tester, center),
        'jump': () async {
          controller.jumpTo(scale: 3, rotation: 1);
          await tester.pump();
        },
        'animation': () async {
          controller.animateTo(scale: 5).ignore();
          await tester.pumpAndSettle();
        },
      };
      for (final MapEntry(key: name, value: move) in movements.entries) {
        final before = controller.value;
        expect(await buildsDuring(move), isEmpty, reason: name);
        expect(controller.value, isNot(before), reason: name);
      }
    });

    testWidgets('the render object hears of a movement and paints again',
        (tester) async {
      await pumpOnScreen(tester, view());
      final viewport = tester.renderObject(find.byType(PhotoViewViewport));
      final content = tester.renderObject(
        find
            .ancestor(
              of: find.byKey(childKey),
              matching: find.byType(RepaintBoundary),
            )
            .first,
      );
      expect(viewport.debugNeedsPaint, isFalse);
      controller.jumpTo(scale: 2);
      expect(viewport.debugNeedsPaint, isTrue, reason: 'at once');
      expect(content.debugNeedsPaint, isFalse);
      expect(viewport.debugNeedsLayout, isFalse);
      expect(SchedulerBinding.instance.hasScheduledFrame, isTrue);
      await tester.pump();
      expect(viewport.debugNeedsPaint, isFalse);
      expect(childRect(tester).width, 800);
    });

    testWidgets('a frame shows what the controller says at that moment',
        (tester) async {
      late StateSetter rebuild;
      var isMoving = false;
      await pumpOnScreen(
        tester,
        Column(
          children: [
            StatefulBuilder(
              builder: (context, setState) {
                rebuild = setState;
                // In the middle of the frame.
                if (isMoving) {
                  controller.jumpTo(position: const Offset(100, 0));
                }
                return const SizedBox();
              },
            ),
            Expanded(child: view(initialScale: 3)),
          ],
        ),
      );
      rebuild(() => isMoving = true);
      final painted = <Offset>[];
      final said = <Offset>[];
      for (var i = 0; i < 2; i++) {
        SchedulerBinding.instance.addPostFrameCallback((_) {
          painted.add(paintedAt(tester, center) - center);
          said.add(controller.value!.position);
        });
        await tester.pump();
        isMoving = false;
      }
      expect(said, const [Offset.zero, Offset(100, 0)]);
      expect(painted, said);
    });
  });

  group('gestures and frames', () {
    testWidgets('30 frames of a GIF build 30 widgets', (tester) async {
      final image = await createImage(tester);
      final provider = TestImageProvider.loaded(image);
      await pumpOnScreen(tester, PhotoView(image: provider));
      await tester.pump();
      final builds = await buildsDuring(() async {
        for (var i = 0; i < 30; i++) {
          provider.completer.emitFrame(image);
          await tester.pump(const Duration(milliseconds: 16));
        }
      });
      expect(builds, hasLength(30));
      expect(builds.toSet(), hasLength(1), reason: 'always the same widget');
    });

    testWidgets('a pinch keeps the same point of the photo between the fingers',
        (tester) async {
      await pumpOnScreen(tester, view(initialScale: 1));
      const point = Offset(300, 300);
      final box = tester.renderObject<RenderBox>(find.byKey(childKey));
      final grabbed = box.globalToLocal(point);
      // They end three times as far from each other.
      final fingers = await pinch(tester, point, from: 60, to: 180, steps: 60);
      final distance = (box.localToGlobal(grabbed) - point).distance;
      expect(distance, lessThan(0.05));
      expect(controller.value!.scale, moreOrLessEquals(3, epsilon: 0.005));
      await lift(tester, fingers);
    });

    testWidgets('two fingers that move 20 px move the photo by 20 px',
        (tester) async {
      await pumpOnScreen(tester, view(initialScale: 3));
      final a = await tester.startGesture(const Offset(150, 200), pointer: 1);
      final b = await tester.startGesture(const Offset(250, 200), pointer: 2);
      // The second finger moves away and back, so that the gesture has started.
      for (final step in const [Offset(2, 0), Offset(-2, 0)]) {
        for (var i = 0; i < 20; i++) {
          await b.moveBy(step);
        }
      }
      expect(controller.value!.scale, moreOrLessEquals(3));
      final before = controller.value!.position;
      for (var i = 0; i < 20; i++) {
        await a.moveBy(const Offset(1, 0));
        await b.moveBy(const Offset(1, 0));
      }
      expect(
        controller.value!.position - before,
        closeToOffset(const Offset(20, 0), 0.05),
      );
      await lift(tester, [a, b]);
    });

    /// How many of 10 taps arrive if the finger moves by [shake] pixels.
    Future<int> countTaps(WidgetTester tester, double shake) async {
      var taps = 0;
      await pumpOnScreen(
        tester,
        PhotoViewCallbacks(onTapUp: (_) => taps++, child: gallery(view())),
      );
      controller.jumpTo(scale: 3);
      await tester.pump();
      for (var i = 0; i < 10; i++) {
        final finger = await tester.startGesture(center);
        if (shake != 0) await finger.moveBy(Offset(shake, 0));
        await lift(tester, [finger]);
        await tester.pump(kDoubleTapTimeout);
      }
      return taps;
    }

    testWidgets('all taps arrive if the finger does not move', (tester) async {
      expect(await countTaps(tester, 0), 10);
    });

    testWidgets('all taps arrive if the finger moves by 0.5 px',
        (tester) async {
      expect(await countTaps(tester, 0.5), 10);
    });

    testWidgets('all taps arrive if the finger moves by 8 px', (tester) async {
      expect(await countTaps(tester, 8), 10);
    });

    testWidgets('every swipe on a photo that fits changes the page',
        (tester) async {
      final lost = <(double, Size)>[];
      for (var width = 320.0; width <= 440; width += 10 / 3) {
        for (final size in imageSizes) {
          controller = PhotoViewController();
          pages = PageController();
          final photos = gallery(view(childSize: size));
          await pumpOnScreen(
            tester,
            KeyedSubtree(key: UniqueKey(), child: photos),
            screen: Size(width, 800),
          );
          await dragSlowly(
            tester,
            Offset(-width * 0.7, 0),
            from: Offset(width * 0.9, 400),
          );
          if (pages.page != 1) lost.add((width, size));
        }
      }
      expect(lost, isEmpty);
    });

    testWidgets(
        'every flick changes the page, from 10 to 120 px between events',
        (tester) async {
      final lost = <double>[];
      for (final step in flickSteps) {
        controller = PhotoViewController();
        pages = PageController();
        await pumpOnScreen(
          tester,
          KeyedSubtree(
            key: UniqueKey(),
            child: gallery(view(childSize: const Size(200, 200))),
          ),
        );
        final finger = await tester.startGesture(const Offset(350, 200));
        var time = Duration.zero;
        for (var x = 0.0; x < 240; x += step) {
          time += const Duration(milliseconds: 8);
          await finger.moveBy(Offset(-step, 0), timeStamp: time);
        }
        await finger.up(timeStamp: time + const Duration(milliseconds: 1));
        await tester.pumpAndSettle();
        if (pages.page != 1) lost.add(step);
      }
      expect(lost, isEmpty);
    });

    testWidgets('the top edge of a turned photo stops at 0 px', (tester) async {
      await pumpOnScreen(
        tester,
        view(childSize: const Size(400, 100), initialScale: 2),
      );
      controller.jumpTo(rotation: math.pi / 2);
      await tester.pump();
      await tester.dragFrom(center, const Offset(0, 900));
      await tester.pumpAndSettle();
      expect(childRect(tester).top, moreOrLessEquals(0));
    });

    testWidgets('a child that is scaled down gets the touches everywhere on it',
        (tester) async {
      var hits = 0;
      await pumpOnScreen(
        tester,
        view(
          childSize: const Size(1600, 1600),
          initialScale: 0.25,
          content: Listener(
            behavior: HitTestBehavior.opaque,
            onPointerDown: (_) => hits++,
            child: child,
          ),
        ),
      );
      expect(childRect(tester), const Rect.fromLTWH(0, 0, 400, 400));
      var touches = 0;
      for (var x = 20.0; x < 400; x += 40) {
        for (var y = 20.0; y < 400; y += 40) {
          touches++;
          final finger = await tester.startGesture(
            Offset(x, y),
            pointer: touches,
          );
          await finger.cancel();
        }
      }
      await tester.pump(const Duration(seconds: 1));
      expect(touches, 100);
      expect(hits, 100);
    });
  });
}

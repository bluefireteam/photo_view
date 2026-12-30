import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:photo_view/photo_view.dart';

import 'helpers/pump.dart';
import 'helpers/test_image_provider.dart';

const center = Offset(200, 200);

const view = PhotoView.customChild(childSize: Size(200, 100), child: child);

Future<void> tap(WidgetTester tester, [Offset position = center]) async {
  await tester.tapAt(position);
  await tester.pumpAndSettle(kDoubleTapTimeout);
}

void main() {
  late List<String> log;
  setUp(() => log = []);

  /// Writes everything down.
  Widget logAll(Widget child) {
    return PhotoViewCallbacks(
      onTapDown: (n) => log.add('tapDown'),
      onTapUp: (n) => log.add('tapUp'),
      onTapCancel: (n) => log.add('tapCancel'),
      onDoubleTap: (n) => log.add('doubleTap'),
      onScaleStart: (n) => log.add('scaleStart'),
      onScaleUpdate: (n) => log.add('scaleUpdate'),
      onScaleEnd: (n) => log.add('scaleEnd'),
      onScaleStateChanged: (n) => log.add(n.scaleState.name),
      onTransformChanged: (n) => log.add('transform'),
      onImageLoaded: (n) => log.add('loaded'),
      onImageError: (n) => log.add('error'),
      child: child,
    );
  }

  group('taps', () {
    testWidgets('go to a detector around if nobody asks for them (#220, #358)',
        (tester) async {
      await pumpOnScreen(
        tester,
        GestureDetector(
          onTap: () => log.add('outer tap'),
          onLongPress: () => log.add('outer long press'),
          child: PhotoViewCallbacks(
            onDoubleTap: (_) {},
            onTransformChanged: (_) {},
            child: view,
          ),
        ),
      );
      await tap(tester);
      await tester.longPressAt(center);
      expect(log, ['outer tap', 'outer long press']);
    });

    testWidgets('go to the callbacks if they ask', (tester) async {
      await pumpOnScreen(
        tester,
        GestureDetector(
          onTap: () => log.add('outer tap'),
          child: logAll(view),
        ),
      );
      log.clear();
      await tap(tester);
      expect(log, ['tapDown', 'tapUp']);
    });

    testWidgets('leave the long press to a detector around (#548, #414)',
        (tester) async {
      final controller = PhotoViewController();
      late Offset? point;
      await pumpOnScreen(
        tester,
        PhotoViewGallery(
          children: [
            GestureDetector(
              onLongPressStart: (details) {
                log.add('long press');
                point = controller.value?.localToChild(details.localPosition);
              },
              child: PhotoViewCallbacks(
                onTapUp: (_) => log.add('tap'),
                child: PhotoView.customChild(
                  childSize: const Size(400, 400),
                  controller: controller,
                  child: child,
                ),
              ),
            ),
            const SizedBox(),
          ],
        ),
      );
      await tester.longPressAt(const Offset(100, 100));
      await tester.pumpAndSettle();
      expect(log, ['long press']);
      expect(point, const Offset(100, 100));

      // localToChild also finds the point of a zoomed photo.
      controller.jumpTo(scale: 2);
      await tester.pump();
      await tester.longPressAt(const Offset(100, 100));
      await tester.pumpAndSettle();
      expect(log, ['long press', 'long press']);
      expect(point, const Offset(150, 150));

      // The other gestures still work.
      await doubleTapAt(tester, center);
      expect(controller.value?.scale, 1);
      await tester.tapAt(center);
      await tester.pump(kDoubleTapTimeout);
      expect(log.last, 'tap');
    });

    testWidgets('go to all the callbacks, the closest ones first',
        (tester) async {
      await pumpOnScreen(
        tester,
        PhotoViewCallbacks(
          onTapUp: (_) => log.add('far'),
          child: PhotoViewCallbacks(
            onDoubleTap: (_) {},
            child: PhotoViewCallbacks(
              onTapUp: (_) => log.add('close'),
              child: view,
            ),
          ),
        ),
      );
      await tap(tester);
      expect(log, ['close', 'far']);
    });

    testWidgets('go to the callbacks that ask from far away', (tester) async {
      await pumpOnScreen(
        tester,
        PhotoViewCallbacks(
          onTapUp: (_) => log.add('far'),
          child: PhotoViewCallbacks(onDoubleTap: (_) {}, child: view),
        ),
      );
      await tap(tester);
      expect(log, ['far']);
    });

    testWidgets('are not detected for a NotificationListener alone',
        (tester) async {
      await pumpOnScreen(
        tester,
        NotificationListener<PhotoViewNotification>(
          onNotification: (notification) {
            log.add('${notification.runtimeType}');
            return false;
          },
          child: view,
        ),
      );
      log.clear();
      await tap(tester);
      expect(log, isEmpty);
      await doubleTapAt(tester, center);
      expect(log.toSet(), {
        'PhotoViewDoubleTapNotification',
        'PhotoViewScaleStateNotification',
        'PhotoViewTransformNotification',
      });
    });

    testWidgets('tell where they are (#262, #546)', (tester) async {
      final positions = <Offset?>[];
      await pumpOnScreen(
        tester,
        Padding(
          padding: const EdgeInsets.only(top: 100, left: 100),
          child: PhotoViewCallbacks(
            onTapUp: (n) => positions
              ..add(n.globalPosition)
              ..add(n.localPosition)
              ..add(n.childPosition),
            child: view,
          ),
        ),
      );
      // 300x300 with an image of 300x150 in the middle.
      await tap(tester, const Offset(250, 210));
      expect(positions, const [
        Offset(250, 210),
        Offset(150, 110),
        Offset(100, 70 / 3),
      ]);
      positions.clear();
      await tap(tester, const Offset(250, 110));
      expect(positions.last, isNull);
    });

    testWidgets('are cancelled if a button of the child takes them',
        (tester) async {
      await pumpOnScreen(
        tester,
        PhotoViewCallbacks(
          onTapDown: (_) => log.add('down'),
          onTapUp: (_) => log.add('up'),
          onTapCancel: (_) => log.add('cancel'),
          child: PhotoView.customChild(
            child: GestureDetector(
              onTap: () => log.add('button'),
              child: const ColoredBox(color: Colors.red),
            ),
          ),
        ),
      );
      final gesture = await tester.startGesture(center);
      await tester.pump(kPressTimeout * 2);
      await gesture.up();
      await tester.pumpAndSettle(kDoubleTapTimeout);
      expect(log, unorderedEquals(['down', 'cancel', 'button']));
    });

    testWidgets('work without any other gesture', (tester) async {
      await pumpOnScreen(
        tester,
        logAll(
          const PhotoView.customChild(
            panEnabled: false,
            scaleEnabled: false,
            doubleTapEnabled: false,
            child: child,
          ),
        ),
      );
      log.clear();
      await tap(tester);
      await doubleTapAt(tester, center);
      expect(log, contains('tapUp'));
      expect(log, contains('doubleTap'));
      expect(log, isNot(contains('transform')));
    });

    testWidgets('next to a round background follow hitTestBehavior (#325)',
        (tester) async {
      for (final behavior in HitTestBehavior.values) {
        log.clear();
        await pumpOnScreen(
          tester,
          Stack(
            fit: StackFit.expand,
            children: [
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => log.add('behind'),
              ),
              PhotoViewCallbacks(
                onTapDown: (_) => log.add('photo'),
                child: PhotoView.customChild(
                  childSize: const Size(100, 100),
                  initialScale: const PhotoViewScale.absolute(1),
                  hitTestBehavior: behavior,
                  backgroundDecoration: const BoxDecoration(
                    color: Colors.black,
                    shape: BoxShape.circle,
                  ),
                  child: child,
                ),
              ),
            ],
          ),
        );
        // The corner is outside of the circle.
        final gesture = await tester.startGesture(const Offset(5, 5));
        await tester.pump(kPressTimeout * 2);
        await gesture.up();
        await tester.pumpAndSettle(kDoubleTapTimeout);
        expect(
          log.contains('photo'),
          behavior != HitTestBehavior.deferToChild,
          reason: '$behavior',
        );
        expect(
          log.contains('behind'),
          behavior == HitTestBehavior.deferToChild,
          reason: '$behavior',
        );
      }
    });

    testWidgets('next to the content reach what is behind with hitTestBehavior',
        (tester) async {
      final reached = <HitTestBehavior>[];
      for (final behavior in HitTestBehavior.values) {
        await pumpOnScreen(
          tester,
          Stack(
            key: UniqueKey(),
            children: [
              Positioned.fill(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => reached.add(behavior),
                ),
              ),
              Positioned.fill(
                child: PhotoView.customChild(
                  hitTestBehavior: behavior,
                  backgroundDecoration: const BoxDecoration(),
                  childSize: const Size(200, 50),
                  child: child,
                ),
              ),
            ],
          ),
        );
        await tester.tapAt(const Offset(200, 20));
        await tester.pump(const Duration(seconds: 1));
      }
      expect(
        reached,
        [HitTestBehavior.deferToChild, HitTestBehavior.translucent],
      );
    });

    testWidgets('cause no error if the view goes away under the finger',
        (tester) async {
      Widget build({required bool isThere}) => PhotoViewCallbacks(
            onTapUp: (_) {},
            child: isThere
                ? const PhotoView.customChild(child: child)
                : const SizedBox(),
          );
      await pumpOnScreen(tester, build(isThere: true));
      final finger = await tester.startGesture(const Offset(200, 200));
      // Long enough to be a tap down.
      await tester.pump(const Duration(milliseconds: 200));
      await pumpOnScreen(tester, build(isThere: false));
      final exception = tester.takeException();
      await finger.up();
      await tester.pump(const Duration(seconds: 1));
      expect(exception, isNull);
    });

    testWidgets('are detected as soon as somebody asks', (tester) async {
      Widget build(ValueChanged<PhotoViewTapUpNotification>? onTapUp) =>
          PhotoViewCallbacks(onTapUp: onTapUp, child: view);
      await pumpOnScreen(tester, build(null));
      await tap(tester);
      await pumpOnScreen(tester, build((_) => log.add('tap')));
      await tap(tester);
      await pumpOnScreen(tester, build(null));
      await tap(tester);
      expect(log, ['tap']);
    });
  });

  group('order', () {
    testWidgets('of a double tap', (tester) async {
      final controller = PhotoViewController();
      await pumpOnScreen(
        tester,
        logAll(
          PhotoView.customChild(
            childSize: const Size(200, 100),
            controller: controller,
            child: child,
          ),
        ),
      );
      controller.addListener(() => log.add('controller'));
      log.clear();
      await doubleTapAt(tester, center);
      expect(log.take(5), [
        'doubleTap',
        'controller',
        'covering',
        'transform',
        'controller',
      ]);
      expect(log.where((event) => event == 'covering'), hasLength(1));
    });

    testWidgets('of a pinch', (tester) async {
      await pumpOnScreen(tester, logAll(view));
      log.clear();
      await lift(tester, await pinch(tester, center));
      final events = log.where((event) => !event.startsWith('tap')).toList();
      expect(events.first, 'scaleStart');
      expect(events.where((event) => event == 'zoomedIn'), hasLength(1));
      final zoomedIn = events.indexOf('zoomedIn');
      expect(events.sublist(zoomedIn - 1, zoomedIn + 3), [
        'scaleUpdate',
        'zoomedIn',
        'transform',
        'scaleUpdate',
      ]);
      expect(events, contains('scaleEnd'));
    });

    testWidgets('puts the onTransformChanged of a layout after the frame',
        (tester) async {
      late StateSetter rebuild;
      double? scale;
      await pumpOnScreen(
        tester,
        StatefulBuilder(
          builder: (context, setState) {
            rebuild = setState;
            return PhotoViewCallbacks(
              onTransformChanged: (n) {
                // Would throw while the frame is being built.
                rebuild(() => scale = n.metrics.scale);
              },
              child: view,
            );
          },
        ),
      );
      expect(scale, 2);
      await pumpOnScreen(tester, view, screen: const Size(800, 800));
      expect(tester.takeException(), isNull);
    });
  });

  group('scale state', () {
    testWidgets('tells where it goes', (tester) async {
      final events = <(PhotoViewScaleState, double, double, bool)>[];
      await pumpOnScreen(
        tester,
        PhotoViewCallbacks(
          onScaleStateChanged: (n) => events.add(
            (
              n.previousScaleState,
              n.metrics.scale,
              n.targetScale,
              n.isZoomedIn
            ),
          ),
          child: view,
        ),
      );
      await doubleTapAt(tester, center);
      await doubleTapAt(tester, center);
      expect(events, [
        (PhotoViewScaleState.initial, 2.0, 4.0, true),
        // The original size is smaller than the screen.
        (PhotoViewScaleState.covering, 4.0, 1.0, false),
      ]);
    });

    testWidgets('tells each of two scale states set in one tick',
        (tester) async {
      final controller = PhotoViewController();
      final states = <PhotoViewScaleState>[];
      await pumpOnScreen(
        tester,
        PhotoViewCallbacks(
          onScaleStateChanged: (n) => states.add(n.scaleState),
          child: PhotoView.customChild(
            childSize: const Size(100, 200),
            controller: controller,
            child: child,
          ),
        ),
      );
      controller
        ..animateToScaleState(PhotoViewScaleState.covering)
        ..animateToScaleState(PhotoViewScaleState.originalSize);
      await tester.pumpAndSettle();
      expect(states, [
        PhotoViewScaleState.covering,
        PhotoViewScaleState.originalSize,
      ]);
    });

    testWidgets('is told when onImageLoaded zooms', (tester) async {
      final image = await createImage(tester);
      final states = <PhotoViewScaleState>[];
      await pumpOnScreen(
        tester,
        PhotoViewCallbacks(
          onImageLoaded: (notification) =>
              notification.controller.animateTo(scale: 10),
          onScaleStateChanged: (notification) =>
              states.add(notification.scaleState),
          child: PhotoView(image: TestImageProvider.loaded(image)),
        ),
      );
      await tester.pumpAndSettle();
      expect(states, [PhotoViewScaleState.zoomedIn]);
    });

    testWidgets('stays when the view gets another size', (tester) async {
      final controller = PhotoViewController();
      final widget = logAll(
        PhotoView.customChild(
          childSize: const Size(200, 100),
          controller: controller,
          child: child,
        ),
      );
      await pumpOnScreen(tester, widget);
      controller.jumpTo(scale: 3);
      log.clear();
      await pumpOnScreen(tester, widget, screen: const Size(800, 800));
      // The scale is below the new initial scale, but another size of the view
      // does not change the scale state.
      expect(controller.value?.scale, 3);
      expect(controller.value?.initialScale, 4);
      expect(log, ['transform']);
    });
  });

  testWidgets('a callback that throws does not stop a double tap',
      (tester) async {
    final controller = PhotoViewController();
    addTearDown(controller.dispose);
    await pumpOnScreen(
      tester,
      PhotoViewCallbacks(
        onScaleStateChanged: (_) => throw StateError('a broken callback'),
        child: PhotoView.customChild(
          controller: controller,
          childSize: const Size(100, 50),
          child: child,
        ),
      ),
    );
    await doubleTapAt(tester, const Offset(200, 200));
    expect(tester.takeException(), isStateError);
    expect(controller.value!.scale, 8);
  });

  group('a callback that moves the content', () {
    testWidgets('wins over a double tap', (tester) async {
      await pumpOnScreen(
        tester,
        PhotoViewCallbacks(
          onDoubleTap: (n) {
            log.add('${n.childPosition}');
            n.controller.animateTo(scale: 5, focalPoint: n.localPosition);
          },
          child: view,
        ),
      );
      const point = Offset(300, 220);
      final box = tester.renderObject<RenderBox>(find.byKey(childKey));
      final pixel = box.globalToLocal(point);
      await doubleTapAt(tester, point);
      expect(log, ['$pixel']);
      expect(childRect(tester).width, 1000);
      expect(
        box.globalToLocal(point),
        within<Offset>(distance: 1e-6, from: pixel),
      );
    });

    testWidgets('wins over the way back to the limits', (tester) async {
      final controller = PhotoViewController();
      await pumpOnScreen(
        tester,
        PhotoViewCallbacks(
          onScaleEnd: (n) => n.controller.animateTo(scale: 2.5),
          child: PhotoView.customChild(
            childSize: const Size(200, 100),
            controller: controller,
            maxScale: const PhotoViewScale.absolute(3),
            child: child,
          ),
        ),
      );
      await lift(tester, await pinch(tester, center, to: 300));
      expect(controller.value?.scale, 2.5);
    });

    testWidgets('leaves out the onTransformChanged of the movement before it',
        (tester) async {
      final controller = PhotoViewController();
      final scales = <double>[];
      final states = <PhotoViewScaleState>[];
      await pumpOnScreen(
        tester,
        PhotoViewCallbacks(
          onTransformChanged: (n) => scales.add(n.metrics.scale),
          onScaleStateChanged: (n) {
            states.add(n.scaleState);
            if (n.metrics.scale == 3) controller.jumpTo(scale: 1);
          },
          child: PhotoView.customChild(
            childSize: const Size(200, 100),
            controller: controller,
            child: child,
          ),
        ),
      );
      scales.clear();
      controller.jumpTo(scale: 3);
      expect(scales, [1]);
      expect(states, [
        PhotoViewScaleState.zoomedIn,
        PhotoViewScaleState.zoomedOut,
      ]);
    });

    testWidgets('may remove the view', (tester) async {
      for (final remove in ['tapUp', 'doubleTap', 'scaleUpdate', 'covering']) {
        late StateSetter rebuild;
        var isVisible = true;
        void hide() => rebuild(() => isVisible = false);
        await pumpOnScreen(
          tester,
          StatefulBuilder(
            key: ValueKey(remove),
            builder: (context, setState) {
              rebuild = setState;
              if (!isVisible) return const SizedBox();
              return PhotoViewCallbacks(
                onTapUp: remove == 'tapUp' ? (_) => hide() : null,
                onDoubleTap: remove == 'doubleTap' ? (_) => hide() : null,
                onScaleUpdate: remove == 'scaleUpdate' ? (_) => hide() : null,
                onScaleStateChanged:
                    remove == 'covering' ? (_) => hide() : null,
                child: view,
              );
            },
          ),
        );
        if (remove == 'tapUp') {
          await tap(tester);
        } else if (remove == 'scaleUpdate') {
          await lift(tester, await pinch(tester, center));
        } else {
          await doubleTapAt(tester, center);
        }
        expect(find.byType(PhotoView), findsNothing, reason: remove);
        expect(tester.takeException(), isNull, reason: remove);
      }
    });
  });

  group('image', () {
    testWidgets('tells once that it loaded, with its size', (tester) async {
      final image = await createImage(tester, width: 200, height: 100);
      final provider = TestImageProvider();
      final events = <PhotoViewImageLoadedNotification>[];
      await pumpOnScreen(
        tester,
        PhotoViewCallbacks(
          onImageLoaded: events.add,
          child: PhotoView(image: provider),
        ),
      );
      expect(events, isEmpty);
      provider.completer.emitFrame(image);
      await tester.pump();
      provider.completer.emitFrame(image);
      await tester.pump();
      expect(events.single.image, provider);
      expect(events.single.imageSize, const Size(200, 100));
      expect(events.single.metrics?.scale, 2);
    });

    testWidgets('that is already loaded can call setState in onImageLoaded',
        (tester) async {
      final image = await createImage(tester);
      final provider = TestImageProvider.loaded(image);
      await pumpOnScreen(tester, _LoadedLabel(image: provider));
      await tester.pump();
      expect(find.text('100.0x100.0'), findsOneWidget);
    });

    testWidgets('tells once that it failed', (tester) async {
      final provider = TestImageProvider();
      final events = <PhotoViewImageErrorNotification>[];
      await pumpOnScreen(
        tester,
        PhotoViewCallbacks(
          onImageError: events.add,
          child: PhotoView(image: provider),
        ),
      );
      provider.completer.fail('broken');
      await tester.pump();
      expect(events.single.error, 'broken');
      expect(events.single.stackTrace, isNotNull);
      expect(events.single.image, provider);
      expect(events.single.metrics, isNull);
    });

    testWidgets('can be tapped while it loads and after it fails',
        (tester) async {
      final provider = TestImageProvider();
      final metrics = <PhotoViewMetrics?>[];
      await pumpOnScreen(
        tester,
        PhotoViewCallbacks(
          onTapUp: (n) => metrics.add(n.metrics),
          onImageError: (_) {},
          child: PhotoView(image: provider),
        ),
      );
      Future<void> tapOnce() async {
        await tester.tapAt(center);
        await tester.pump(kDoubleTapTimeout);
      }

      await tapOnce();
      provider.completer.fail('broken');
      await tester.pump();
      await tapOnce();
      expect(metrics, [null, null]);
    });
  });

  test('notifications describe themselves', () {
    final notification = PhotoViewImageErrorNotification(
      context: _Context(),
      controller: PhotoViewController(),
      image: const AssetImage('a'),
      error: 'broken',
      pageIndex: 3,
    );
    expect(
      '$notification',
      'PhotoViewImageErrorNotification(page: 3, error: broken)',
    );
  });

  testWidgets('a shaky tap and long press reach a detector around (#220, #358)',
      (tester) async {
    final calls = <String>[];
    for (final hold in [800, 40]) {
      // Because of the rounding, 3024 * (390 / 3024) is a bit more than 390. So
      // the photo is a tiny bit wider than the screen.
      await pumpOnScreen(
        tester,
        GestureDetector(
          key: ValueKey(hold),
          onLongPress: () => calls.add('long press'),
          onTap: () => calls.add('tap'),
          child: const PhotoViewGallery(
            children: [
              PhotoView.customChild(childSize: Size(3024, 4032), child: child),
              SizedBox(),
            ],
          ),
        ),
        screen: const Size(390, 844),
      );
      final gesture = await tester.startGesture(const Offset(195, 422));
      await tester.pump(const Duration(milliseconds: 20));
      await gesture.moveBy(const Offset(0.33, 0));
      await tester.pump(Duration(milliseconds: hold));
      await gesture.up();
      await tester.pumpAndSettle(const Duration(seconds: 1));
    }
    expect(calls, ['long press', 'tap']);
  });

  testWidgets('callbacks are silent after the view is gone', (tester) async {
    final controller = PhotoViewController();
    final states = <PhotoViewScaleState>[];
    final view = PhotoViewCallbacks(
      onScaleStateChanged: (n) => states.add(n.scaleState),
      child: PhotoView.customChild(
        childSize: const Size(200, 400),
        controller: controller,
        child: child,
      ),
    );
    await pumpOnScreen(tester, view);
    await pumpOnScreen(tester, const SizedBox());
    controller.jumpTo(scale: 5);
    await tester.pump();
    expect(states, isEmpty);

    controller.reset();
    await pumpOnScreen(tester, view);
    controller.animateToScaleState(PhotoViewScaleState.covering);
    await tester.pumpAndSettle();
    expect(states, [PhotoViewScaleState.covering], reason: 'only once');
  });

  group('a PhotoViewCallbacks around the one that moves the photo', () {
    testWidgets('hears that it is zoomed', (tester) async {
      final states = <PhotoViewScaleState>[];
      final controller = PhotoViewController();
      await pumpOnScreen(
        tester,
        PhotoViewCallbacks(
          onScaleStateChanged: (n) => states.add(n.scaleState),
          child: PhotoViewCallbacks(
            onScaleStateChanged: (n) => n.controller.jumpTo(scale: 5),
            child: PhotoView.customChild(
              childSize: const Size(200, 100),
              controller: controller,
              child: child,
            ),
          ),
        ),
      );
      controller.jumpTo(scale: 4);
      expect(controller.value!.scale, 5);
      expect(states, [PhotoViewScaleState.zoomedIn]);
    });

    testWidgets('hears the last state, also from a NotificationListener',
        (tester) async {
      final states = <PhotoViewScaleState>[];
      final controller = PhotoViewController();
      await pumpOnScreen(
        tester,
        PhotoViewCallbacks(
          onScaleStateChanged: (n) => states.add(n.scaleState),
          child: NotificationListener<PhotoViewScaleStateNotification>(
            onNotification: (notification) {
              if (notification.isZoomedIn) notification.controller.reset();
              return false;
            },
            child: PhotoView.customChild(
              childSize: const Size(200, 100),
              controller: controller,
              child: child,
            ),
          ),
        ),
      );
      controller.jumpTo(scale: 20);
      expect(states.last, PhotoViewScaleState.initial);
    });
  });

  testWidgets(
      'onScaleStateChanged is called if a new controller has another scale '
      'state', (tester) async {
    final states = <PhotoViewScaleState>[];
    Widget screen(PhotoViewController controller) => PhotoViewCallbacks(
          onScaleStateChanged: (n) => states.add(n.scaleState),
          child: PhotoView.customChild(
            childSize: const Size(200, 100),
            controller: controller,
            child: child,
          ),
        );
    final controller = PhotoViewController();
    await pumpOnScreen(tester, screen(controller));
    controller.jumpTo(scale: 20);
    await pumpOnScreen(tester, screen(PhotoViewController()));
    expect(states, [PhotoViewScaleState.zoomedIn, PhotoViewScaleState.initial]);
  });

  group('two PhotoViewCallbacks', () {
    testWidgets('are both called if the inner one throws', (tester) async {
      await pumpOnScreen(
        tester,
        PhotoViewCallbacks(
          onDoubleTap: (_) => log.add('outer'),
          child: PhotoViewCallbacks(
            onDoubleTap: (_) => throw StateError('a broken callback'),
            child: view,
          ),
        ),
      );
      await doubleTapAt(tester, center);
      expect(tester.takeException(), isStateError);
      expect(log, ['outer']);
    });

    testWidgets('only tell the last state if the inner one moves the photo',
        (tester) async {
      final controller = PhotoViewController();
      addTearDown(controller.dispose);
      await pumpOnScreen(
        tester,
        PhotoViewCallbacks(
          onScaleStateChanged: (n) => log.add('state ${n.scaleState.name}'),
          onTransformChanged: (n) => log.add('scale ${n.metrics.scale}'),
          child: PhotoViewCallbacks(
            // For example, a page that does not want to be zoomed.
            onScaleStateChanged: (n) {
              if (n.isZoomedIn) n.controller.reset();
            },
            child: PhotoView.customChild(
              childSize: const Size(200, 100),
              controller: controller,
              child: child,
            ),
          ),
        ),
      );
      await tester.pump();
      log.clear();
      controller.jumpTo(scale: 3);
      expect(controller.value?.scale, 2);
      expect(log, ['state initial', 'scale 2.0']);
    });

    testWidgets('are both told about a movement that nobody changes',
        (tester) async {
      final controller = PhotoViewController();
      addTearDown(controller.dispose);
      await pumpOnScreen(
        tester,
        PhotoViewCallbacks(
          onScaleStateChanged: (_) => log.add('outer'),
          child: PhotoViewCallbacks(
            onScaleStateChanged: (_) => log.add('inner'),
            child: PhotoView.customChild(
              childSize: const Size(200, 100),
              controller: controller,
              child: child,
            ),
          ),
        ),
      );
      controller.jumpTo(scale: 3);
      expect(log, ['inner', 'outer']);
    });
  });

  testWidgets('a tap that ends while building waits for the end of the frame',
      (tester) async {
    final image = await createImage(tester);
    ImageProvider current = TestImageProvider.loaded(image);
    late StateSetter rebuild;
    var taps = 0;
    await pumpOnScreen(
      tester,
      StatefulBuilder(
        builder: (context, setState) {
          rebuild = setState;
          return PhotoViewCallbacks(
            onTapUp: (_) => setState(() => taps++),
            child: PhotoView(image: current),
          );
        },
      ),
    );
    await tester.pump();
    await tester.tapAt(center);
    // For example, a slide show goes to its next image while the tap still
    // waits for a second one.
    await tester.pump(const Duration(milliseconds: 50));
    rebuild(() => current = TestImageProvider());
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(taps, 1);
    await tester.pump(const Duration(seconds: 1));
    expect(taps, 1);
  });

  testWidgets(
      'an outer PhotoViewCallbacks hears where an inner one moved the photo',
      (tester) async {
    final controller = PhotoViewController();
    addTearDown(controller.dispose);
    final log = <(PhotoViewScaleState, double)>[];
    await pumpOnScreen(
      tester,
      PhotoViewCallbacks(
        onScaleStateChanged: (notification) {
          log.add((notification.scaleState, notification.targetScale));
        },
        child: PhotoViewCallbacks(
          // For example, a page with a single zoom level.
          onScaleStateChanged: (notification) {
            if (notification.isZoomedIn && notification.targetScale != 6) {
              notification.controller.jumpTo(scale: 6);
            }
          },
          child: PhotoView.customChild(
            controller: controller,
            childSize: const Size(200, 100),
            child: child,
          ),
        ),
      ),
    );
    controller.jumpTo(scale: 3);
    expect(controller.value!.scale, 6);
    expect(log, [(PhotoViewScaleState.zoomedIn, 6.0)]);
  });

  testWidgets('an outer PhotoViewCallbacks hears each scale state once',
      (tester) async {
    final controller = PhotoViewController();
    addTearDown(controller.dispose);
    final log = <double>[];
    await pumpOnScreen(
      tester,
      PhotoViewCallbacks(
        onScaleStateChanged: (n) => log.add(n.targetScale),
        child: PhotoViewCallbacks(
          onScaleStateChanged: (notification) {
            if (notification.isZoomedIn && notification.targetScale != 6) {
              notification.controller
                ..reset()
                ..jumpTo(scale: 6);
            }
          },
          child: PhotoView.customChild(
            controller: controller,
            childSize: const Size(200, 100),
            child: child,
          ),
        ),
      ),
    );
    controller.jumpTo(scale: 3);
    expect(controller.value!.scale, 6);
    expect(log, [2.0, 6.0]);
  });

  testWidgets('the callbacks go on after the controller is disposed of',
      (tester) async {
    final controller = PhotoViewController();
    final states = <PhotoViewScaleState>[];
    var movements = 0;
    await pumpOnScreen(
      tester,
      PhotoViewCallbacks(
        onScaleStateChanged: (n) => states.add(n.scaleState),
        onTransformChanged: (_) => movements++,
        child: PhotoView.customChild(
          controller: controller,
          childSize: const Size(200, 100),
          child: child,
        ),
      ),
    );
    await tester.pump();
    movements = 0;
    controller.dispose();
    await doubleTapAt(tester, const Offset(200, 200));
    expect(childRect(tester).width, 800, reason: 'the photo still zooms');
    expect(states, [PhotoViewScaleState.covering]);
    expect(movements, greaterThan(1));
  });

  testWidgets('an outer PhotoViewCallbacks hears where an animation goes now',
      (tester) async {
    final controller = PhotoViewController();
    addTearDown(controller.dispose);
    final targets = <double>[];
    await pumpOnScreen(
      tester,
      PhotoViewCallbacks(
        onScaleStateChanged: (n) => targets.add(n.targetScale),
        child: PhotoViewCallbacks(
          onScaleStateChanged: (n) {
            if (n.targetScale == 3) n.controller.animateTo(scale: 6);
          },
          child: PhotoView.customChild(
            controller: controller,
            childSize: const Size(200, 100),
            child: child,
          ),
        ),
      ),
    );
    controller.animateTo(scale: 3).ignore();
    await tester.pumpAndSettle();
    expect(controller.value!.scale, 6);
    expect(targets, [6]);
  });
}

class _Context extends Fake implements BuildContext {}

class _LoadedLabel extends StatefulWidget {
  const _LoadedLabel({required this.image});

  final ImageProvider image;

  @override
  State<_LoadedLabel> createState() => _LoadedLabelState();
}

class _LoadedLabelState extends State<_LoadedLabel> {
  ui.Size? _size;

  @override
  Widget build(BuildContext context) {
    return PhotoViewCallbacks(
      onImageLoaded: (n) => setState(() => _size = n.imageSize),
      child: Stack(
        fit: StackFit.expand,
        children: [
          PhotoView(image: widget.image),
          Text('${_size?.width}x${_size?.height}'),
        ],
      ),
    );
  }
}

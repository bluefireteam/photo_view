import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:photo_view/photo_view.dart';

import 'helpers/pump.dart';
import 'helpers/test_image_provider.dart';

const center = Offset(200, 200);

/// On the screen of 400x400, it starts at a scale of 2, covers at 4 and has its
/// original size at 1.
const view = PhotoView.customChild(childSize: Size(200, 100), child: child);

/// Every kind of notification that there is.
const allTypes = {
  PhotoViewTapDownNotification,
  PhotoViewTapUpNotification,
  PhotoViewTapCancelNotification,
  PhotoViewDoubleTapNotification,
  PhotoViewScaleStartNotification,
  PhotoViewScaleUpdateNotification,
  PhotoViewScaleEndNotification,
  PhotoViewScaleStateNotification,
  PhotoViewTransformNotification,
  PhotoViewImageLoadedNotification,
  PhotoViewImageErrorNotification,
};

/// The same callback for everything.
PhotoViewCallbacks callAll(
  ValueChanged<PhotoViewNotification> onAny, {
  required Widget child,
}) {
  return PhotoViewCallbacks(
    onTapDown: onAny,
    onTapUp: onAny,
    onTapCancel: onAny,
    onDoubleTap: onAny,
    onScaleStart: onAny,
    onScaleUpdate: onAny,
    onScaleEnd: onAny,
    onScaleStateChanged: onAny,
    onTransformChanged: onAny,
    onImageLoaded: onAny,
    onImageError: onAny,
    child: child,
  );
}

Future<void> tap(WidgetTester tester, [Offset position = center]) async {
  await tester.tapAt(position);
  // Until then, it could be a double tap.
  await tester.pump(kDoubleTapTimeout);
}

/// Touches, waits until that counts as a tap down, and then moves away.
Future<void> touchAndMoveAway(WidgetTester tester) async {
  final finger = await tester.startGesture(center);
  await tester.pump(kPressTimeout);
  for (var i = 0; i < 10; i++) {
    await finger.moveBy(const Offset(0, 10));
    await tester.pump(const Duration(milliseconds: 16));
  }
  await finger.up();
  await tester.pumpAndSettle();
}

/// Makes a photo send every kind of notification at least once.
///
/// [build] puts it on the screen, with an image that loads and then with
/// another one that does not.
Future<void> causeEverything(
  WidgetTester tester,
  Widget Function(ImageProvider image) build,
) async {
  final image = await createImage(tester);
  await pumpOnScreen(tester, build(TestImageProvider.loaded(image)));
  await tester.pump();
  await tap(tester);
  await touchAndMoveAway(tester);
  await lift(tester, await pinch(tester, center));
  await doubleTapAt(tester, center);
  final broken = TestImageProvider();
  await pumpOnScreen(tester, build(broken));
  broken.completer.fail('broken');
  await tester.pump();
}

/// Runs [body] and returns the errors that it reported to [FlutterError].
Future<List<FlutterErrorDetails>> errorsOf(Future<void> Function() body) async {
  final errors = <FlutterErrorDetails>[];
  final onError = FlutterError.onError;
  FlutterError.onError = errors.add;
  try {
    await body();
  } finally {
    FlutterError.onError = onError;
  }
  return errors;
}

RenderBox boxOf(WidgetTester tester, Finder finder) =>
    tester.renderObject(finder);

Matcher near(Offset offset) => within<Offset>(distance: 1e-6, from: offset);

void main() {
  group('PhotoViewNotification', () {
    testWidgets('all events go to the page, then to the gallery, then on',
        (tester) async {
      final heard = <(String, PhotoViewNotification)>[];
      await causeEverything(
        tester,
        (image) => NotificationListener<PhotoViewNotification>(
          onNotification: (n) {
            heard.add(('on', n));
            return false;
          },
          child: callAll(
            (n) => heard.add(('gallery', n)),
            child: PhotoViewGallery(
              children: [
                callAll(
                  (n) => heard.add(('page', n)),
                  child: PhotoView(image: image),
                ),
              ],
            ),
          ),
        ),
      );
      expect({for (final (_, n) in heard) n.runtimeType}, allTypes);
      for (var i = 0; i < heard.length; i += 3) {
        final (_, event) = heard[i];
        expect(
          heard.sublist(i, i + 3),
          [('page', event), ('gallery', event), ('on', event)],
        );
      }
    });

    testWidgets('callbacks can close a gallery and hide an app bar',
        (tester) async {
      final image = await createImage(tester);
      final images = [
        TestImageProvider.loaded(image),
        TestImageProvider.loaded(image),
      ];
      final navigator = GlobalKey<NavigatorState>();
      var isAppBarVisible = true;
      setScreenSize(tester, const Size(400, 400));
      await tester.pumpWidget(
        MaterialApp(navigatorKey: navigator, home: const Text('home')),
      );
      navigator.currentState!.push(
        MaterialPageRoute<void>(
          builder: (context) => StatefulBuilder(
            builder: (context, setState) => Scaffold(
              extendBodyBehindAppBar: true,
              appBar: isAppBarVisible ? AppBar() : null,
              body: PhotoViewCallbacks(
                onTapUp: (notification) => Navigator.pop(context),
                onScaleStateChanged: (notification) {
                  setState(() => isAppBarVisible = !notification.isZoomedIn);
                },
                child: PhotoViewGallery(
                  children: [
                    for (final image in images) PhotoView(image: image),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(AppBar), findsOneWidget);

      await lift(tester, await pinch(tester, center));
      expect(find.byType(AppBar), findsNothing);
      await doubleTapAt(tester, center);
      expect(find.byType(AppBar), findsOneWidget);

      await tap(tester);
      await tester.pumpAndSettle();
      expect(find.byType(PhotoViewGallery), findsNothing);
      expect(find.text('home'), findsOneWidget);
    });

    testWidgets('anybody can listen to a photo that somebody else builds',
        (tester) async {
      final heard = <Type>{};
      await pumpOnScreen(
        tester,
        callAll(
          (n) => heard.add(n.runtimeType),
          child: const Scaffold(body: Center(child: _SomebodyElsesWidget())),
        ),
      );
      await tap(tester);
      await doubleTapAt(tester, center);
      expect(
        heard,
        containsAll([
          PhotoViewTapUpNotification,
          PhotoViewDoubleTapNotification,
          PhotoViewScaleStateNotification,
          PhotoViewTransformNotification,
        ]),
      );
    });

    testWidgets('other subclasses go up the tree as well', (tester) async {
      final heard = <PhotoViewNotification>[];
      await pumpOnScreen(
        tester,
        NotificationListener<_NewNotification>(
          onNotification: (n) {
            heard.add(n);
            return false;
          },
          child: callAll(
            (_) {},
            child: const PhotoViewGallery(children: [view]),
          ),
        ),
      );
      final context = tester.element(find.byType(PhotoView));
      final controller = PhotoViewController();
      addTearDown(controller.dispose);
      final event = _NewNotification(context: context, controller: controller)
        ..dispatch(context);
      expect(heard, [event]);
    });

    testWidgets('onTapDown is called when a finger touches', (tester) async {
      final downs = <PhotoViewTapDownNotification>[];
      final others = <PhotoViewNotification>[];
      await pumpOnScreen(
        tester,
        PhotoViewCallbacks(
          onTapDown: downs.add,
          onTapUp: others.add,
          onTapCancel: others.add,
          child: view,
        ),
      );
      final finger = await tester.startGesture(const Offset(300, 220));
      await tester.pump(kPressTimeout);
      expect(downs.single.details.globalPosition, const Offset(300, 220));
      expect(downs.single.localPosition, const Offset(300, 220));
      expect(downs.single.childPosition, const Offset(150, 60));
      expect(others, isEmpty, reason: 'the finger is still there');
      await finger.up();
      await tester.pump(kDoubleTapTimeout);
      expect(downs, hasLength(1));
    });

    testWidgets('onTapUp is called when it was a tap', (tester) async {
      final ups = <PhotoViewTapUpNotification>[];
      final cancels = <PhotoViewTapCancelNotification>[];
      await pumpOnScreen(
        tester,
        PhotoViewCallbacks(
          onTapUp: ups.add,
          onTapCancel: cancels.add,
          child: view,
        ),
      );
      await touchAndMoveAway(tester);
      expect(ups, isEmpty);
      cancels.clear();
      await tap(tester, const Offset(300, 220));
      expect(ups.single.details.globalPosition, const Offset(300, 220));
      expect(ups.single.localPosition, const Offset(300, 220));
      expect(ups.single.childPosition, const Offset(150, 60));
      expect(cancels, isEmpty);
    });

    testWidgets('onTapCancel is called when it was not a tap', (tester) async {
      final log = <String>[];
      await pumpOnScreen(
        tester,
        PhotoViewCallbacks(
          onTapDown: (_) => log.add('down'),
          onTapUp: (_) => log.add('up'),
          onTapCancel: (_) => log.add('cancel'),
          child: view,
        ),
      );
      await touchAndMoveAway(tester);
      expect(log, ['down', 'cancel']);
      await tap(tester);
      expect(log, ['down', 'cancel', 'down', 'up']);
    });

    testWidgets('onDoubleTap is called before the photo zooms', (tester) async {
      final events = <(PhotoViewDoubleTapNotification, Rect)>[];
      await pumpOnScreen(
        tester,
        PhotoViewCallbacks(
          onDoubleTap: (n) => events.add((n, childRect(tester))),
          child: view,
        ),
      );
      final before = childRect(tester);
      await tap(tester);
      expect(events, isEmpty, reason: 'it was only one tap');
      await doubleTapAt(tester, const Offset(300, 220));
      final (event, rect) = events.single;
      expect(rect, before);
      expect(event.metrics?.scale, 2);
      expect(event.details.globalPosition, const Offset(300, 220));
      expect(event.localPosition, const Offset(300, 220));
      expect(event.childPosition, const Offset(150, 60));
      expect(childRect(tester).width, before.width * 2);
    });

    testWidgets('onScaleStart is called for a pan, a pinch and a twist',
        (tester) async {
      final starts = <PhotoViewScaleStartNotification>[];
      await pumpOnScreen(
        tester,
        PhotoViewCallbacks(
          onScaleStart: starts.add,
          child: const PhotoView.customChild(
            rotateEnabled: true,
            childSize: Size(200, 100),
            child: child,
          ),
        ),
      );
      final pan = await tester.startGesture(center);
      expect(starts, isEmpty, reason: 'it could still be a tap');
      await pan.moveBy(const Offset(0, 50));
      expect(starts.single.details.pointerCount, 1);
      await lift(tester, [pan]);

      starts.clear();
      await lift(tester, await pinch(tester, center));
      expect(starts.single.details.pointerCount, 2);
      expect(starts.single.details.focalPoint.dy, center.dy);

      starts.clear();
      Offset arm(double angle) => Offset.fromDirection(angle, 60);
      final a = await tester.startGesture(center + arm(0), pointer: 1);
      final b = await tester.startGesture(center - arm(0), pointer: 2);
      for (var angle = 0.1; angle < 0.6; angle += 0.1) {
        await a.moveTo(center + arm(angle));
        await b.moveTo(center - arm(angle));
      }
      expect(starts.single.details.pointerCount, 2);
      await lift(tester, [a, b]);
    });

    testWidgets('onScaleUpdate is called when the fingers move',
        (tester) async {
      final updates = <PhotoViewScaleUpdateNotification>[];
      await pumpOnScreen(
        tester,
        PhotoViewCallbacks(onScaleUpdate: updates.add, child: view),
      );
      final fingers = await pinch(tester, center, from: 100, to: 200);
      expect(updates.last.details.scale, moreOrLessEquals(2, epsilon: 0.1));
      expect(updates.last.details.focalPoint, near(center));
      expect(updates.last.metrics.scale, updates.last.details.scale * 2);
      final count = updates.length;
      await tester.pump(const Duration(seconds: 1));
      expect(updates, hasLength(count), reason: 'the fingers are still');
      await lift(tester, fingers);
    });

    testWidgets('onScaleEnd is called when the fingers leave', (tester) async {
      final ends = <PhotoViewScaleEndNotification>[];
      await pumpOnScreen(
        tester,
        PhotoViewCallbacks(onScaleEnd: ends.add, child: view),
      );
      final fingers = await pinch(tester, center);
      await tester.pump(const Duration(seconds: 1));
      expect(ends, isEmpty, reason: 'the fingers are still there');
      await lift(tester, fingers);
      expect(ends, hasLength(1));

      ends.clear();
      await tester.flingFrom(center, const Offset(0, 100), 1000);
      expect(ends.single.details.velocity.pixelsPerSecond.dy, greaterThan(500));
      await tester.pumpAndSettle();
    });

    testWidgets('onTransformChanged is called whatever moves the photo',
        (tester) async {
      final controller = PhotoViewController();
      addTearDown(controller.dispose);
      final transforms = <PhotoViewTransformNotification>[];
      final widget = PhotoViewCallbacks(
        onTransformChanged: transforms.add,
        child: PhotoView.customChild(
          childSize: const Size(200, 100),
          controller: controller,
          child: child,
        ),
      );
      await pumpOnScreen(tester, widget);
      expect(transforms.single.metrics.scale, 2, reason: 'it appears');

      Future<void> expectMoves(
        String cause,
        Future<void> Function() body,
      ) async {
        transforms.clear();
        await body();
        expect(transforms, isNotEmpty, reason: cause);
        expect(transforms.last.metrics, controller.value, reason: cause);
      }

      await expectMoves(
        'a controller',
        () async => controller.jumpTo(scale: 5),
      );
      await expectMoves('a finger', () async {
        final finger = await tester.startGesture(center);
        await finger.moveBy(const Offset(50, 0));
        await finger.moveBy(const Offset(50, 0));
        await tester.pump(const Duration(seconds: 1));
        await lift(tester, [finger]);
      });
      await expectMoves('an animation', () async {
        controller.animateToScaleState(PhotoViewScaleState.initial);
        await tester.pumpAndSettle(const Duration(milliseconds: 16));
        expect(transforms.length, greaterThan(10), reason: 'at every step');
      });
      await expectMoves('another size of the view', () {
        return pumpOnScreen(tester, widget, screen: const Size(300, 300));
      });
    });

    testWidgets('all events have the context of the PhotoView', (tester) async {
      final contexts = <Type, BuildContext>{};
      await causeEverything(
        tester,
        (image) => callAll(
          (n) => contexts[n.runtimeType] = n.context,
          child: PhotoView(image: image),
        ),
      );
      expect(contexts.keys.toSet(), allTypes);
      final context = tester.element(find.byType(PhotoView));
      expect(contexts.values, everyElement(same(context)));
    });

    testWidgets('all events have the controller of the app', (tester) async {
      final controller = PhotoViewController();
      addTearDown(controller.dispose);
      final controllers = <Type, PhotoViewController>{};
      await causeEverything(
        tester,
        (image) => callAll(
          (n) => controllers[n.runtimeType] = n.controller,
          child: PhotoView(image: image, controller: controller),
        ),
      );
      expect(controllers.keys.toSet(), allTypes);
      expect(controllers.values, everyElement(same(controller)));
    });

    testWidgets('all events have a controller, also if nobody created one',
        (tester) async {
      final controllers = <Type, PhotoViewController>{};
      await causeEverything(
        tester,
        (image) => callAll(
          (n) => controllers[n.runtimeType] = n.controller,
          child: PhotoView(image: image),
        ),
      );
      expect(controllers.keys.toSet(), allTypes);
      expect(controllers.values.toSet(), hasLength(1));

      // It is the one that moves the photo.
      await pumpOnScreen(
        tester,
        PhotoViewCallbacks(
          onTapUp: (n) => n.controller.jumpTo(scale: 3),
          child: view,
        ),
      );
      await tap(tester);
      await tester.pump();
      expect(childRect(tester).width, 600);
    });

    testWidgets('all events tell how the photo is shown', (tester) async {
      final events = <(Type, PhotoViewMetrics?, PhotoViewMetrics?)>[];
      await causeEverything(
        tester,
        (image) => callAll(
          (n) => events.add((n.runtimeType, n.metrics, n.controller.value)),
          child: PhotoView(image: image),
        ),
      );
      expect({for (final (type, _, _) in events) type}, allTypes);
      for (final (type, metrics, now) in events) {
        if (type == PhotoViewImageErrorNotification) {
          expect(metrics, isNull, reason: 'there is no photo to show');
        } else {
          expect(metrics, isNotNull, reason: '$type');
          expect(metrics, now, reason: '$type');
        }
      }
    });

    testWidgets('all events have the same page at any level', (tester) async {
      final pages = PageController(initialPage: 1);
      addTearDown(pages.dispose);
      final inside = <Type, int?>{};
      final around = <Type, int?>{};
      await causeEverything(
        tester,
        (image) => callAll(
          (n) => around[n.runtimeType] = n.pageIndex,
          child: PhotoViewGallery(
            controller: pages,
            children: [
              const SizedBox(),
              callAll(
                (n) => inside[n.runtimeType] = n.pageIndex,
                child: PhotoView(image: image),
              ),
            ],
          ),
        ),
      );
      expect(inside, {for (final type in allTypes) type: 1});
      expect(around, inside);
    });

    testWidgets('a double tap can zoom at the finger', (tester) async {
      final image = await createImage(tester, width: 200, height: 100);
      final provider = TestImageProvider();
      await pumpOnScreen(
        tester,
        PhotoViewCallbacks(
          onDoubleTap: (notification) {
            final metrics = notification.metrics;
            if (metrics == null) return; // Still loading.
            notification.controller.animateTo(
              scale: metrics.initialScale * 3,
              focalPoint: notification.localPosition,
            );
          },
          child: PhotoView(image: provider),
        ),
      );
      const finger = Offset(300, 220);
      await tester.tapAt(finger);
      await tester.pump(kDoubleTapMinTime);
      await tester.tapAt(finger);
      await tester.pump(kDoubleTapTimeout);
      expect(tester.takeException(), isNull);

      provider.completer.emitFrame(image);
      await tester.pump();
      final photo = find.byType(RawImage);
      expect(tester.getRect(photo).width, 400);
      final pixel = boxOf(tester, photo).globalToLocal(finger);
      await doubleTapAt(tester, finger);
      expect(tester.getRect(photo).width, 1200);
      expect(boxOf(tester, photo).globalToLocal(finger), near(pixel));
    });

    testWidgets('a scale of 3 is three logical pixels for each pixel',
        (tester) async {
      final image = await createImage(tester, width: 4000, height: 10);
      final controller = PhotoViewController();
      addTearDown(controller.dispose);
      await pumpOnScreen(
        tester,
        PhotoView(
          image: TestImageProvider.loaded(image),
          controller: controller,
        ),
      );
      expect(tester.getRect(find.byType(RawImage)).width, 400);
      controller.jumpTo(scale: 3);
      await tester.pump();
      final width = tester.getRect(find.byType(RawImage)).width;
      expect(width, 4000 * 3);
    });

    testWidgets('only taps and double taps have a position', (tester) async {
      final events = <PhotoViewNotification>[];
      await causeEverything(
        tester,
        (image) => callAll(events.add, child: PhotoView(image: image)),
      );
      expect({for (final event in events) event.runtimeType}, allTypes);
      expect(
        {
          for (final event in events)
            if (event is PhotoViewPointerNotification) event.runtimeType,
        },
        {
          PhotoViewTapDownNotification,
          PhotoViewTapUpNotification,
          PhotoViewDoubleTapNotification,
        },
      );
    });

    testWidgets('a position is on the screen, in the view and on the photo',
        (tester) async {
      final events = <PhotoViewPointerNotification>[];
      await pumpOnScreen(
        tester,
        // Here, the screen, the view and the photo have different coordinates.
        Padding(
          padding: const EdgeInsets.only(left: 100, top: 40),
          child: Transform.scale(
            scale: 0.5,
            child: PhotoViewCallbacks(
              onTapDown: events.add,
              onTapUp: events.add,
              onDoubleTap: events.add,
              child: view,
            ),
          ),
        ),
      );
      const finger = Offset(260, 230);
      final inView =
          boxOf(tester, find.byType(PhotoView)).globalToLocal(finger);
      final onPhoto = boxOf(tester, find.byKey(childKey)).globalToLocal(finger);
      expect(inView, isNot(finger));
      expect(onPhoto, isNot(inView));
      await tap(tester, finger);
      await doubleTapAt(tester, finger);
      expect(
        {for (final event in events) event.runtimeType},
        hasLength(3),
      );
      for (final event in events) {
        expect(event.globalPosition, finger);
        expect(event.localPosition, near(inView));
        expect(event.childPosition, near(onPhoto));
      }
    });

    testWidgets('childPosition follows zoom, position, turn and alignment',
        (tester) async {
      final points = <Offset?>[];
      Future<void> check({
        double scale = 2,
        Offset position = Offset.zero,
        double rotation = 0,
        Alignment alignment = Alignment.center,
      }) async {
        final controller = PhotoViewController();
        addTearDown(controller.dispose);
        await pumpOnScreen(
          tester,
          PhotoViewCallbacks(
            onTapUp: (n) => points.add(n.childPosition),
            child: PhotoView.customChild(
              controller: controller,
              alignment: alignment,
              childSize: const Size(200, 100),
              child: child,
            ),
          ),
        );
        controller.jumpTo(
          scale: scale,
          position: position,
          rotation: rotation,
        );
        await tester.pump();
        const finger = Offset(190, 170);
        await tap(tester, finger);
        final box = boxOf(tester, find.byKey(childKey));
        expect(points.last, near(box.globalToLocal(finger)));
      }

      await check();
      await check(scale: 6);
      await check(scale: 6, position: const Offset(80, -50));
      await check(rotation: math.pi / 5);
      await check(alignment: Alignment.topLeft);
      await check(
        scale: 5,
        position: const Offset(-30, 20),
        rotation: 0.3,
        alignment: Alignment.bottomRight,
      );
      expect(points.toSet(), hasLength(6), reason: 'each of them matters');
    });

    testWidgets('childPosition is the pixel of the image that was touched',
        (tester) async {
      final image = await createImage(tester, width: 40, height: 20);
      final points = <Offset?>[];
      await pumpOnScreen(
        tester,
        PhotoViewCallbacks(
          onTapUp: (n) => points.add(n.childPosition),
          child: PhotoView(image: TestImageProvider.loaded(image)),
        ),
      );
      await tester.pump();
      // Every pixel takes 10x10, and the first one is at (0, 100).
      await tap(tester, const Offset(305, 125));
      expect(points, [const Offset(30.5, 2.5)]);
      await tap(tester, const Offset(305, 95));
      expect(points.last, isNull, reason: 'next to the image');
    });

    testWidgets('in an asset of a 3.0x folder, one unit is three pixels',
        (tester) async {
      final bundle = _DenseBundle(await _encode(tester, 300, 150));
      final units = <Offset?>[];
      const photo = AssetImage('photo.png');
      setScreenSize(tester, const Size(1200, 1200));
      tester.view.devicePixelRatio = 3;
      Widget build(Widget child) => MaterialApp(
            home: DefaultAssetBundle(bundle: bundle, child: child),
          );
      addTearDown(imageCache.clear);
      await tester.pumpWidget(build(const SizedBox()));
      await tester.runAsync(
        () => precacheImage(photo, tester.element(find.byType(SizedBox))),
      );
      await tester.pumpWidget(
        build(const Center(child: Image(image: photo))),
      );
      final sizeOfImage = tester.getSize(find.byType(Image));
      expect(sizeOfImage, const Size(100, 50));

      PhotoViewMetrics? metrics;
      await tester.pumpWidget(
        build(
          PhotoViewCallbacks(
            onTapUp: (n) {
              metrics = n.metrics;
              units.add(n.childPosition);
            },
            child: const PhotoView(image: photo),
          ),
        ),
      );
      await tester.pump();
      // The image is 400 wide, so it starts at 100 from the top.
      await tap(tester, const Offset(300, 200));
      expect(metrics?.childSize, sizeOfImage);
      expect(units.single, const Offset(75, 25), reason: 'pixel (225, 75)');
    });

    testWidgets('a NotificationListener works for every type', (tester) async {
      final heard = <Type, List<PhotoViewNotification>>{};
      final all = <PhotoViewNotification>[];
      Widget listenTo<T extends PhotoViewNotification>(Widget child) {
        return NotificationListener<T>(
          onNotification: (n) {
            (heard[T] ??= []).add(n);
            return false;
          },
          child: child,
        );
      }

      await causeEverything(tester, (image) {
        var widget = callAll(all.add, child: PhotoView(image: image)) as Widget;
        for (final listen in [
          listenTo<PhotoViewTapDownNotification>,
          listenTo<PhotoViewTapUpNotification>,
          listenTo<PhotoViewTapCancelNotification>,
          listenTo<PhotoViewDoubleTapNotification>,
          listenTo<PhotoViewScaleStartNotification>,
          listenTo<PhotoViewScaleUpdateNotification>,
          listenTo<PhotoViewScaleEndNotification>,
          listenTo<PhotoViewScaleStateNotification>,
          listenTo<PhotoViewTransformNotification>,
          listenTo<PhotoViewImageLoadedNotification>,
          listenTo<PhotoViewImageErrorNotification>,
          listenTo<PhotoViewPointerNotification>,
          listenTo<PhotoViewNotification>,
        ]) {
          widget = listen(widget);
        }
        return widget;
      });
      for (final type in allTypes) {
        expect(heard[type], all.where((n) => n.runtimeType == type));
        expect(heard[type], isNotEmpty);
      }
      // The parent types get several of them.
      expect(
        heard[PhotoViewPointerNotification],
        all.whereType<PhotoViewPointerNotification>(),
      );
      expect(heard[PhotoViewNotification], all);
    });

    testWidgets('a NotificationListener can stop an event', (tester) async {
      final heard = <PhotoViewScaleState>[];
      var stops = false;
      await pumpOnScreen(
        tester,
        PhotoViewCallbacks(
          onScaleStateChanged: (n) => heard.add(n.scaleState),
          child: NotificationListener<PhotoViewScaleStateNotification>(
            onNotification: (_) => stops,
            child: view,
          ),
        ),
      );
      await doubleTapAt(tester, center);
      expect(heard, [PhotoViewScaleState.covering]);
      stops = true;
      await doubleTapAt(tester, center);
      expect(heard, [PhotoViewScaleState.covering]);
    });

    testWidgets('a listener knows the page of each change of the scale state',
        (tester) async {
      final log = <(String, PhotoViewScaleState)>[];
      final pages = PageController();
      addTearDown(pages.dispose);
      final gallery = PhotoViewGallery(
        controller: pages,
        children: const [view, view],
      );
      await pumpOnScreen(
        tester,
        NotificationListener<PhotoViewScaleStateNotification>(
          onNotification: (notification) {
            log.add(
              ('photo ${notification.pageIndex}', notification.scaleState),
            );
            return false;
          },
          child: gallery,
        ),
      );
      await doubleTapAt(tester, center);
      await doubleTapAt(tester, center);
      pages.jumpToPage(1);
      await tester.pumpAndSettle();
      await doubleTapAt(tester, center);
      expect(log, [
        ('photo 0', PhotoViewScaleState.covering),
        ('photo 0', PhotoViewScaleState.originalSize),
        ('photo 1', PhotoViewScaleState.covering),
      ]);
    });

    testWidgets('without PhotoViewCallbacks, an outer detector gets the taps',
        (tester) async {
      var taps = 0;
      await pumpOnScreen(
        tester,
        GestureDetector(onTap: () => taps++, child: view),
      );
      await tap(tester);
      expect(taps, 1);
    });

    testWidgets('taps are only taken while somebody asks for them',
        (tester) async {
      final log = <String>[];
      Future<void> tapWith(ValueChanged<PhotoViewTapUpNotification>? callback) {
        return pumpOnScreen(
          tester,
          GestureDetector(
            onTap: () => log.add('outer'),
            child: PhotoViewCallbacks(onTapUp: callback, child: view),
          ),
        ).then((_) => tap(tester));
      }

      await tapWith(null);
      await tapWith((_) => log.add('photo'));
      await tapWith(null);
      expect(log, ['outer', 'photo', 'outer']);
    });

    testWidgets('each callback for taps is enough to ask for them',
        (tester) async {
      var outerTaps = 0;
      final heard = <Type>[];
      for (final callbacks in [
        PhotoViewCallbacks(
          onTapDown: (n) => heard.add(n.runtimeType),
          child: view,
        ),
        PhotoViewCallbacks(
          onTapUp: (n) => heard.add(n.runtimeType),
          child: view,
        ),
        PhotoViewCallbacks(
          onTapCancel: (n) => heard.add(n.runtimeType),
          child: view,
        ),
      ]) {
        await pumpOnScreen(
          tester,
          GestureDetector(onTap: () => outerTaps++, child: callbacks),
        );
        await tap(tester);
        await touchAndMoveAway(tester);
      }
      expect(outerTaps, 0);
      expect(heard, [
        PhotoViewTapDownNotification,
        PhotoViewTapDownNotification,
        PhotoViewTapUpNotification,
        PhotoViewTapCancelNotification,
      ]);
    });

    testWidgets('no other callback takes the taps from an outer detector',
        (tester) async {
      var taps = 0;
      final others = [
        PhotoViewCallbacks(onDoubleTap: (_) {}, child: view),
        PhotoViewCallbacks(onScaleStart: (_) {}, child: view),
        PhotoViewCallbacks(onScaleUpdate: (_) {}, child: view),
        PhotoViewCallbacks(onScaleEnd: (_) {}, child: view),
        PhotoViewCallbacks(onScaleStateChanged: (_) {}, child: view),
        PhotoViewCallbacks(onTransformChanged: (_) {}, child: view),
        PhotoViewCallbacks(onImageLoaded: (_) {}, child: view),
        PhotoViewCallbacks(onImageError: (_) {}, child: view),
      ];
      for (final (index, callbacks) in others.indexed) {
        await pumpOnScreen(
          tester,
          GestureDetector(onTap: () => taps++, child: callbacks),
        );
        await tap(tester);
        expect(taps, index + 1);
      }
    });

    testWidgets('a NotificationListener hears the taps that others ask for',
        (tester) async {
      final log = <String>[];
      Widget listen(String name, Widget child) {
        return NotificationListener<PhotoViewTapUpNotification>(
          onNotification: (_) {
            log.add(name);
            return false;
          },
          child: child,
        );
      }

      Widget build({required bool asks}) => listen(
            'above',
            PhotoViewCallbacks(
              onTapUp: asks ? (_) => log.add('callback') : null,
              child: listen('below', view),
            ),
          );
      await pumpOnScreen(tester, build(asks: false));
      await tap(tester);
      expect(log, isEmpty);
      await pumpOnScreen(tester, build(asks: true));
      await tap(tester);
      expect(log, ['below', 'callback', 'above']);
    });

    testWidgets('the order is controller, gesture, scale state, transform',
        (tester) async {
      final controller = PhotoViewController();
      addTearDown(controller.dispose);
      final log = <String>[];
      await pumpOnScreen(
        tester,
        PhotoViewCallbacks(
          onScaleUpdate: (_) => log.add('gesture'),
          onScaleStateChanged: (_) => log.add('scale state'),
          onTransformChanged: (_) => log.add('transform'),
          child: PhotoView.customChild(
            childSize: const Size(200, 100),
            controller: controller,
            child: child,
          ),
        ),
      );
      controller.addListener(() => log.add('controller'));

      log.clear();
      await lift(tester, await pinch(tester, center));
      expect(
        log.take(4),
        ['controller', 'gesture', 'scale state', 'transform'],
      );
      final rest = log.skip(4).toList();
      expect(rest, isNotEmpty);
      for (var i = 0; i < rest.length; i += 3) {
        // The scale state does not change again.
        expect(
          rest.sublist(i, i + 3),
          ['controller', 'gesture', 'transform'],
        );
      }

      // Without a gesture, the rest has the same order.
      log.clear();
      controller.jumpTo(scale: 1);
      expect(log, ['controller', 'scale state', 'transform']);
      log.clear();
      controller.animateToScaleState(PhotoViewScaleState.initial);
      expect(log, ['controller', 'scale state', 'transform']);
      await tester.pumpAndSettle();
      log.clear();
      tester.view.physicalSize = const Size(300, 300);
      await tester.pump();
      expect(log, ['controller', 'transform']);
    });

    testWidgets('onScaleEnd is called before the photo goes back',
        (tester) async {
      final controller = PhotoViewController();
      addTearDown(controller.dispose);
      final log = <String>[];
      await pumpOnScreen(
        tester,
        PhotoViewCallbacks(
          onScaleEnd: (_) => log.add('gesture'),
          onTransformChanged: (_) => log.add('transform'),
          child: PhotoView.customChild(
            childSize: const Size(200, 100),
            controller: controller,
            maxScale: const PhotoViewScale.absolute(3),
            child: child,
          ),
        ),
      );
      controller.addListener(() => log.add('controller'));
      final fingers = await pinch(tester, center, to: 300);
      log.clear();
      await lift(tester, fingers);
      expect(log.take(3), ['gesture', 'controller', 'transform']);
      expect(controller.value?.scale, 3);
    });

    testWidgets('onScaleEnd is called before a fling', (tester) async {
      final log = <String>[];
      await pumpOnScreen(
        tester,
        PhotoViewCallbacks(
          onScaleEnd: (_) => log.add('gesture'),
          onTransformChanged: (_) => log.add('transform'),
          child: const PhotoView.customChild(
            childSize: Size(200, 100),
            initialScale: PhotoViewScale.absolute(8),
            child: child,
          ),
        ),
      );
      final finger = await tester.startGesture(center);
      for (var i = 1; i <= 10; i++) {
        await finger.moveBy(
          const Offset(6, 0),
          timeStamp: Duration(milliseconds: 8 * i),
        );
      }
      log.clear();
      await finger.up(timeStamp: const Duration(milliseconds: 81));
      await tester.pumpAndSettle();
      expect(log.first, 'gesture');
      expect(log.skip(1), isNotEmpty);
      expect(log.skip(1), everyElement('transform'));
    });

    testWidgets('gestures, animations and controllers are told right away',
        (tester) async {
      final controller = PhotoViewController();
      addTearDown(controller.dispose);
      final events = <(PhotoViewMetrics, SchedulerPhase)>[];
      await pumpOnScreen(
        tester,
        PhotoViewCallbacks(
          onTransformChanged: (n) => events.add(
            (n.metrics, SchedulerBinding.instance.schedulerPhase),
          ),
          child: PhotoView.customChild(
            childSize: const Size(200, 100),
            controller: controller,
            child: child,
          ),
        ),
      );
      events.clear();
      controller.jumpTo(scale: 5);
      expect(events.single.$1.scale, 5, reason: 'without any frame');

      events.clear();
      final finger = await tester.startGesture(center);
      await finger.moveBy(const Offset(50, 0));
      await finger.moveBy(const Offset(50, 0));
      expect(events, isNotEmpty, reason: 'without any frame');
      await tester.pump(const Duration(seconds: 1));
      await lift(tester, [finger]);

      controller.animateTo(scale: 2);
      await tester.pump();
      events.clear();
      await tester.pump(const Duration(milliseconds: 100));
      final (_, phase) = events.single;
      expect(
        phase,
        SchedulerPhase.transientCallbacks,
        reason: 'a step of the animation is told at the start of the frame',
      );
      await tester.pumpAndSettle();
    });

    testWidgets('the layout and the image are told after the frame',
        (tester) async {
      final image = await createImage(tester);
      final events = <(Type, SchedulerPhase)>[];
      Widget build(ImageProvider provider) => PhotoViewCallbacks(
            onTransformChanged: (n) => events.add(
              (n.runtimeType, SchedulerBinding.instance.schedulerPhase),
            ),
            onImageLoaded: (n) => events.add(
              (n.runtimeType, SchedulerBinding.instance.schedulerPhase),
            ),
            onImageError: (n) => events.add(
              (n.runtimeType, SchedulerBinding.instance.schedulerPhase),
            ),
            child: PhotoView(image: provider),
          );
      const after = SchedulerPhase.postFrameCallbacks;

      final slow = TestImageProvider();
      await pumpOnScreen(tester, build(slow));
      slow.completer.emitFrame(image);
      expect(events, isEmpty, reason: 'there was no frame yet');
      await tester.pump();
      expect(events, const [
        (PhotoViewImageLoadedNotification, after),
        (PhotoViewTransformNotification, after),
      ]);

      events.clear();
      await pumpOnScreen(tester, build(slow), screen: const Size(800, 300));
      expect(events, const [(PhotoViewTransformNotification, after)]);

      events.clear();
      final broken = TestImageProvider();
      await pumpOnScreen(tester, build(broken));
      broken.completer.fail('broken');
      expect(events, isEmpty, reason: 'there was no frame yet');
      await tester.pump();
      expect(events, const [(PhotoViewImageErrorNotification, after)]);
    });

    testWidgets('setState is safe in all of the callbacks', (tester) async {
      final heard = <Type>{};
      late StateSetter rebuild;
      Widget build(ImageProvider image) => StatefulBuilder(
            builder: (context, setState) {
              rebuild = setState;
              return callAll(
                (n) => setState(() => heard.add(n.runtimeType)),
                child: PhotoView(image: image),
              );
            },
          );
      final errors = await errorsOf(() async {
        await causeEverything(tester, build);
        // An image that is ready, a rotated phone, and a move during a build.
        final image = await createImage(tester);
        final ready = TestImageProvider.loaded(image);
        final controller = PhotoViewController();
        addTearDown(controller.dispose);
        await pumpOnScreen(tester, build(ready), screen: const Size(300, 800));
        await pumpOnScreen(tester, build(ready), screen: const Size(800, 300));
        await pumpOnScreen(
          tester,
          StatefulBuilder(
            builder: (context, setState) {
              rebuild = setState;
              return callAll(
                (n) => setState(() => heard.add(n.runtimeType)),
                child: Builder(
                  builder: (context) {
                    controller.jumpTo(scale: heard.length.toDouble());
                    return PhotoView(image: ready, controller: controller);
                  },
                ),
              );
            },
          ),
        );
        rebuild(() {});
        await tester.pumpAndSettle();
      });
      expect(heard, allTypes);
      expect([for (final error in errors) error.exception], isEmpty);
    });

    testWidgets(
        'a callback that moves the photo replaces the zoom of the double tap',
        (tester) async {
      final states = <PhotoViewScaleState>[];
      final scales = <double>[];
      await pumpOnScreen(
        tester,
        PhotoViewCallbacks(
          onDoubleTap: (n) => n.controller.animateTo(scale: 5),
          onScaleStateChanged: (n) => states.add(n.scaleState),
          onTransformChanged: (n) => scales.add(n.metrics.scale),
          child: view,
        ),
      );
      final widget = tester.widget<PhotoView>(find.byType(PhotoView));
      expect(widget.doubleTapEnabled, isTrue);
      await doubleTapAt(tester, center);
      expect(childRect(tester).width, 200 * 5);
      expect(states, [PhotoViewScaleState.zoomedIn]);
      expect(scales, [...scales]..sort(), reason: 'straight to it');
    });

    testWidgets(
        'a callback that keeps the photo where it is stops the double tap',
        (tester) async {
      await pumpOnScreen(
        tester,
        PhotoViewCallbacks(
          // Looks at the photo, but does not decide anything.
          onDoubleTap: (n) => n.controller.value,
          child: view,
        ),
      );
      await doubleTapAt(tester, center);
      expect(childRect(tester).width, 800);

      await pumpOnScreen(
        tester,
        PhotoViewCallbacks(
          onDoubleTap: (n) => n.controller.jumpTo(scale: n.metrics!.scale),
          child: view,
        ),
      );
      await doubleTapAt(tester, center);
      expect(childRect(tester).width, 800);
    });

    testWidgets('a double tap still zooms if onDoubleTap throws',
        (tester) async {
      final error = StateError('a broken callback');
      final heard = <Type>{};
      await pumpOnScreen(
        tester,
        PhotoViewCallbacks(
          onDoubleTap: (_) => throw error,
          onScaleStateChanged: (n) => heard.add(n.runtimeType),
          onTransformChanged: (n) => heard.add(n.runtimeType),
          child: view,
        ),
      );
      heard.clear();
      final photoErrors = await errorsOf(() => doubleTapAt(tester, center));
      expect(childRect(tester).width, 800);
      expect(heard, {
        PhotoViewScaleStateNotification,
        PhotoViewTransformNotification,
      });

      // It is told in the same way as an error in a listener.
      final notifier = ValueNotifier(0)..addListener(() => throw error);
      addTearDown(notifier.dispose);
      final listenerErrors = await errorsOf(() async => notifier.value++);
      expect(photoErrors.single.exception, same(error));
      expect(photoErrors.single.stack, isNotNull);
      expect(photoErrors.single.exception, listenerErrors.single.exception);
      expect(photoErrors.single.silent, listenerErrors.single.silent);
    });

    testWidgets('whatever callback throws, the photo and the other ones go on',
        (tester) async {
      // What a photo does when all is well.
      final expected = <Type>[];
      await causeEverything(
        tester,
        (image) => callAll(
          (n) => expected.add(n.runtimeType),
          child: PhotoView(key: const ValueKey(1), image: image),
        ),
      );
      final heard = <Type>[];
      final errors = await errorsOf(
        () => causeEverything(
          tester,
          (image) => callAll(
            (n) {
              heard.add(n.runtimeType);
              throw StateError('$n');
            },
            child: PhotoView(key: const ValueKey(2), image: image),
          ),
        ),
      );
      expect(heard.toSet(), allTypes);
      expect(heard, expected);
      expect(errors, hasLength(heard.length));
      expect(
        [for (final error in errors) error.exception],
        everyElement(isStateError),
      );
    });
  });

  testWidgets(
      'onScaleStart is called before the other callbacks when a finger stops '
      'a double tap on its way', (tester) async {
    final log = <String>[];
    await pumpOnScreen(
      tester,
      PhotoViewCallbacks(
        onScaleStart: (_) => log.add('gesture'),
        onScaleUpdate: (_) => log.add('gesture'),
        onScaleStateChanged: (n) => log.add('scale state'),
        onTransformChanged: (_) => log.add('transform'),
        child: const PhotoView.customChild(
          childSize: Size(200, 100),
          child: child,
        ),
      ),
    );
    const center = Offset(200, 200);
    await tester.tapAt(center);
    await tester.pump(const Duration(milliseconds: 60));
    await tester.tapAt(center);
    await tester.pump(const Duration(milliseconds: 16));
    await tester.pump(const Duration(milliseconds: 100));

    log.clear();
    final finger = await tester.startGesture(center);
    await finger.moveBy(const Offset(30, 0));
    await finger.moveBy(const Offset(10, 0));
    expect(log, contains('scale state'), reason: 'it stopped on its way');
    expect(log.first, 'gesture');
    await lift(tester, [finger]);
  });
}

/// Has a photo, and no way to tell what happens to it.
class _SomebodyElsesWidget extends StatelessWidget {
  const _SomebodyElsesWidget();

  @override
  Widget build(BuildContext context) => const Card(child: view);
}

class _NewNotification extends PhotoViewNotification {
  const _NewNotification({required super.context, required super.controller});
}

Future<ByteData> _encode(WidgetTester tester, int width, int height) async {
  final image = await createImage(tester, width: width, height: height);
  final data = await tester.runAsync(
    () => image.toByteData(format: ui.ImageByteFormat.png),
  );
  return data!;
}

/// Only has a version of its photo for a density of 3.
class _DenseBundle extends CachingAssetBundle {
  _DenseBundle(this.photo);

  final ByteData photo;

  @override
  Future<ByteData> load(String key) async {
    final manifest = const StandardMessageCodec().encodeMessage({
      'photo.png': [
        {'asset': '3.0x/photo.png', 'dpr': 3.0},
      ],
    })!;
    return switch (key) {
      'AssetManifest.bin' => manifest,
      'AssetManifest.bin.json' => ByteData.sublistView(
          utf8.encode(
            json.encode(base64.encode(Uint8List.sublistView(manifest))),
          ),
        ),
      '3.0x/photo.png' => photo,
      _ => throw FlutterError('There is no $key.'),
    };
  }
}

// The behaviour that apps rely on. If a test here fails, the change that broke
// it is a breaking change.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:photo_view/photo_view.dart';

import 'helpers/pump.dart';
import 'helpers/test_image_provider.dart';

const center = Offset(200, 200);

void main() {
  group('scale boundaries', () {
    Future<double?> initialScaleOf(
      WidgetTester tester, {
      PhotoViewScale initialScale = const PhotoViewScale.contained(),
      PhotoViewScale minScale = const PhotoViewScale.absolute(0),
    }) async {
      final controller = PhotoViewController();
      await pumpOnScreen(
        tester,
        PhotoView.customChild(
          childSize: const Size(200, 100),
          controller: controller,
          initialScale: initialScale,
          minScale: minScale,
          child: child,
        ),
      );
      return controller.value?.scale;
    }

    testWidgets('defaults to contained', (tester) async {
      expect(await initialScaleOf(tester), 2.0);
      expect(childRect(tester), const Rect.fromLTWH(0, 100, 400, 200));
    });

    testWidgets('covered fills the viewport', (tester) async {
      expect(
        await initialScaleOf(
          tester,
          initialScale: const PhotoViewScale.covered(),
        ),
        4.0,
      );
    });

    testWidgets('computed scales can be multiplied', (tester) async {
      expect(
        await initialScaleOf(
          tester,
          initialScale: const PhotoViewScale.contained(0.8),
        ),
        1.6,
      );
      expect(
        await initialScaleOf(
          tester,
          initialScale: const PhotoViewScale.covered(0.5),
        ),
        2.0,
      );
    });

    testWidgets('an absolute scale is the scale itself', (tester) async {
      expect(
        await initialScaleOf(
          tester,
          initialScale: const PhotoViewScale.absolute(1.5),
        ),
        1.5,
      );
    });

    testWidgets('the initial scale respects minScale', (tester) async {
      expect(
        await initialScaleOf(
          tester,
          initialScale: const PhotoViewScale.absolute(1),
          minScale: const PhotoViewScale.absolute(1.5),
        ),
        1.5,
      );
    });

    testWidgets('childSize defaults to the viewport', (tester) async {
      final controller = PhotoViewController();
      await pumpOnScreen(
        tester,
        PhotoView.customChild(controller: controller, child: child),
      );
      expect(controller.value?.scale, 1.0);
      expect(childRect(tester), const Rect.fromLTWH(0, 0, 400, 400));
    });

    testWidgets('recomputes the scale when the viewport changes',
        (tester) async {
      final controller = PhotoViewController();
      final view = PhotoView.customChild(
        childSize: const Size(200, 100),
        controller: controller,
        child: child,
      );
      await pumpOnScreen(tester, view);
      expect(controller.value?.scale, 2.0);

      await pumpOnScreen(tester, view, screen: const Size(800, 400));
      expect(controller.value?.scale, 4.0);
    });

    testWidgets('viewportSize replaces the viewport in the computation',
        (tester) async {
      final controller = PhotoViewController();
      await pumpOnScreen(
        tester,
        PhotoView.customChild(
          childSize: const Size(100, 100),
          viewportSize: const Size(200, 200),
          controller: controller,
          child: child,
        ),
      );
      expect(controller.value?.scale, 2.0);
    });
  });

  group('layout', () {
    testWidgets('alignment anchors the content', (tester) async {
      await pumpOnScreen(
        tester,
        const PhotoView.customChild(
          childSize: Size(100, 100),
          initialScale: PhotoViewScale.absolute(1),
          alignment: Alignment.topLeft,
          child: child,
        ),
      );
      expect(childRect(tester), const Rect.fromLTWH(0, 0, 100, 100));
    });

    testWidgets('shrinkWrap shrinks to the scaled content', (tester) async {
      await pumpOnScreen(
        tester,
        const Center(
          child: PhotoView.customChild(
            childSize: Size(100, 50),
            initialScale: PhotoViewScale.absolute(2),
            shrinkWrap: true,
            backgroundDecoration: BoxDecoration(color: Color(0xFFFF0000)),
            child: child,
          ),
        ),
      );
      final background = find.byWidgetPredicate(
        (widget) =>
            widget is DecoratedBox &&
            widget.decoration == const BoxDecoration(color: Color(0xFFFF0000)),
      );
      expect(tester.getSize(background), const Size(200, 100));
    });

    testWidgets('the background is black by default', (tester) async {
      await pumpOnScreen(tester, const PhotoView.customChild(child: child));
      expect(
        find.byWidgetPredicate(
          (widget) =>
              widget is DecoratedBox &&
              widget.decoration == const BoxDecoration(color: Colors.black),
        ),
        findsOneWidget,
      );
    });
  });

  group('double tap', () {
    testWidgets('walks initial, covering, original size', (tester) async {
      final controller = PhotoViewController();
      final states = <PhotoViewScaleState>[];
      await pumpOnScreen(
        tester,
        PhotoViewCallbacks(
          onScaleStateChanged: (n) => states.add(n.scaleState),
          child: PhotoView.customChild(
            childSize: const Size(200, 100),
            controller: controller,
            child: child,
          ),
        ),
      );

      await doubleTapAt(tester, center);
      expect(controller.value?.scale, moreOrLessEquals(4));
      await doubleTapAt(tester, center);
      expect(controller.value?.scale, moreOrLessEquals(1));
      await doubleTapAt(tester, center);
      expect(controller.value?.scale, moreOrLessEquals(2));
      expect(states, [
        PhotoViewScaleState.covering,
        PhotoViewScaleState.originalSize,
        PhotoViewScaleState.initial,
      ]);
    });

    testWidgets('skips states that would not change the scale', (tester) async {
      final controller = PhotoViewController();
      await pumpOnScreen(
        tester,
        PhotoView.customChild(
          childSize: const Size(200, 200),
          controller: controller,
          child: child,
        ),
      );
      // Contained and covering are both 2.0 here.
      await doubleTapAt(tester, center);
      expect(controller.value?.scaleState, PhotoViewScaleState.originalSize);
    });

    testWidgets('uses the given scaleStateCycle', (tester) async {
      final controller = PhotoViewController();
      await pumpOnScreen(
        tester,
        PhotoView.customChild(
          childSize: const Size(200, 100),
          controller: controller,
          scaleStateCycle: (current) => current == PhotoViewScaleState.initial
              ? PhotoViewScaleState.originalSize
              : PhotoViewScaleState.initial,
          child: child,
        ),
      );
      await doubleTapAt(tester, center);
      expect(controller.value?.scaleState, PhotoViewScaleState.originalSize);
      await doubleTapAt(tester, center);
      expect(controller.value?.scaleState, PhotoViewScaleState.initial);
    });
  });

  group('pinch', () {
    late PhotoViewController controller;

    setUp(() => controller = PhotoViewController());

    Widget view({
      PhotoViewScale minScale = const PhotoViewScale.absolute(0),
      PhotoViewScale maxScale = const PhotoViewScale.absolute(double.infinity),
      bool strictScale = false,
      bool rotateEnabled = false,
      bool gesturesEnabled = true,
      ValueChanged<PhotoViewScaleState>? onState,
      ValueChanged<PhotoViewScaleEndNotification>? onScaleEnd,
    }) {
      return PhotoViewCallbacks(
        onScaleStateChanged: (n) => onState?.call(n.scaleState),
        onScaleEnd: onScaleEnd,
        child: PhotoView.customChild(
          childSize: const Size(200, 200),
          controller: controller,
          minScale: minScale,
          maxScale: maxScale,
          strictScale: strictScale,
          rotateEnabled: rotateEnabled,
          panEnabled: gesturesEnabled,
          scaleEnabled: gesturesEnabled,
          doubleTapEnabled: gesturesEnabled,
          child: child,
        ),
      );
    }

    testWidgets('zooms in and keeps the scale', (tester) async {
      final states = <PhotoViewScaleState>[];
      await pumpOnScreen(tester, view(onState: states.add));
      await lift(tester, await pinch(tester, center));
      expect(controller.value?.scale, greaterThan(2.8));
      expect(controller.value?.scaleState, PhotoViewScaleState.zoomedIn);
      expect(states, [PhotoViewScaleState.zoomedIn]);
    });

    testWidgets('zooms out and keeps the scale', (tester) async {
      await pumpOnScreen(tester, view());
      await lift(tester, await pinch(tester, center, from: 200, to: 100));
      expect(controller.value?.scale, lessThan(1.5));
      expect(controller.value?.scaleState, PhotoViewScaleState.zoomedOut);
      expect(controller.value?.position, Offset.zero);
    });

    testWidgets('overshoots and comes back to maxScale', (tester) async {
      await pumpOnScreen(
        tester,
        view(maxScale: const PhotoViewScale.absolute(2.5)),
      );
      final fingers = await pinch(tester, center, to: 300);
      expect(controller.value?.scale, greaterThan(2.5));
      await lift(tester, fingers);
      expect(controller.value?.scale, moreOrLessEquals(2.5));
    });

    testWidgets('undershoots and comes back to minScale', (tester) async {
      await pumpOnScreen(
        tester,
        view(minScale: const PhotoViewScale.absolute(1.5)),
      );
      final fingers = await pinch(tester, center, from: 300, to: 60);
      expect(controller.value?.scale, lessThan(1.5));
      await lift(tester, fingers);
      expect(controller.value?.scale, moreOrLessEquals(1.5));
    });

    testWidgets('strictScale never leaves the boundaries', (tester) async {
      await pumpOnScreen(
        tester,
        view(
          minScale: const PhotoViewScale.absolute(1.5),
          maxScale: const PhotoViewScale.absolute(2.5),
          strictScale: true,
        ),
      );
      final scales = <double?>[];
      controller.addListener(() => scales.add(controller.value?.scale));
      await lift(tester, await pinch(tester, center, to: 300));
      await lift(tester, await pinch(tester, center, from: 300, to: 60));
      expect(scales, isNotEmpty);
      expect(scales, everyElement(inInclusiveRange(1.5, 2.5)));
    });

    testWidgets('double tap after a pinch returns to initial', (tester) async {
      await pumpOnScreen(tester, view());
      await lift(tester, await pinch(tester, center));
      await doubleTapAt(tester, center);
      expect(controller.value?.scale, moreOrLessEquals(2));
      expect(controller.value?.position, Offset.zero);
      expect(controller.value?.scaleState, PhotoViewScaleState.initial);
    });

    testWidgets('double tap brings back content that is too small to find',
        (tester) async {
      // By default there is no minScale, so two pinches are enough.
      await pumpOnScreen(tester, view());
      for (var i = 0; i < 2; i++) {
        await lift(tester, await pinch(tester, center, from: 380, to: 20));
      }
      expect(childRect(tester).width, lessThan(10));
      // Next to the content, because nobody can see where it is.
      await doubleTapAt(tester, const Offset(100, 300));
      expect(childRect(tester), const Rect.fromLTWH(0, 0, 400, 400));
      expect(controller.value?.scaleState, PhotoViewScaleState.initial);
    });

    testWidgets('every gesture can be disabled', (tester) async {
      await pumpOnScreen(tester, view(gesturesEnabled: false));
      await lift(tester, await pinch(tester, center));
      await doubleTapAt(tester, center);
      expect(controller.value?.scale, 2.0);
      expect(controller.value?.scaleState, PhotoViewScaleState.initial);
    });

    testWidgets('does not rotate unless enabled', (tester) async {
      Future<void> twist() async {
        final a = await tester.startGesture(center - const Offset(80, 0));
        final b = await tester.startGesture(center + const Offset(80, 0));
        await a.moveTo(center - const Offset(80, 20));
        await b.moveTo(center + const Offset(80, 20));
        await tester.pump();
        await a.moveTo(center - const Offset(60, 60));
        await b.moveTo(center + const Offset(60, 60));
        await tester.pump();
        await lift(tester, [a, b]);
      }

      await pumpOnScreen(tester, view());
      await twist();
      expect(controller.value?.rotation, 0.0);

      await pumpOnScreen(tester, view(rotateEnabled: true));
      await twist();
      expect(controller.value?.rotation, greaterThan(0.2));
    });

    testWidgets('onScaleEnd reports how the content is', (tester) async {
      final values = <PhotoViewMetrics>[];
      await pumpOnScreen(
        tester,
        view(onScaleEnd: (n) => values.add(n.metrics)),
      );
      await lift(tester, await pinch(tester, center));
      expect(values, isNotEmpty);
      expect(values.last.scale, greaterThan(2.8));
    });
  });

  group('pan', () {
    late PhotoViewController controller;

    setUp(() => controller = PhotoViewController());

    Widget view({bool unboundedPan = false, double initialScale = 4}) {
      return PhotoView.customChild(
        childSize: const Size(200, 200),
        controller: controller,
        initialScale: PhotoViewScale.absolute(initialScale),
        unboundedPan: unboundedPan,
        child: child,
      );
    }

    testWidgets('moves zoomed content', (tester) async {
      await pumpOnScreen(tester, view());
      final gesture = await tester.startGesture(center);
      await gesture.moveBy(const Offset(40, 0));
      await gesture.moveBy(const Offset(50, 30));
      await tester.pump();
      expect(controller.value?.position, const Offset(50, 30));
      await gesture.up();
      await tester.pumpAndSettle();
    });

    testWidgets('stops at the edges of the content', (tester) async {
      await pumpOnScreen(tester, view());
      final gesture = await tester.startGesture(center);
      await gesture.moveBy(const Offset(40, 0));
      await gesture.moveBy(const Offset(1000, 1000));
      await tester.pump();
      expect(controller.value?.position, const Offset(200, 200));
      await gesture.up();
      await tester.pumpAndSettle();
      expect(controller.value?.position, const Offset(200, 200));
    });

    testWidgets('does not move content that fits', (tester) async {
      await pumpOnScreen(tester, view(initialScale: 1));
      await tester.dragFrom(center, const Offset(100, 100));
      await tester.pumpAndSettle();
      expect(controller.value?.position, Offset.zero);
    });

    testWidgets('unboundedPan moves content that fits', (tester) async {
      await pumpOnScreen(tester, view(initialScale: 1, unboundedPan: true));
      final gesture = await tester.startGesture(center);
      await gesture.moveBy(const Offset(40, 0));
      await gesture.moveBy(const Offset(50, 30));
      await tester.pump();
      expect(controller.value?.position, const Offset(50, 30));
      await gesture.up();
      await tester.pumpAndSettle();
    });

    testWidgets('a fling keeps moving after the finger is lifted',
        (tester) async {
      await pumpOnScreen(tester, view());
      await tester.flingFrom(center, const Offset(60, 0), 1000);
      final atRelease = controller.value!.position.dx;
      await tester.pumpAndSettle();
      expect(controller.value?.position.dx, greaterThan(atRelease));
    });
  });

  group('controllers', () {
    testWidgets('the controller moves, scales and rotates the content',
        (tester) async {
      final controller = PhotoViewController();
      await pumpOnScreen(
        tester,
        PhotoView.customChild(
          childSize: const Size(200, 200),
          controller: controller,
          child: child,
        ),
      );
      controller.jumpTo(scale: 4);
      await tester.pump();
      expect(childRect(tester).size, const Size(800, 800));

      controller.jumpTo(position: const Offset(50, -20));
      await tester.pump();
      expect(childRect(tester).center, center + const Offset(50, -20));

      controller.jumpTo(position: const Offset(9999, 0));
      expect(
        controller.value?.position,
        const Offset(200, 0),
        reason: 'clamped',
      );

      controller.jumpTo(rotation: 1);
      expect(controller.value?.rotation, 1.0);
    });

    testWidgets('initial values are honoured', (tester) async {
      final controller = PhotoViewController(
        initialPosition: const Offset(30, 30),
      );
      await pumpOnScreen(
        tester,
        PhotoView.customChild(
          childSize: const Size(200, 200),
          controller: controller,
          initialScale: const PhotoViewScale.absolute(4),
          child: child,
        ),
      );
      expect(controller.value?.position, const Offset(30, 30));
      expect(childRect(tester).center, center + const Offset(30, 30));
    });

    testWidgets('the controller animates to a scale state', (tester) async {
      final controller = PhotoViewController();
      await pumpOnScreen(
        tester,
        PhotoView.customChild(
          childSize: const Size(200, 100),
          controller: controller,
          child: child,
        ),
      );
      controller.animateToScaleState(PhotoViewScaleState.originalSize);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(controller.value?.scale, inExclusiveRange(1, 2));
      await tester.pumpAndSettle();
      expect(controller.value?.scale, moreOrLessEquals(1));

      controller.reset();
      await tester.pumpAndSettle();
      expect(controller.value?.scale, moreOrLessEquals(2));
    });
  });

  group('taps', () {
    testWidgets('onTapDown and onTapUp get the details and the metrics',
        (tester) async {
      final calls = <String>[];
      await pumpOnScreen(
        tester,
        PhotoViewCallbacks(
          onTapDown: (n) =>
              calls.add('down ${n.details.globalPosition} ${n.metrics?.scale}'),
          onTapUp: (n) => calls
              .add('up ${n.details.globalPosition} ${n.metrics?.position}'),
          child: const PhotoView.customChild(
            childSize: Size(200, 200),
            child: child,
          ),
        ),
      );
      await tester.tapAt(const Offset(120, 80));
      await tester.pump(const Duration(milliseconds: 400));
      expect(calls, [
        'down Offset(120.0, 80.0) 2.0',
        'up Offset(120.0, 80.0) Offset(0.0, 0.0)',
      ]);
    });
  });

  group('image', () {
    testWidgets('goes from the loading builder to the image', (tester) async {
      final image = await createImage(tester, width: 200, height: 100);
      final provider = TestImageProvider();
      final events = <ImageChunkEvent?>[];
      await pumpOnScreen(
        tester,
        PhotoView(
          image: provider,
          semanticLabel: 'a label',
          loadingBuilder: (context, event) {
            events.add(event);
            return const Text('loading');
          },
        ),
      );
      expect(find.text('loading'), findsOneWidget);
      provider.completer.emitChunk(1, 2);
      await tester.pump();
      expect(events.last?.cumulativeBytesLoaded, 1);

      provider.completer.emitFrame(image);
      await tester.pump();
      expect(find.text('loading'), findsNothing);
      expect(find.bySemanticsLabel('a label'), findsOneWidget);
      expect(
        tester.getRect(find.byType(RawImage)),
        const Rect.fromLTWH(0, 100, 400, 200),
      );
    });

    testWidgets('has a default loading widget', (tester) async {
      await pumpOnScreen(tester, PhotoView(image: TestImageProvider()));
      expect(
        tester.getRect(find.byType(CustomPaint).last),
        Rect.fromCenter(center: center, width: 20, height: 20),
      );
    });

    testWidgets('shows the errorBuilder', (tester) async {
      final provider = TestImageProvider();
      await pumpOnScreen(
        tester,
        PhotoView(
          image: provider,
          errorBuilder: (context, error, stack) => Text('$error'),
        ),
      );
      provider.completer.fail('nope');
      await tester.pump();
      expect(find.text('nope'), findsOneWidget);
    });

    for (final quality in FilterQuality.values) {
      testWidgets('is laid out the same with $quality', (tester) async {
        final image = await createImage(tester, width: 200, height: 100);
        final controller = PhotoViewController();
        await pumpOnScreen(
          tester,
          PhotoView(
            image: TestImageProvider.loaded(image),
            controller: controller,
            filterQuality: quality,
          ),
        );
        expect(
          tester.getRect(find.byType(RawImage)),
          const Rect.fromLTWH(0, 100, 400, 200),
        );
        controller.jumpTo(scale: 4);
        await tester.pump();
        expect(
          tester.getRect(find.byType(RawImage)),
          const Rect.fromLTWH(-200, 0, 800, 400),
        );
      });
    }

    testWidgets('is wrapped in a hero when asked', (tester) async {
      final image = await createImage(tester);
      await pumpOnScreen(
        tester,
        PhotoView(
          image: TestImageProvider.loaded(image),
          heroAttributes: const PhotoViewHeroAttributes(
            tag: 'tag',
            transitionOnUserGestures: true,
          ),
        ),
      );
      final hero = tester.widget<Hero>(find.byType(Hero));
      expect(hero.tag, 'tag');
      expect(hero.transitionOnUserGestures, isTrue);
    });
  });
}

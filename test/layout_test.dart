import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:photo_view/photo_view.dart';
import 'package:photo_view/src/view/photo_view_background.dart';

import 'helpers/pump.dart';
import 'helpers/test_image_provider.dart';

const center = Offset(200, 200);

const screenKey = Key('screen');

const green = Color(0xFF00FF00);

const blue = Color(0xFF0000FF);

/// Tells the color of each point of the widget with the [screenKey].
Future<Color Function(Offset point)> screenshot(WidgetTester tester) async {
  final boundary =
      tester.renderObject<RenderRepaintBoundary>(find.byKey(screenKey));
  final data = (await tester.runAsync(() async {
    final image = await boundary.toImage();
    final data = await image.toByteData();
    image.dispose();
    return data;
  }))!;
  final width = boundary.size.width.toInt();
  Color colorAt(Offset point) {
    final start = (point.dy.toInt() * width + point.dx.toInt()) * 4;
    return Color.fromARGB(
      data.getUint8(start + 3),
      data.getUint8(start),
      data.getUint8(start + 1),
      data.getUint8(start + 2),
    );
  }

  return colorAt;
}

void main() {
  late PhotoViewController controller;
  setUp(() => controller = PhotoViewController());

  PhotoView view({
    Size? childSize = const Size(200, 200),
    PhotoViewScale initialScale = const PhotoViewScale.contained(),
    PhotoViewScale minScale = const PhotoViewScale.absolute(0),
    PhotoViewScale maxScale = const PhotoViewScale.absolute(double.infinity),
    AlignmentGeometry alignment = Alignment.center,
    bool shrinkWrap = false,
    Clip clipBehavior = Clip.hardEdge,
    Widget content = child,
  }) {
    return PhotoView.customChild(
      childSize: childSize,
      controller: controller,
      initialScale: initialScale,
      minScale: minScale,
      maxScale: maxScale,
      alignment: alignment,
      shrinkWrap: shrinkWrap,
      clipBehavior: clipBehavior,
      child: content,
    );
  }

  group('no space', () {
    for (final screen in [Size.zero, const Size(0, 400), const Size(400, 0)]) {
      testWidgets('$screen is not a problem (#117)', (tester) async {
        await pumpOnScreen(
          tester,
          Center(
            child: SizedBox.fromSize(
              size: screen,
              child: view(
                childSize: null,
                minScale: const PhotoViewScale.contained(0.5),
                maxScale: const PhotoViewScale.covered(2),
              ),
            ),
          ),
        );
        expect(tester.takeException(), isNull);
        expect(controller.value, isNull);

        await pumpOnScreen(
          tester,
          Center(
            child: SizedBox.square(
              dimension: 100,
              child: view(
                childSize: null,
                minScale: const PhotoViewScale.contained(0.5),
                maxScale: const PhotoViewScale.covered(2),
              ),
            ),
          ),
        );
        expect(controller.value?.scale, 1);
        expect(controller.value?.childSize, const Size(100, 100));
      });
    }

    testWidgets('keeps the zoom for when there is', (tester) async {
      Widget sized(double side) => Center(
            child: SizedBox.square(dimension: side, child: view()),
          );
      await pumpOnScreen(tester, sized(400));
      controller.jumpTo(scale: 3, position: const Offset(50, 0));
      await pumpOnScreen(tester, sized(0));
      await pumpOnScreen(tester, sized(400));
      expect(controller.value?.scale, 3);
      expect(controller.value?.position, const Offset(50, 0));
    });

    testWidgets('does not leave an animation halfway (#421)', (tester) async {
      final controller = PhotoViewController();
      Widget sized(double side) => Center(
            child: SizedBox.square(
              dimension: side,
              child: PhotoView.customChild(
                childSize: const Size(100, 200),
                controller: controller,
                child: child,
              ),
            ),
          );
      await pumpOnScreen(tester, sized(400));
      controller.animateToScaleState(PhotoViewScaleState.covering).ignore();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      await pumpOnScreen(tester, sized(0));
      await tester.pump(const Duration(milliseconds: 500));
      await pumpOnScreen(tester, sized(400));
      expect(controller.value?.scaleState, PhotoViewScaleState.covering);
      expect(controller.value?.scale, 4);
      await pumpOnScreen(tester, sized(200));
      expect(controller.value?.scale, 2);
    });

    testWidgets('the child keeps childSize and its state without space',
        (tester) async {
      Widget build(double height) => Align(
            alignment: Alignment.topCenter,
            child: SizedBox(
              height: height,
              child: PhotoView.customChild(
                childSize: const Size(600, 400),
                child: LayoutBuilder(
                  builder: (context, constraints) => constraints.maxWidth > 500
                      ? Row(children: [_Counter()])
                      : Column(children: [_Counter()]),
                ),
              ),
            ),
          );
      await pumpOnScreen(tester, build(300));
      await tester.tap(find.text('0'));
      await tester.pumpAndSettle(kDoubleTapTimeout);
      expect(find.text('1'), findsOneWidget);
      await pumpOnScreen(tester, build(0));
      await pumpOnScreen(tester, build(300));
      expect(find.text('1'), findsOneWidget);
    });
  });

  group('no limit', () {
    testWidgets('is as tall as the content', (tester) async {
      await pumpOnScreen(
        tester,
        ListView(children: [view(childSize: const Size(200, 100))]),
      );
      expect(tester.getSize(find.byType(PhotoView)), const Size(400, 200));
      await doubleTapAt(tester, const Offset(200, 100));
      expect(controller.value?.scale, 1);
      expect(tester.getSize(find.byType(PhotoView)), const Size(400, 100));
    });

    testWidgets('does not zoom to infinity with shrinkWrap', (tester) async {
      await pumpOnScreen(
        tester,
        Column(
          children: [view(childSize: const Size(200, 100), shrinkWrap: true)],
        ),
      );
      controller.animateToScaleState(PhotoViewScaleState.covering);
      await tester.pumpAndSettle();
      expect(controller.value?.scale, 2);
      expect(tester.takeException(), isNull);
    });

    testWidgets('needs a childSize', (tester) async {
      final errors = <Object>[];
      final onError = FlutterError.onError;
      FlutterError.onError = (details) => errors.add(details.exception);
      await pumpOnScreen(tester, ListView(children: [view(childSize: null)]));
      FlutterError.onError = onError;
      expect(
        errors.first,
        isAssertionError.having(
          (error) => '${error.message}',
          'message',
          contains('Pass a childSize'),
        ),
      );
    });

    testWidgets('explains a scale that is not finite', (tester) async {
      final errors = <String>[];
      final onError = FlutterError.onError;
      FlutterError.onError = (details) => errors.add('${details.exception}');
      await pumpOnScreen(
        tester,
        ListView(
          scrollDirection: Axis.horizontal,
          children: const [
            PhotoView.customChild(
              initialScale: _FitWidth(),
              childSize: Size(100, 100),
              child: child,
            ),
          ],
        ),
      );
      FlutterError.onError = onError;
      expect(errors.first, contains('PhotoViewScale'));
    });
  });

  group('shrinkWrap', () {
    testWidgets('grows with the content', (tester) async {
      await pumpOnScreen(
        tester,
        Center(
          child: view(
            childSize: const Size(100, 50),
            initialScale: const PhotoViewScale.absolute(1),
            shrinkWrap: true,
          ),
        ),
      );
      expect(tester.getSize(find.byType(PhotoView)), const Size(100, 50));
      controller.jumpTo(scale: 2);
      await tester.pump();
      expect(tester.getSize(find.byType(PhotoView)), const Size(200, 100));
      controller.jumpTo(scale: 6);
      await tester.pump();
      expect(tester.getSize(find.byType(PhotoView)), const Size(400, 300));
      expect(controller.value?.boxSize, const Size(400, 300));
    });

    testWidgets('works in a dialog', (tester) async {
      await pumpOnScreen(
        tester,
        AlertDialog(
          insetPadding: EdgeInsets.zero,
          contentPadding: EdgeInsets.zero,
          content: view(childSize: const Size(300, 150), shrinkWrap: true),
        ),
      );
      expect(tester.takeException(), isNull);
      expect(tester.getSize(find.byType(PhotoView)), const Size(300, 150));
    });

    testWidgets('has an intrinsic height for each width', (tester) async {
      final image = await createImage(tester, width: 1000, height: 500);
      Future<Size> sizeOf(Widget widget) async {
        await pumpOnScreen(
          tester,
          Align(
            alignment: Alignment.topCenter,
            child: IntrinsicHeight(child: widget),
          ),
          screen: const Size(400, 1000),
        );
        return tester.getSize(find.byWidget(widget));
      }

      final provider = TestImageProvider.loaded(image);
      expect(await sizeOf(Image(image: provider)), const Size(400, 200));
      expect(
        await sizeOf(PhotoView(image: provider, shrinkWrap: true)),
        const Size(400, 200),
      );
    });
  });

  group('resizing', () {
    testWidgets('keeps the content within the limits (#455, #80, #163)',
        (tester) async {
      final widget = view(childSize: const Size(400, 600));
      await pumpOnScreen(tester, widget, screen: const Size(400, 600));
      controller.jumpTo(scale: 2, position: const Offset(200, 300));
      await pumpOnScreen(tester, widget, screen: const Size(700, 400));
      expect(controller.value?.scale, 2);
      expect(controller.value?.position, const Offset(50, 300));
      expect(childRect(tester).left, 0);
    });

    testWidgets('keeps the scale between the new minimum and maximum',
        (tester) async {
      await pumpOnScreen(
        tester,
        view(minScale: const PhotoViewScale.covered()),
      );
      controller.jumpTo(scale: 3);
      await pumpOnScreen(
        tester,
        view(
          minScale: const PhotoViewScale.covered(),
          childSize: const Size(100, 100),
        ),
      );
      expect(controller.value?.scale, 4);

      await pumpOnScreen(tester, view());
      controller.jumpTo(scale: 5);
      await pumpOnScreen(
        tester,
        view(maxScale: const PhotoViewScale.contained(1.5)),
      );
      expect(controller.value?.scale, 3);
    });

    testWidgets('does not flash when it zooms out afterwards', (tester) async {
      await pumpOnScreen(tester, view());
      controller.jumpTo(scale: 6);
      await pumpOnScreen(tester, view(), screen: const Size(300, 300));
      final scales = <double>[];
      controller.addListener(() => scales.add(controller.value!.scale));
      await doubleTapAt(tester, const Offset(150, 150));
      expect(scales.last, 1.5);
      final sorted = [...scales]..sort((a, b) => b.compareTo(a));
      expect(scales, orderedEquals(sorted));
    });

    testWidgets('reports a change of the metrics after the frame',
        (tester) async {
      final widths = <double>[];
      await pumpOnScreen(tester, view());
      controller.addListener(() {
        widths.add(controller.value!.viewportSize.width);
      });
      await pumpOnScreen(tester, view(), screen: const Size(300, 300));
      expect(widths, [300]);
    });
  });

  testWidgets('initialScale is within the limits (#227, #95)', (tester) async {
    await pumpOnScreen(
      tester,
      view(maxScale: const PhotoViewScale.absolute(1.2)),
    );
    expect(controller.value?.initialScale, 1.2);
    expect(controller.value?.scale, 1.2);
    await tester.dragFrom(center, const Offset(60, 0));
    await tester.pumpAndSettle();
    expect(controller.value?.scaleState, PhotoViewScaleState.initial);
  });

  group('a rebuild with other parameters', () {
    testWidgets('follows another multiplier of a scale', (tester) async {
      await pumpOnScreen(tester, view());
      await pumpOnScreen(
        tester,
        view(initialScale: const PhotoViewScale.contained(0.5)),
      );
      expect(controller.value?.scale, 1);
      expect(childRect(tester).width, 200);
    });

    testWidgets('follows another direction of the text', (tester) async {
      Widget build(TextDirection direction) => Directionality(
            textDirection: direction,
            child: view(
              initialScale: const PhotoViewScale.absolute(1),
              alignment: AlignmentDirectional.centerStart,
            ),
          );
      await pumpOnScreen(tester, build(TextDirection.ltr));
      expect(childRect(tester).left, 0);
      await pumpOnScreen(tester, build(TextDirection.rtl));
      expect(childRect(tester).right, 400);
    });

    testWidgets('without gestures keeps the state of the child',
        (tester) async {
      final content = _Counter();
      Widget build({required bool enabled}) => PhotoView.customChild(
            panEnabled: enabled,
            scaleEnabled: enabled,
            doubleTapEnabled: enabled,
            child: content,
          );
      await pumpOnScreen(tester, build(enabled: true));
      await tester.tap(find.text('0'));
      await tester.pumpAndSettle(kDoubleTapTimeout);
      expect(find.text('1'), findsOneWidget);
      await pumpOnScreen(tester, build(enabled: false));
      expect(find.text('1'), findsOneWidget);
    });
  });

  group('child', () {
    testWidgets('can be touched where it is painted (#88, #438)',
        (tester) async {
      final taps = <int>[];
      await pumpOnScreen(
        tester,
        view(
          childSize: const Size(1000, 1000),
          content: Stack(
            children: [
              for (final (i, alignment) in const [
                Alignment.topLeft,
                Alignment.topRight,
                Alignment.center,
                Alignment.bottomRight,
              ].indexed)
                Align(
                  alignment: alignment,
                  child: GestureDetector(
                    onTap: () => taps.add(i),
                    child: const ColoredBox(
                      color: Colors.red,
                      child: SizedBox.square(dimension: 100),
                    ),
                  ),
                ),
            ],
          ),
        ),
      );
      for (final point in const [
        Offset(10, 10),
        Offset(390, 10),
        Offset(200, 200),
        Offset(390, 390),
      ]) {
        await tester.tapAt(point);
        await tester.pumpAndSettle(kDoubleTapTimeout);
      }
      expect(taps, [0, 1, 2, 3]);
    });

    testWidgets('can be touched where it was turned to', (tester) async {
      var taps = 0;
      await pumpOnScreen(
        tester,
        view(
          content: Align(
            alignment: Alignment.topLeft,
            child: GestureDetector(
              onTap: () => taps++,
              child: const ColoredBox(
                color: Colors.red,
                child: SizedBox.square(dimension: 50),
              ),
            ),
          ),
        ),
      );
      controller.jumpTo(rotation: 3.14159);
      await tester.pump();
      await tester.tapAt(const Offset(390, 390));
      await tester.pumpAndSettle(kDoubleTapTimeout);
      expect(taps, 1);
    });

    testWidgets('is not built again when it moves', (tester) async {
      var builds = 0;
      await pumpOnScreen(
        tester,
        view(
          content: Builder(
            builder: (context) {
              builds++;
              return const SizedBox();
            },
          ),
        ),
      );
      await doubleTapAt(tester, center);
      await lift(tester, await pinch(tester, center));
      expect(builds, 1);
    });
  });

  testWidgets('clipBehavior hides what is outside', (tester) async {
    for (final clip in [Clip.none, Clip.hardEdge]) {
      await pumpOnScreen(
        tester,
        Center(
          child: SizedBox.square(
            dimension: 100,
            child: view(
              clipBehavior: clip,
              initialScale: const PhotoViewScale.absolute(1),
            ),
          ),
        ),
      );
      final viewport = tester.renderObject(
        find.descendant(
          of: find.byType(PhotoViewBackground),
          matching: find.byType(RepaintBoundary),
        ),
      );
      expect(
        viewport.parent,
        clip == Clip.none
            ? isNot(paints..clipRect())
            : (paints..clipRect(rect: const Rect.fromLTWH(0, 0, 100, 100))),
      );
    }
  });

  group('an infinite scale', () {
    /// The first error of [view] in a parent without a limit for the width.
    Future<String?> errorOf(WidgetTester tester, PhotoView view) async {
      final errors = <String>[];
      final onError = FlutterError.onError;
      FlutterError.onError = (details) => errors.add('${details.exception}');
      await pumpOnScreen(
        tester,
        ListView(scrollDirection: Axis.horizontal, children: [view]),
      );
      FlutterError.onError = onError;
      return errors.firstOrNull;
    }

    testWidgets('is an error at the start, even with a finite maxScale',
        (tester) async {
      final error = await errorOf(
        tester,
        const PhotoView.customChild(
          childSize: Size(100, 100),
          initialScale: _FitWidth(),
          maxScale: PhotoViewScale.covered(2),
          child: child,
        ),
      );
      expect(error, contains("initialScale, Instance of '_FitWidth', is Inf"));
    });

    testWidgets('is the one that the error is about', (tester) async {
      final error = await errorOf(
        tester,
        const PhotoView.customChild(
          childSize: Size(100, 100),
          minScale: _FitWidth(),
          child: child,
        ),
      );
      expect(error, contains("minScale, Instance of '_FitWidth', is Infinity"));
      expect(error, contains('PhotoViewScale.contained(1.0), is 4.0'));
    });
  });

  group('the edges', () {
    testWidgets('content outside of the view is clipped, unless Clip.none',
        (tester) async {
      Future<Color> colorOfTheNeighbour(PhotoView view) async {
        await pumpOnScreen(
          tester,
          RepaintBoundary(
            key: screenKey,
            child: Column(
              children: [
                const Expanded(
                  child: SizedBox.expand(child: ColoredBox(color: blue)),
                ),
                Expanded(child: view),
              ],
            ),
          ),
        );
        final colorAt = await screenshot(tester);
        expect(colorAt(const Offset(200, 300)), green);
        return colorAt(const Offset(200, 100));
      }

      const scale = PhotoViewScale.absolute(4);
      expect(
        await colorOfTheNeighbour(
          const PhotoView.customChild(
            childSize: Size(200, 200),
            initialScale: scale,
            child: child,
          ),
        ),
        blue,
      );
      expect(
        await colorOfTheNeighbour(
          const PhotoView.customChild(
            childSize: Size(200, 200),
            initialScale: scale,
            clipBehavior: Clip.none,
            child: child,
          ),
        ),
        green,
      );
    });

    testWidgets('initialPosition is always within the limits', (tester) async {
      for (final (scale, position) in const [
        (PhotoViewScale.contained(), Offset.zero),
        (PhotoViewScale.absolute(4), Offset(200, 20)),
      ]) {
        final controller = PhotoViewController(
          initialPosition: const Offset(300, 20),
        );
        addTearDown(controller.dispose);
        await pumpOnScreen(
          tester,
          PhotoView.customChild(
            key: ValueKey(scale),
            childSize: const Size(200, 200),
            controller: controller,
            initialScale: scale,
            child: child,
          ),
        );
        expect(childRect(tester).center - center, position);
      }
    });
  });

  group('loading and empty views', () {
    late PageController pages;

    /// Starts again with other controllers, for the next case of a test.
    Future<void> startAgain(WidgetTester tester) async {
      await tester.pumpWidget(const SizedBox());
      controller.dispose();
      controller = PhotoViewController();
      pages.dispose();
      pages = PageController();
    }

    setUp(() {
      controller = PhotoViewController();
      pages = PageController();
      addTearDown(() => controller.dispose());
      addTearDown(() => pages.dispose());
    });

    testWidgets(
        'an image without an error is shown, an error is shown, and anything '
        'else is loading', (tester) async {
      final image = await createImage(tester);
      const events = ['progress', 'error', 'image', 'another provider'];
      // Every order of four of them, for example an error and then progress.
      for (var i = 0; i < math.pow(events.length, 4); i++) {
        final order = [
          for (var j = 0; j < 4; j++)
            events[i ~/ math.pow(events.length, j) % events.length],
        ];
        var provider = TestImageProvider();
        var hasImage = false;
        var hasError = false;
        Future<void> show() => pumpOnScreen(
              tester,
              PhotoView(
                key: ValueKey(i),
                image: provider,
                loadingBuilder: (context, progress) => const Text('loading'),
                errorBuilder: (context, error, stack) => const Text('error'),
              ),
            );

        await show();
        for (final event in order) {
          switch (event) {
            case 'progress':
              provider.completer.emitChunk(1, 2);
              // It tries again, unless it had an image already.
              if (!hasImage) hasError = false;
            case 'error':
              provider.completer.fail('broken');
              hasError = true;
            case 'image':
              provider.completer.emitFrame(image);
              hasImage = true;
              hasError = false;
            case 'another provider':
              provider = TestImageProvider();
              hasImage = hasError = false;
              await show();
          }
          await tester.pump();
          expect(tester.takeException(), isNull, reason: '$order');
          expect(
            [
              if (find.byType(RawImage).evaluate().isNotEmpty) 'image',
              if (find.text('error').evaluate().isNotEmpty) 'error',
              if (find.text('loading').evaluate().isNotEmpty) 'loading',
            ],
            [
              if (hasError) 'error' else if (hasImage) 'image' else 'loading',
            ],
            reason: '$event of $order',
          );
        }
      }
    });

    testWidgets('a PhotoView can grow from nothing and collapse again',
        (tester) async {
      Widget build(double height) => Align(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              height: height,
              child: PhotoView.customChild(
                controller: controller,
                minScale: const PhotoViewScale.contained(),
                maxScale: const PhotoViewScale.covered(2),
                child: child,
              ),
            ),
          );
      await pumpOnScreen(tester, build(0));
      expect(controller.value, isNull);
      for (final height in [400.0, 0.0, 400.0]) {
        await pumpOnScreen(tester, build(height));
        for (var i = 0; i < 15; i++) {
          await tester.pump(const Duration(milliseconds: 16));
          expect(tester.takeException(), isNull);
          expect(controller.value?.scale, anyOf(isNull, 1));
        }
        expect(tester.getSize(find.byType(PhotoView)).height, height);
      }
      expect(childRect(tester), const Rect.fromLTWH(0, 0, 400, 400));
    });

    testWidgets('without space, nothing is computed and nobody is told',
        (tester) async {
      var calls = 0;
      final scale = _CountingScale(() => calls++);
      var events = 0;
      controller.addListener(() => events++);
      Widget build(double side) => Center(
            child: SizedBox.square(
              dimension: side,
              child: PhotoViewCallbacks(
                onTransformChanged: (_) => events++,
                onScaleStateChanged: (_) => events++,
                child: PhotoView.customChild(
                  controller: controller,
                  childSize: const Size(200, 200),
                  initialScale: scale,
                  child: child,
                ),
              ),
            ),
          );
      await pumpOnScreen(tester, build(0));
      await tester.pump();
      expect(calls, 0);
      expect(events, 0);

      await pumpOnScreen(tester, build(100));
      await tester.pump();
      expect(calls, greaterThan(0));
      expect(events, greaterThan(0));
    });

    testWidgets(
        'with shrinkWrap in a Column or a scroll view, a double tap zooms '
        'without errors', (tester) async {
      final image = await createImage(tester, width: 200);
      for (final wrap in <Widget Function(Widget)>[
        (view) => Column(children: [view]),
        (view) => SingleChildScrollView(child: view),
        (view) => ListView(children: [view]),
      ]) {
        await startAgain(tester);
        await pumpOnScreen(
          tester,
          wrap(
            PhotoView(
              image: TestImageProvider.loaded(image),
              controller: controller,
              shrinkWrap: true,
            ),
          ),
        );
        expect(controller.value?.scale, 2);
        await doubleTapAt(tester, const Offset(200, 50));
        expect(tester.takeException(), isNull);
        expect(controller.value?.scale, 1);
        // Only a ListView makes it as wide as the screen.
        expect(tester.getSize(find.byType(PhotoView)).height, 100);
      }
    });

    testWidgets('a double tap tries as many states as there are, and no more',
        (tester) async {
      for (final childSize in const [Size(400, 400), Size(200, 200)]) {
        var calls = 0;
        await pumpOnScreen(
          tester,
          PhotoView.customChild(
            key: UniqueKey(),
            childSize: childSize,
            scaleStateCycle: (current) {
              // An endless loop would not fail, it would never end.
              if (++calls > 100) throw StateError('Endless loop');
              return PhotoViewScaleState.covering;
            },
            child: child,
          ),
        );
        await doubleTapAt(tester, center);
        expect(calls, PhotoViewScaleState.values.length);
      }
    });
  });

  for (final size in const [Size(200, 200), Size(800, 800)]) {
    testWidgets(
        'a photo that follows the size of the view shows the same part '
        'at $size', (tester) async {
      final controller = PhotoViewController();
      addTearDown(controller.dispose);
      await pumpOnScreen(
        tester,
        PhotoView.customChild(
          controller: controller,
          childSize: const Size(800, 400),
          initialScale: const PhotoViewScale.covered(),
          child: child,
        ),
      );
      controller.jumpTo(position: const Offset(-100, 0));
      await tester.pump();
      const center = Offset(200, 200);
      expect(controller.value!.localToChild(center), const Offset(500, 200));

      setScreenSize(tester, size);
      await tester.pumpAndSettle();
      expect(controller.value!.scale, size.width / 400);
      expect(
        controller.value!.localToChild(size.center(Offset.zero)),
        const Offset(500, 200),
      );
    });
  }

  testWidgets(
      'a custom child that is laid out bigger stays in its place if it is as '
      'big on the screen as before', (tester) async {
    Widget view(Size childSize) => PhotoView.customChild(
          childSize: childSize,
          initialScale: const PhotoViewScale.covered(),
          child: child,
        );
    await pumpOnScreen(tester, view(const Size(800, 400)));
    // Pans to the left edge.
    final finger = await tester.startGesture(const Offset(100, 200));
    for (var i = 0; i < 30; i++) {
      await finger.moveBy(const Offset(10, 0));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await lift(tester, [finger]);
    const place = Rect.fromLTWH(0, 0, 800, 400);
    expect(childRect(tester), place);

    // For example, a floor plan that is now drawn with more detail.
    await pumpOnScreen(tester, view(const Size(1600, 800)));
    expect(childRect(tester), place);
  });

  testWidgets('a bar that appears after a drag does not make a fling jump',
      (tester) async {
    final controller = PhotoViewController();
    addTearDown(controller.dispose);
    var isBarVisible = false;
    await pumpOnScreen(
      tester,
      StatefulBuilder(
        builder: (context, setState) => Column(
          children: [
            if (isBarVisible) const SizedBox(height: 100),
            Expanded(
              child: PhotoViewCallbacks(
                onScaleEnd: (_) => setState(() => isBarVisible = true),
                child: PhotoView.customChild(
                  controller: controller,
                  childSize: const Size(1600, 400),
                  initialScale: const PhotoViewScale.covered(),
                  child: child,
                ),
              ),
            ),
          ],
        ),
      ),
    );

    /// Which point of the content is in the middle of the view.
    double middle() {
      final metrics = controller.value!;
      return metrics.localToChild(metrics.boxSize.center(Offset.zero)).dx;
    }

    final finger = await tester.startGesture(const Offset(50, 200));
    var time = Duration.zero;
    for (var i = 0; i < 30; i++) {
      time += const Duration(milliseconds: 8);
      await finger.moveBy(const Offset(10, 0), timeStamp: time);
      if (i.isOdd) await tester.pump(const Duration(milliseconds: 16));
    }
    await finger.up(timeStamp: time);

    // The fling goes on to the left part of the content, a bit in each frame.
    var last = middle();
    final steps = <double>[];
    for (var i = 0; i < 25; i++) {
      await tester.pump(const Duration(milliseconds: 16));
      steps.add(middle() - last);
      last = middle();
    }
    // The view gets its new size in the first frame. After that, the fling
    // moves the middle by less than 12 pixels of the content in each frame.
    expect(steps.skip(1), everyElement(inInclusiveRange(-30, 1)));
  });

  testWidgets(
      'an animateTo to maxScale ends within the limits of a view that gets '
      'smaller on the way', (tester) async {
    final controller = PhotoViewController();
    addTearDown(controller.dispose);
    var isZoomed = false;
    await pumpOnScreen(
      tester,
      StatefulBuilder(
        builder: (context, setState) => Column(
          children: [
            Expanded(
              child: PhotoViewCallbacks(
                onScaleStateChanged: (n) {
                  setState(() => isZoomed = n.isZoomedIn);
                },
                child: PhotoView.customChild(
                  controller: controller,
                  childSize: const Size(800, 400),
                  maxScale: const PhotoViewScale.covered(2),
                  child: child,
                ),
              ),
            ),
            // For example, a slider for the zoom.
            if (isZoomed) const SizedBox(height: 100),
          ],
        ),
      ),
    );
    controller.animateTo(scale: controller.value!.maxScale).ignore();
    await tester.pumpAndSettle();
    final metrics = controller.value!;
    expect(metrics.scale, lessThanOrEqualTo(metrics.maxScale));
  });

  testWidgets(
      'a photo that a new size of the view leaves past the limits in the '
      'middle of an animation comes back, although something else stops it',
      (tester) async {
    final controller = PhotoViewController();
    addTearDown(controller.dispose);
    Widget view(double size) => Align(
          child: SizedBox.square(
            dimension: size,
            child: PhotoView.customChild(
              controller: controller,
              childSize: const Size(100, 100),
              minScale: const PhotoViewScale.contained(),
              child: child,
            ),
          ),
        );
    await pumpOnScreen(tester, view(100));
    controller.jumpTo(scale: 2);
    controller.animateToScaleState(PhotoViewScaleState.initial).ignore();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await pumpOnScreen(tester, view(400));
    expect(controller.value!.scale, lessThan(controller.value!.minScale));
    controller.animateTo(rotation: 1).ignore();
    await tester.pumpAndSettle();
    expect(controller.value!.scale, 4);
    expect(controller.value!.rotation, 1);
  });

  testWidgets(
      'an animateTo to a scale gets there, although a new size of the view '
      'left the photo past the limits', (tester) async {
    Widget view(double size) => Align(
          child: SizedBox.square(
            dimension: size,
            child: PhotoView.customChild(
              controller: controller,
              childSize: const Size(100, 100),
              minScale: const PhotoViewScale.contained(),
              child: child,
            ),
          ),
        );
    await pumpOnScreen(tester, view(100));
    controller.jumpTo(scale: 2);
    controller.animateToScaleState(PhotoViewScaleState.initial).ignore();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await pumpOnScreen(tester, view(400));
    controller.animateTo(scale: 6).ignore();
    await tester.pumpAndSettle();
    expect(controller.value!.scale, 6);
  });

  testWidgets(
      'an animateTo to a position ends at the same part of the photo if the '
      'view gets another size on the way', (tester) async {
    Widget view(double size) => Align(
          child: SizedBox.square(
            dimension: size,
            child: PhotoView.customChild(
              controller: controller,
              childSize: const Size(1600, 400),
              initialScale: const PhotoViewScale.covered(),
              child: child,
            ),
          ),
        );
    await pumpOnScreen(tester, view(400));
    controller.animateTo(position: const Offset(-300, 0)).ignore();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await pumpOnScreen(tester, view(200));
    await tester.pumpAndSettle();
    expect(controller.value!.scale, 0.5);
    expect(controller.value!.position, const Offset(-150, 0));
  });

  testWidgets(
      'a zoom at a point that a panel hides on the way ends at that point',
      (tester) async {
    final controller = PhotoViewController();
    addTearDown(controller.dispose);
    // The panel takes all the space, and then gives it back.
    Widget screen({required double panel}) => Column(
          children: [
            Expanded(
              child: PhotoViewCallbacks(
                // The double tap of the docs of animateTo.
                onDoubleTap: (notification) {
                  final metrics = notification.metrics;
                  if (metrics == null) return;
                  notification.controller.animateTo(
                    scale: metrics.initialScale * 3,
                    focalPoint: notification.localPosition,
                  );
                },
                child: PhotoView.customChild(
                  controller: controller,
                  childSize: const Size(200, 200),
                  child: child,
                ),
              ),
            ),
            SizedBox(height: panel),
          ],
        );
    await pumpOnScreen(tester, screen(panel: 0));
    const point = Offset(250, 250);
    final tapped = controller.value!.localToChild(point);
    await tester.tapAt(point);
    await tester.pump(const Duration(milliseconds: 60));
    await tester.tapAt(point);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    await pumpOnScreen(tester, screen(panel: 400));
    await tester.pump(const Duration(milliseconds: 500));
    await pumpOnScreen(tester, screen(panel: 0));
    await tester.pumpAndSettle();
    expect(controller.value!.scale, 6);
    expect(
      controller.value!.localToChild(point),
      within<Offset>(distance: 0.01, from: tapped),
    );
  });
}

class _Counter extends StatefulWidget {
  @override
  State<_Counter> createState() => _CounterState();
}

class _CounterState extends State<_Counter> {
  int _count = 0;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: GestureDetector(
        onTap: () => setState(() => _count++),
        child: Text('$_count'),
      ),
    );
  }
}

class _FitWidth extends PhotoViewScale {
  const _FitWidth();

  @override
  double resolve({required Size viewportSize, required Size childSize}) {
    return viewportSize.width / childSize.width;
  }
}

/// The scale to fit the content, that tells when somebody asks for it.
class _CountingScale extends PhotoViewScale {
  const _CountingScale(this.onResolve);

  final VoidCallback onResolve;

  @override
  double resolve({required Size viewportSize, required Size childSize}) {
    onResolve();
    return const PhotoViewScale.contained().resolve(
      viewportSize: viewportSize,
      childSize: childSize,
    );
  }
}

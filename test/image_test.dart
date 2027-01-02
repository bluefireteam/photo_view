import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:photo_view/photo_view.dart';
import 'package:photo_view/src/view/photo_view_background.dart';

import 'helpers/pump.dart';
import 'helpers/test_image_provider.dart';

/// Shows what is on the screen as a text, unless it is the image.
Widget view(
  ImageProvider image, {
  bool gaplessPlayback = false,
  bool hasErrorBuilder = true,
  PhotoViewController? controller,
  PhotoViewScale maxScale = const PhotoViewScale.absolute(double.infinity),
}) {
  return PhotoView(
    image: image,
    controller: controller,
    maxScale: maxScale,
    gaplessPlayback: gaplessPlayback,
    loadingBuilder: (context, event) =>
        Text('loading ${event?.cumulativeBytesLoaded}'),
    errorBuilder:
        hasErrorBuilder ? (context, error, stack) => Text('$error') : null,
  );
}

ui.Image? shownImage(WidgetTester tester) {
  final finder = find.byType(RawImage);
  if (finder.evaluate().isEmpty) return null;
  return tester.widget<RawImage>(finder).image;
}

Future<ByteData> _encode(WidgetTester tester, int width, int height) async {
  final image = await createImage(tester, width: width, height: height);
  final data = await tester.runAsync(
    () => image.toByteData(format: ui.ImageByteFormat.png),
  );
  return data!;
}

int openHandles(ui.Image image) {
  return image.debugGetOpenHandleStackTraces()!.length;
}

/// The elements that are built again while [body] runs.
Future<List<Element>> buildsDuring(Future<void> Function() body) async {
  final builds = <Element>[];
  debugOnRebuildDirtyWidget = (element, builtOnce) => builds.add(element);
  await body();
  debugOnRebuildDirtyWidget = null;
  return builds;
}

const screenKey = Key('screen');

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

/// A square with black and white lines of one pixel.
Future<ui.Image> createStripes(WidgetTester tester, int side) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder)..drawColor(Colors.white, BlendMode.src);
  for (var x = 0; x < side; x += 2) {
    canvas.drawRect(
      Rect.fromLTWH(x.toDouble(), 0, 1, side.toDouble()),
      Paint()..isAntiAlias = false,
    );
  }
  final picture = recorder.endRecording();
  final image = await tester.runAsync(() => picture.toImage(side, side));
  picture.dispose();
  addTearDown(image!.dispose);
  return image;
}

void main() {
  late ui.Image image;
  late ui.Image bigImage;
  Future<void> createImages(WidgetTester tester) async {
    image = await createImage(tester, width: 200, height: 200);
    bigImage = await createImage(tester, width: 800, height: 800);
  }

  group('another image', () {
    testWidgets('after an error, loads (#570, #272, #443)', (tester) async {
      await createImages(tester);
      final first = TestImageProvider();
      final second = TestImageProvider();
      await pumpOnScreen(tester, view(first));
      first.completer.fail('broken');
      await tester.pump();
      expect(find.text('broken'), findsOneWidget);

      await pumpOnScreen(tester, view(second));
      expect(find.text('broken'), findsNothing);
      expect(find.text('loading null'), findsOneWidget);
      second.completer.emitChunk(10, 20);
      await tester.pump();
      expect(find.text('loading 10'), findsOneWidget);
      second.completer.emitFrame(image);
      await tester.pump();
      expect(shownImage(tester), isNotNull);
    });

    testWidgets('the same one can try again after an error (#570)',
        (tester) async {
      await createImages(tester);
      final provider = TestImageProvider();
      await pumpOnScreen(tester, view(provider));
      provider.completer.fail('broken');
      await tester.pump();
      provider.completer.emitChunk(10, 20);
      await tester.pump();
      expect(find.text('loading 10'), findsOneWidget);
      provider.completer.emitFrame(image);
      await tester.pump();
      expect(shownImage(tester), isNotNull);
    });

    testWidgets('shows that it is loading (#507)', (tester) async {
      await createImages(tester);
      final second = TestImageProvider();
      await pumpOnScreen(tester, view(TestImageProvider.loaded(image)));
      expect(shownImage(tester), isNotNull);
      await pumpOnScreen(tester, view(second));
      expect(find.text('loading null'), findsOneWidget);
      second.completer.emitFrame(bigImage);
      await tester.pump();
      expect(find.textContaining('loading'), findsNothing);
      expect(shownImage(tester)?.width, 800);
    });

    testWidgets('leaves the old one with gaplessPlayback', (tester) async {
      await createImages(tester);
      final second = TestImageProvider();
      final third = TestImageProvider();
      await pumpOnScreen(
        tester,
        view(TestImageProvider.loaded(image), gaplessPlayback: true),
      );
      await pumpOnScreen(tester, view(second, gaplessPlayback: true));
      expect(shownImage(tester)?.width, 200);
      second.completer.fail('broken');
      await tester.pump();
      expect(find.text('broken'), findsOneWidget);

      // There is nothing to keep after an error.
      await pumpOnScreen(tester, view(third, gaplessPlayback: true));
      expect(find.text('loading null'), findsOneWidget);
    });

    testWidgets('that is ready shows up at once', (tester) async {
      await createImages(tester);
      await pumpOnScreen(tester, view(TestImageProvider.loaded(image)));
      await pumpOnScreen(tester, view(TestImageProvider.loaded(bigImage)));
      expect(shownImage(tester)?.width, 800);
    });

    testWidgets('stays within its own limits (#455)', (tester) async {
      await createImages(tester);
      final controller = PhotoViewController();
      await pumpOnScreen(
        tester,
        view(TestImageProvider.loaded(bigImage), controller: controller),
      );
      controller.jumpTo(scale: 2, position: const Offset(600, 0));
      await pumpOnScreen(
        tester,
        view(
          TestImageProvider.loaded(image),
          controller: controller,
          maxScale: const PhotoViewScale.contained(1.5),
        ),
      );
      expect(controller.value?.childSize, const Size(200, 200));
      expect(controller.value?.scale, 3);
      expect(controller.value?.position, const Offset(100, 0));
    });

    testWidgets('that is a better version of the same looks the same',
        (tester) async {
      await createImages(tester);
      final controller = PhotoViewController();
      double width() =>
          controller.value!.scale * controller.value!.childSize.width;
      Widget build(ui.Image image, {bool gaplessPlayback = true}) => view(
            TestImageProvider.loaded(image),
            controller: controller,
            gaplessPlayback: gaplessPlayback,
          );
      Offset pixelAt(Offset position) {
        final metrics = controller.value!;
        return metrics.localToChild(position) / metrics.childSize.width;
      }

      await pumpOnScreen(tester, build(image));
      controller.jumpTo(scale: 6, position: const Offset(300, -200));
      final pixel = pixelAt(const Offset(100, 100));
      expect(width(), 1200);

      for (final (next, gaplessPlayback) in [
        (bigImage, true),
        (image, false),
      ]) {
        await pumpOnScreen(
          tester,
          build(next, gaplessPlayback: gaplessPlayback),
        );
        expect(width(), moreOrLessEquals(1200));
        expect(controller.value?.position, const Offset(300, -200));
        expect(
          pixelAt(const Offset(100, 100)),
          within<Offset>(distance: 1e-9, from: pixel),
        );
      }
    });

    testWidgets(
        'that comes during a pinch or an animation is as big as the old one',
        (tester) async {
      await createImages(tester);
      final controller = PhotoViewController();
      double width() =>
          controller.value!.scale * controller.value!.childSize.width;
      Widget build(ui.Image image) => view(
            TestImageProvider.loaded(image),
            controller: controller,
            gaplessPlayback: true,
          );

      await pumpOnScreen(tester, build(image));
      const point = Offset(250, 150);
      final fingers = await pinch(tester, point);
      final before = width();
      Offset pixel() =>
          controller.value!.localToChild(point) /
          controller.value!.childSize.width;
      final grabbed = pixel();
      await pumpOnScreen(tester, build(bigImage));
      expect(width(), moreOrLessEquals(before));
      for (final finger in fingers) {
        await finger.moveBy(const Offset(1, 0));
      }
      await fingers.first.moveBy(const Offset(-1, 0));
      await fingers.last.moveBy(const Offset(-1, 0));
      expect(width(), moreOrLessEquals(before));
      expect(pixel(), within<Offset>(distance: 1e-9, from: grabbed));
      await lift(tester, fingers);

      controller
        ..jumpTo(scale: 2)
        ..animateTo(scale: 1).ignore();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      final halfway = width();
      await pumpOnScreen(tester, build(image));
      expect(width(), moreOrLessEquals(halfway));
      await tester.pumpAndSettle();
      expect(width(), moreOrLessEquals(800));
    });

    testWidgets('keeps the zoom while it loads', (tester) async {
      await createImages(tester);
      final controller = PhotoViewController();
      final second = TestImageProvider();
      await pumpOnScreen(
        tester,
        view(TestImageProvider.loaded(image), controller: controller),
      );
      controller.jumpTo(scale: 4, position: const Offset(50, 60), rotation: 1);
      await pumpOnScreen(tester, view(second, controller: controller));
      expect(controller.value?.scale, 4);
      second.completer.emitFrame(image);
      await tester.pump();
      expect(controller.value?.scale, 4);
      expect(controller.value?.position, const Offset(50, 60));
      expect(controller.value?.rotation, 1);
    });

    testWidgets('on the way to a scale state ends there (#421)',
        (tester) async {
      final first = await createImage(tester, width: 200, height: 200);
      final second = await createImage(tester, width: 800, height: 400);
      final next = TestImageProvider();
      final controller = PhotoViewController();
      Widget view(ImageProvider image) => PhotoView(
            image: image,
            controller: controller,
            rotateEnabled: true,
          );
      await pumpOnScreen(tester, view(TestImageProvider.loaded(first)));
      controller
        ..jumpTo(scale: 6, rotation: 0.5, position: const Offset(150, 100))
        ..animateToScaleState(PhotoViewScaleState.initial).ignore();
      await pumpOnScreen(tester, view(next));
      next.completer.emitFrame(second);
      await tester.pumpAndSettle();
      expect(controller.value?.scaleState, PhotoViewScaleState.initial);
      expect(controller.value?.rotation, 0);
      expect(controller.value?.position, Offset.zero);
    });

    testWidgets(
        'the same one is not loaded again after going to another route and '
        'back', (tester) async {
      final image = await createImage(tester);
      // The photo is bigger than the cache, which has 100 MB by default.
      imageCache.maximumSizeBytes = 100;
      addTearDown(() => imageCache.maximumSizeBytes = 100 << 20);
      final provider = _Remote();
      await pumpOnScreen(
        tester,
        PhotoView(
          image: provider,
          loadingBuilder: (_, __) => const Text('loading'),
        ),
      );
      provider.loads.single.emitFrame(image);
      await tester.pumpAndSettle();
      expect(find.text('loading'), findsNothing);

      final navigator = tester.state<NavigatorState>(find.byType(Navigator));
      navigator
          .push(MaterialPageRoute<void>(builder: (_) => const Scaffold()))
          .ignore();
      await tester.pumpAndSettle();
      navigator.pop();
      await tester.pumpAndSettle();

      expect(find.text('loading'), findsNothing);
      expect(provider.loads, hasLength(1));
    });

    testWidgets('can come while animated images are stopped', (tester) async {
      await createImages(tester);
      // Nobody else keeps the streams.
      imageCache.maximumSize = 0;
      addTearDown(() => imageCache.maximumSize = 1000);
      final first = TestImageProvider.loaded(image);
      final second = TestImageProvider.loaded(bigImage);
      Widget build(ImageProvider provider, {required bool isMoving}) {
        return TickerMode(enabled: isMoving, child: view(provider));
      }

      await pumpOnScreen(tester, build(first, isMoving: true));
      await pumpOnScreen(tester, build(first, isMoving: false));
      await pumpOnScreen(tester, build(second, isMoving: false));
      expect(shownImage(tester)?.width, 800);
      await pumpOnScreen(tester, build(second, isMoving: true));
      expect(tester.takeException(), isNull);
      second.completer.emitFrame(image);
      await tester.pump();
      expect(shownImage(tester)?.width, 200);
    });

    testWidgets('can come from a hot reload', (tester) async {
      await createImages(tester);
      final provider = _Remote();
      await pumpOnScreen(tester, view(provider));
      provider.loads.single.emitFrame(image);
      await tester.pump();
      imageCache
        ..clear()
        ..clearLiveImages();
      tester.binding.buildOwner!.reassemble(tester.binding.rootElement!);
      await tester.pump();
      expect(provider.loads, hasLength(2));
      provider.loads.last.emitFrame(bigImage);
      await tester.pump();
      expect(shownImage(tester)?.width, 800);
    });

    testWidgets('of another size in the same stream fits the view too',
        (tester) async {
      await createImages(tester);
      final controller = PhotoViewController();
      final provider = TestImageProvider.loaded(image);
      await pumpOnScreen(tester, view(provider, controller: controller));
      expect(controller.value?.scale, 2);
      provider.completer.emitFrame(bigImage);
      await tester.pump();
      expect(controller.value?.scale, 0.5);
      expect(
        tester.getSize(find.byType(PhotoView)),
        const Size(400, 400),
      );
    });

    testWidgets('can come after a custom child, and the other way around',
        (tester) async {
      await createImages(tester);
      await pumpOnScreen(tester, view(TestImageProvider.loaded(image)));
      await pumpOnScreen(
        tester,
        const PhotoView.customChild(childSize: Size(100, 100), child: child),
      );
      expect(childRect(tester).size, const Size(400, 400));
      await pumpOnScreen(tester, view(TestImageProvider.loaded(image)));
      expect(shownImage(tester)?.width, 200);
    });
  });

  group('memory (#338, #269)', () {
    testWidgets('is given back for each frame', (tester) async {
      await createImages(tester);
      final before = image.debugGetOpenHandleStackTraces()!.length;
      final provider = TestImageProvider();
      await pumpOnScreen(tester, view(provider));
      for (var i = 0; i < 10; i++) {
        provider.completer.emitFrame(image);
        await tester.pump();
      }
      final during = image.debugGetOpenHandleStackTraces()!.length;
      expect(during - before, lessThan(5));

      await pumpOnScreen(tester, const SizedBox());
      await tester.pump();
      expect(
        image.debugGetOpenHandleStackTraces(),
        hasLength(before + 1),
        reason: 'only the stream itself still has one',
      );
    });

    testWidgets('animated images only build themselves', (tester) async {
      await createImages(tester);
      final provider = TestImageProvider.loaded(image);
      var events = 0;
      await pumpOnScreen(
        tester,
        PhotoViewCallbacks(
          onImageLoaded: (_) => events++,
          onTransformChanged: (_) => events++,
          child: view(provider),
        ),
      );
      expect(events, 2);
      final element = tester.element(find.byType(PhotoView));
      provider.completer.emitFrame(image);
      expect(element.dirty, isFalse);
      await tester.pump();
      expect(events, 2);
    });

    testWidgets('animated images stop when tickers do', (tester) async {
      await createImages(tester);
      final provider = TestImageProvider.loaded(image);
      Widget build({required bool enabled}) =>
          TickerMode(enabled: enabled, child: view(provider));
      await pumpOnScreen(tester, build(enabled: true));
      expect(provider.completer.hasListeners, isTrue);
      await pumpOnScreen(tester, build(enabled: false));
      expect(provider.completer.hasListeners, isFalse);
      expect(shownImage(tester), isNotNull);
      await pumpOnScreen(tester, build(enabled: true));
      expect(provider.completer.hasListeners, isTrue);
    });
  });

  group('errors', () {
    late List<Object> reported;
    late FlutterExceptionHandler? onError;

    void capture() {
      reported = [];
      onError = FlutterError.onError;
      FlutterError.onError = (details) => reported.add(details.exception);
    }

    void release() => FlutterError.onError = onError;

    testWidgets('are reported when nobody handles them', (tester) async {
      capture();
      final provider = TestImageProvider();
      await pumpOnScreen(tester, view(provider, hasErrorBuilder: false));
      provider.completer.fail('broken', isSilent: false);
      await tester.pump();
      release();
      expect(reported, ['broken']);
      expect(
        tester.getRect(find.byType(CustomPaint).last),
        Rect.fromCenter(
          center: const Offset(200, 200),
          width: 40,
          height: 40,
        ),
      );
    });

    testWidgets('are not reported with an errorBuilder or a callback',
        (tester) async {
      for (final hasErrorBuilder in [true, false]) {
        capture();
        final provider = TestImageProvider();
        await pumpOnScreen(
          tester,
          PhotoViewCallbacks(
            onImageError: hasErrorBuilder ? null : (_) {},
            child: view(provider, hasErrorBuilder: hasErrorBuilder),
          ),
        );
        provider.completer.fail('broken', isSilent: false);
        await tester.pump();
        release();
        expect(reported, isEmpty);
      }
    });

    testWidgets('that come too late are not reported', (tester) async {
      capture();
      final first = TestImageProvider();
      final second = TestImageProvider();
      await pumpOnScreen(tester, view(first));
      await pumpOnScreen(tester, view(second));
      first.completer.fail('replaced', isSilent: false);
      await pumpOnScreen(tester, const SizedBox());
      second.completer.fail('gone', isSilent: false);
      release();
      expect(reported, isEmpty);
    });
  });

  group('assets', () {
    testWidgets('come from the closest bundle, at the density of the screen',
        (tester) async {
      final bundle = _Bundle(await _encode(tester, 300, 150));
      tester.view.devicePixelRatio = 3;
      tester.view.physicalSize = const Size(1200, 1200);
      addTearDown(tester.view.reset);
      final controller = PhotoViewController();
      await tester.runAsync(() async {
        await tester.pumpWidget(
          MaterialApp(
            home: DefaultAssetBundle(
              bundle: bundle,
              child: PhotoView(
                image: const AssetImage('photo.png'),
                controller: controller,
              ),
            ),
          ),
        );
        for (var i = 0; i < 200 && controller.value == null; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 5));
          await tester.pump();
        }
      });
      // Only this bundle has a 3.0x version, and it is loaded once.
      expect(bundle.loaded, ['3.0x/photo.png']);
      expect(controller.value?.childSize, const Size(100, 50));
      expect(controller.value?.scale, 4);
      expect(
        tester.getSize(find.byType(RawImage)),
        const Size(100, 50),
      );
    });
  });

  testWidgets('an image has a medium quality by default', (tester) async {
    await createImages(tester);
    await pumpOnScreen(tester, view(TestImageProvider.loaded(image)));
    expect(
      tester.widget<RawImage>(find.byType(RawImage)).filterQuality,
      FilterQuality.medium,
    );
  });

  testWidgets('the default loading indicator is known to screen readers',
      (tester) async {
    final handle = tester.ensureSemantics();
    final image = TestImageProvider();
    await pumpOnScreen(tester, PhotoView(image: image));
    image.completer.emitChunk(50, 100);
    await tester.pump();
    final values = <String>[];
    void visit(SemanticsNode node) {
      values.add(node.getSemanticsData().value);
      node.visitChildren((child) {
        visit(child);
        return true;
      });
    }

    visit(tester.getSemantics(find.byType(PhotoView)));
    expect(values, contains(startsWith('50')));
    handle.dispose();
  });

  testWidgets('the background is there while the image loads', (tester) async {
    await pumpOnScreen(tester, PhotoView(image: TestImageProvider()));
    expect(
      find.descendant(
        of: find.byType(PhotoView),
        matching: find.byType(PhotoViewBackground),
      ),
      findsOneWidget,
    );
  });

  testWidgets('the default loading widget shows the progress', (tester) async {
    final provider = TestImageProvider();
    await pumpOnScreen(tester, PhotoView(image: provider));
    expect(tester.hasRunningAnimations, isTrue);
    provider.completer.emitChunk(1, 4);
    await tester.pump();
    expect(tester.hasRunningAnimations, isFalse);
    provider.completer.emitChunk(1, 0);
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  group('images', () {
    late PhotoViewController controller;
    setUp(() => controller = PhotoViewController());
    tearDown(() => controller.dispose());

    ui.Image? shownImage(WidgetTester tester) {
      return tester.widget<RawImage>(find.byType(RawImage)).image;
    }

    testWidgets(
        'gaplessPlayback keeps the old image until the new one is ready',
        (tester) async {
      final old = await createImage(tester);
      final next = await createImage(tester, width: 300, height: 300);
      final provider = TestImageProvider();
      Widget view(ImageProvider image) => PhotoView(
            image: image,
            gaplessPlayback: true,
            loadingBuilder: (_, __) => const Text('loading'),
          );
      await pumpOnScreen(tester, view(TestImageProvider.loaded(old)));
      await pumpOnScreen(tester, view(provider));
      provider.completer.emitChunk(1, 2);
      await tester.pump();
      expect(shownImage(tester)?.width, 100);
      expect(find.text('loading'), findsNothing);
      provider.completer.emitFrame(next);
      await tester.pump();
      expect(shownImage(tester)?.width, 300);
    });

    testWidgets('the scale is the logical pixels that one pixel takes',
        (tester) async {
      for (final (side, width) in [(100, 800.0), (1000, 8000.0)]) {
        final image = await createImage(tester, width: side, height: side);
        await pumpOnScreen(
          tester,
          PhotoView(
            key: ValueKey(side),
            image: TestImageProvider.loaded(image),
            initialScale: const PhotoViewScale.absolute(8),
          ),
        );
        expect(tester.getRect(find.byType(RawImage)).width, width);
      }
    });

    testWidgets('an animated image gives its frames back', (tester) async {
      final image = await createImage(tester);
      final before = openHandles(image);
      final provider = TestImageProvider();
      await pumpOnScreen(tester, PhotoView(image: provider));
      for (var i = 0; i < 31; i++) {
        provider.completer.emitFrame(image);
        await tester.pump(const Duration(milliseconds: 16));
      }
      await pumpOnScreen(tester, const SizedBox());
      imageCache
        ..clear()
        ..clearLiveImages();
      await tester.pump();
      expect(openHandles(image) - before, 1);
      expect(
        '${image.debugGetOpenHandleStackTraces()!.last}',
        contains('TestImageStreamCompleter.emitFrame'),
      );
    });

    testWidgets('a frame of a GIF only builds the widget that paints it',
        (tester) async {
      final image = await createImage(tester);
      final provider = TestImageProvider.loaded(image);
      await pumpOnScreen(tester, PhotoView(image: provider));
      await tester.pumpAndSettle();
      final builds = await buildsDuring(() async {
        for (var i = 0; i < 30; i++) {
          provider.completer.emitFrame(image);
          await tester.pump(const Duration(milliseconds: 16));
        }
      });
      expect(builds, hasLength(30));
      for (final element in builds) {
        element.visitChildren((child) => expect(child.widget, isA<RawImage>()));
      }
    });

    testWidgets('a GIF stops while another screen covers it', (tester) async {
      final image = await createImage(tester);
      final provider = TestImageProvider.loaded(image);
      await pumpOnScreen(tester, PhotoView(image: provider));
      final navigator = tester.state<NavigatorState>(find.byType(Navigator))
        ..push(MaterialPageRoute<void>(builder: (_) => const Scaffold()))
            .ignore();
      await tester.pumpAndSettle();
      final builds = await buildsDuring(() async {
        provider.completer.emitFrame(image);
        await tester.pump();
      });
      expect(builds, isEmpty);
      expect(provider.completer.hasListeners, isFalse);

      navigator.pop();
      await tester.pumpAndSettle();
      expect(provider.completer.hasListeners, isTrue);
    });

    testWidgets('a GIF stops if the user asked for less movement',
        (tester) async {
      final image = await createImage(tester);
      final provider = TestImageProvider.loaded(image);
      Widget view({required bool disableAnimations}) => Builder(
            builder: (context) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(disableAnimations: disableAnimations),
              child: PhotoView(image: provider),
            ),
          );
      await pumpOnScreen(tester, view(disableAnimations: false));
      expect(provider.completer.hasListeners, isTrue);
      await pumpOnScreen(tester, view(disableAnimations: true));
      expect(provider.completer.hasListeners, isFalse);
      expect(shownImage(tester), isNotNull);
    });

    testWidgets('late errors are ignored if the app handles the errors',
        (tester) async {
      Future<List<Object>> errorsOf(Widget Function(ImageProvider) view) async {
        final provider = TestImageProvider();
        await pumpOnScreen(tester, view(provider));
        await pumpOnScreen(tester, const SizedBox());
        final reported = <Object>[];
        final onError = FlutterError.onError;
        FlutterError.onError = (details) => reported.add(details.exception);
        provider.completer.fail('too late', isSilent: false);
        FlutterError.onError = onError;
        return reported;
      }

      expect(
        await errorsOf(
          (image) => PhotoView(
            image: image,
            errorBuilder: (_, __, ___) => const Text('error'),
          ),
        ),
        isEmpty,
      );
      expect(
        await errorsOf(
          (image) => PhotoViewCallbacks(
            onImageError: (_) {},
            child: PhotoView(image: image),
          ),
        ),
        isEmpty,
      );
      expect(await errorsOf((image) => PhotoView(image: image)), ['too late']);
    });

    testWidgets('an image is loaded during a fast scroll', (tester) async {
      final image = await createImage(tester);
      final inImage = _CountingProvider(image);
      final inPhotoView = _CountingProvider(image);
      final scroll = ScrollController();
      addTearDown(scroll.dispose);
      await pumpOnScreen(
        tester,
        ListView.builder(
          controller: scroll,
          itemExtent: 100,
          itemBuilder: (context, index) => switch (index) {
            30 => Image(image: inImage),
            31 => PhotoView(image: inPhotoView),
            _ => const SizedBox(),
          },
        ),
      );
      await tester.fling(find.byType(ListView), const Offset(0, -300), 8000);
      while (scroll.offset < 2900) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(find.byType(Image), findsOneWidget);
      expect(inImage.loads, 0, reason: 'an Image waits for a slower scroll');
      expect(inPhotoView.loads, 1);
      await tester.pumpAndSettle();
    });
  });

  group('the look of an image', () {
    late PhotoViewController controller;
    setUp(() => controller = PhotoViewController());
    tearDown(() => controller.dispose());

    testWidgets(
        'a photo that is scaled down looks jagged with FilterQuality.none, and '
        'not by default', (tester) async {
      // Lines of one pixel. From far away they look gray.
      final image = await createStripes(tester, 430);
      Future<List<int>> graysOf(PhotoView view) async {
        await pumpOnScreen(
          tester,
          RepaintBoundary(
            key: screenKey,
            child: Center(child: SizedBox.square(dimension: 100, child: view)),
          ),
        );
        final colorAt = await screenshot(tester);
        return [
          for (var x = 155; x < 245; x++)
            (colorAt(Offset(x.toDouble(), 200)).r * 255).round(),
        ];
      }

      final provider = TestImageProvider.loaded(image);
      expect(
        (await graysOf(
          PhotoView(image: provider, filterQuality: FilterQuality.none),
        ))
            .toSet(),
        {0, 255},
      );
      expect(
        await graysOf(PhotoView(image: provider)),
        everyElement(inInclusiveRange(64, 192)),
      );
    });

    testWidgets('an image with a scale of 2 is as big as in an Image',
        (tester) async {
      final image = await createImage(tester, width: 200, height: 200);
      final provider = _DenseImageProvider(image);
      await pumpOnScreen(tester, Center(child: Image(image: provider)));
      expect(tester.getSize(find.byType(RawImage)), const Size(100, 100));
      await pumpOnScreen(
        tester,
        PhotoView(
          image: provider,
          initialScale: const PhotoViewScale.absolute(1),
        ),
      );
      expect(
        tester.getRect(find.byType(RawImage)).size,
        const Size(100, 100),
      );
    });
  });

  testWidgets('a Hero flies if precacheImage loaded the image before',
      (tester) async {
    setScreenSize(tester, const Size(400, 400));
    final image = await createImage(tester);
    Future<int> flights({required bool isPrecached}) async {
      var flights = 0;
      final navigator = GlobalKey<NavigatorState>();
      final provider = TestImageProvider();
      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: navigator,
          home: Align(
            alignment: Alignment.topLeft,
            child: SizedBox.square(
              dimension: 50,
              child: Hero(
                tag: 'photo',
                child: Image(image: TestImageProvider.loaded(image)),
              ),
            ),
          ),
        ),
      );
      if (isPrecached) {
        final isReady = precacheImage(provider, navigator.currentContext!);
        provider.completer.emitFrame(image);
        await isReady;
      }
      navigator.currentState!
          .push(
            MaterialPageRoute<void>(
              builder: (_) => PhotoView(
                image: provider,
                heroAttributes: PhotoViewHeroAttributes(
                  tag: 'photo',
                  flightShuttleBuilder: (_, __, ___, ____, _____) {
                    flights++;
                    return const SizedBox();
                  },
                ),
              ),
            ),
          )
          .ignore();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      // Too late, even if the route is still moving.
      if (!isPrecached) provider.completer.emitFrame(image);
      await tester.pumpAndSettle();
      expect(find.byType(RawImage), findsOneWidget);
      return flights;
    }

    expect(await flights(isPrecached: false), 0);
    expect(await flights(isPrecached: true), 1);
  });

  testWidgets(
      'a photo past maxScale comes back around the fingers, also if a better '
      'version of it loads on the way', (tester) async {
    final controller = PhotoViewController();
    addTearDown(controller.dispose);
    final small = await createImage(tester, width: 200, height: 200);
    final big = await createImage(tester, width: 800, height: 800);
    Widget view(ui.Image image) => PhotoView(
          image: TestImageProvider.loaded(image),
          controller: controller,
          gaplessPlayback: true,
          maxScale: const PhotoViewScale.contained(2),
        );
    await pumpOnScreen(tester, view(small));
    const point = Offset(300, 200);
    final fingers = await pinch(tester, point, to: 400);
    // As a part of the size of the image.
    final pinched = controller.value!.localToChild(point) / 200;
    for (final finger in fingers) {
      await finger.up();
    }
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    await pumpOnScreen(tester, view(big));
    await tester.pump();
    expect(controller.value!.childSize, const Size(800, 800));
    expect(controller.value!.scale, greaterThan(controller.value!.maxScale));
    controller.animateTo(rotation: 0.001).ignore();
    await tester.pumpAndSettle();
    expect(controller.value!.scale, controller.value!.maxScale);
    expect(
      controller.value!.childToLocal(pinched * 800),
      within<Offset>(distance: 1, from: point),
    );
  });
}

/// Has a photo for screens with a density of 3, and nothing else.
class _Bundle extends CachingAssetBundle {
  _Bundle(this.photo);

  final ByteData photo;
  final loaded = <String>[];

  @override
  Future<ByteData> load(String key) async {
    if (key == 'AssetManifest.bin') {
      return const StandardMessageCodec().encodeMessage({
        'photo.png': [
          {'asset': '3.0x/photo.png', 'dpr': 3.0},
        ],
      })!;
    }
    if (key == 'AssetManifest.bin.json') {
      final data = await load('AssetManifest.bin');
      return ByteData.sublistView(
        utf8.encode(json.encode(base64.encode(data.buffer.asUint8List()))),
      );
    }
    loaded.add(key);
    if (key == '3.0x/photo.png') return photo;
    throw FlutterError('There is no $key.');
  }
}

/// Loads again whenever the image cache does not have it, like a NetworkImage.
class _Remote extends ImageProvider<_Remote> {
  final loads = <TestImageStreamCompleter>[];

  @override
  Future<_Remote> obtainKey(ImageConfiguration configuration) {
    return SynchronousFuture(this);
  }

  @override
  ImageStreamCompleter loadImage(_Remote key, ImageDecoderCallback decode) {
    final completer = TestImageStreamCompleter();
    loads.add(completer);
    return completer;
  }
}

/// Counts how many times its [image] is loaded.
class _CountingProvider extends ImageProvider<_CountingProvider> {
  _CountingProvider(this.image);

  final ui.Image image;
  int loads = 0;

  @override
  Future<_CountingProvider> obtainKey(ImageConfiguration configuration) {
    return SynchronousFuture(this);
  }

  @override
  ImageStreamCompleter loadImage(
    _CountingProvider key,
    ImageDecoderCallback decode,
  ) {
    loads++;
    return TestImageStreamCompleter()..emitFrame(image);
  }
}

/// Has two pixels of [image] for each logical one, for example like
/// `ExactAssetImage('2.0x/photo.png', scale: 2)`.
class _DenseImageProvider extends ImageProvider<_DenseImageProvider> {
  _DenseImageProvider(this.image);

  final ui.Image image;

  @override
  Future<_DenseImageProvider> obtainKey(ImageConfiguration configuration) {
    return SynchronousFuture(this);
  }

  @override
  ImageStreamCompleter loadImage(
    _DenseImageProvider key,
    ImageDecoderCallback decode,
  ) {
    return OneFrameImageStreamCompleter(
      SynchronousFuture(ImageInfo(image: image.clone(), scale: 2)),
    );
  }
}

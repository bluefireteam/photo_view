import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:photo_view/photo_view.dart';
import 'package:photo_view/photo_view_gallery.dart' as gallery_library;

import 'helpers/pump.dart';
import 'helpers/test_image_provider.dart';

const center = Offset(200, 200);

/// Matches [expected], except for the rounding.
Matcher isRect(Rect expected) => rectMoreOrLessEquals(expected, epsilon: 1e-6);

/// The rect of the image on the screen.
Rect imageRect(WidgetTester tester) => tester.getRect(find.byType(RawImage));

/// Moves one finger in small steps.
Future<void> drag(
  WidgetTester tester,
  Offset from,
  Offset distance, {
  int steps = 20,
}) async {
  final finger = await tester.startGesture(from);
  for (var i = 0; i < steps; i++) {
    await finger.moveBy(distance / steps.toDouble());
    await tester.pump(const Duration(milliseconds: 16));
  }
  await lift(tester, [finger]);
}

/// Turns two fingers around the center of the screen.
Future<void> twist(WidgetTester tester) async {
  Offset arm(double angle) => Offset.fromDirection(angle, 60);
  final first = await tester.startGesture(center - arm(0), pointer: 21);
  final second = await tester.startGesture(center + arm(0), pointer: 22);
  for (var i = 1; i <= 10; i++) {
    await first.moveTo(center - arm(i / 10));
    await second.moveTo(center + arm(i / 10));
    await tester.pump(const Duration(milliseconds: 16));
  }
  await lift(tester, [first, second]);
}

enum Gesture { pan, pinch, twist, doubleTap }

void main() {
  late PhotoViewController controller;

  setUp(() => controller = PhotoViewController());
  tearDown(() => controller.dispose());

  group('the library', () {
    testWidgets('photo_view.dart exports everything', (tester) async {
      final image = await createImage(tester, width: 200, height: 100);
      final notifications = <PhotoViewNotification>[];
      PhotoViewMetrics? metrics;
      await pumpOnScreen(
        tester,
        PhotoViewCallbacks(
          onTransformChanged: (notification) => metrics = notification.metrics,
          child: NotificationListener<PhotoViewNotification>(
            onNotification: (notification) {
              notifications.add(notification);
              return false;
            },
            child: PhotoViewGestureDetectorScope(
              axis: Axis.vertical,
              child: PhotoViewGallery(
                children: [
                  PhotoViewGallery.builder(
                    itemCount: 1,
                    itemBuilder: (context, index) => PhotoView(
                      image: TestImageProvider.loaded(image),
                      controller: controller,
                      initialScale: const PhotoViewScale.contained(),
                      minScale: const PhotoViewScale.absolute(1),
                      maxScale: const PhotoViewScale.covered(),
                    ),
                  ),
                  const PhotoView.customChild(child: child),
                ],
              ),
            ),
          ),
        ),
      );
      expect(imageRect(tester), const Rect.fromLTWH(0, 100, 400, 200));
      controller.jumpTo(scale: 3);
      expect(metrics?.scale, 3);
      expect(notifications.last, isA<PhotoViewTransformNotification>());
    });

    testWidgets(
        'the metrics of controllers and notifications tell how it is shown',
        (tester) async {
      PhotoViewMetrics? metrics;
      await pumpOnScreen(
        tester,
        PhotoViewCallbacks(
          onTransformChanged: (notification) => metrics = notification.metrics,
          child: PhotoView.customChild(
            childSize: const Size(200, 200),
            controller: controller,
            child: child,
          ),
        ),
      );
      await lift(tester, await pinch(tester, const Offset(150, 250)));
      expect(metrics, controller.value);
      expect(childRect(tester).width, greaterThan(700));
      expect(
        childRect(tester),
        rectMoreOrLessEquals(
          Rect.fromCenter(
            center: center + metrics!.position,
            width: 200 * metrics!.scale,
            height: 200 * metrics!.scale,
          ),
        ),
      );
    });

    testWidgets('photo_view_gallery.dart exports the gallery', (tester) async {
      await pumpOnScreen(
        tester,
        const gallery_library.PhotoViewGallery(
          children: [
            PhotoView.customChild(child: Text('first')),
            PhotoView.customChild(child: Text('second')),
          ],
        ),
      );
      // The same class, so both imports can be in one file.
      expect(find.byType(PhotoViewGallery), findsOneWidget);
      await drag(tester, center, const Offset(-300, 0));
      expect(find.text('second'), findsOneWidget);
    });
  });

  group('PhotoView', () {
    /// A photo with most of the parameters.
    PhotoView example(ImageProvider image) {
      return PhotoView(
        image: image,

        // Scale
        initialScale: const PhotoViewScale.contained(),
        minScale: const PhotoViewScale.contained(0.8),
        maxScale: const PhotoViewScale.covered(2),
        strictScale: false,
        scaleStateCycle: defaultScaleStateCycle,

        // Gestures
        panEnabled: true,
        scaleEnabled: true,
        rotateEnabled: false,
        doubleTapEnabled: true,
        unboundedPan: false,
        hitTestBehavior: HitTestBehavior.opaque,

        // Layout and looks
        alignment: Alignment.center,
        shrinkWrap: false,
        clipBehavior: Clip.hardEdge,
        filterQuality: FilterQuality.medium,
        backgroundDecoration: const BoxDecoration(color: Colors.black),
      );
    }

    testWidgets('zooms an image within its limits', (tester) async {
      final image = await createImage(tester, width: 200, height: 100);
      await pumpOnScreen(tester, example(TestImageProvider.loaded(image)));
      const contained = Rect.fromLTWH(0, 100, 400, 200);
      expect(imageRect(tester), contained);
      expect(
        find.byType(PhotoView),
        paints
          ..rect(
            rect: Offset.zero & const Size(400, 400),
            color: Colors.black,
          ),
      );

      // Smaller than minScale, which is 80% of contained.
      var fingers = await pinch(tester, center, from: 300, to: 150);
      expect(imageRect(tester).width, lessThan(300));
      await lift(tester, fingers);
      expect(imageRect(tester).width, moreOrLessEquals(320));

      // Bigger than maxScale, which is twice covered.
      fingers = await pinch(tester, center, from: 50, to: 350);
      expect(imageRect(tester).height, greaterThan(850));
      await lift(tester, fingers);
      expect(imageRect(tester).height, moreOrLessEquals(800));

      // The cycle goes back to the initial scale, and then to covering.
      await doubleTapAt(tester, center);
      expect(imageRect(tester), rectMoreOrLessEquals(contained));
      await doubleTapAt(tester, center);
      expect(imageRect(tester).height, moreOrLessEquals(400));
    });

    testWidgets('filterQuality is how the image is painted', (tester) async {
      final image = await createImage(tester);
      for (final quality in FilterQuality.values) {
        await pumpOnScreen(
          tester,
          PhotoView(
            image: TestImageProvider.loaded(image),
            filterQuality: quality,
          ),
        );
        final painted = tester.widget<RawImage>(find.byType(RawImage));
        expect(painted.filterQuality, quality);
      }
    });

    test('has the documented defaults', () {
      const image = PhotoView(image: AssetImage('assets/large-image.jpg'));
      expect(image.filterQuality, FilterQuality.medium);
      expect(image.gaplessPlayback, isFalse);
      for (final view in [image, const PhotoView.customChild(child: child)]) {
        expect(view.initialScale, const PhotoViewScale.contained());
        expect(view.minScale, const PhotoViewScale.absolute(0));
        expect(view.maxScale, const PhotoViewScale.absolute(double.infinity));
        expect(view.strictScale, isFalse);
        expect(view.scaleStateCycle, defaultScaleStateCycle);
        expect(view.panEnabled, isTrue);
        expect(view.scaleEnabled, isTrue);
        expect(view.rotateEnabled, isFalse);
        expect(view.doubleTapEnabled, isTrue);
        expect(view.unboundedPan, isFalse);
        expect(view.hitTestBehavior, HitTestBehavior.opaque);
        expect(view.alignment, Alignment.center);
        expect(view.shrinkWrap, isFalse);
        expect(view.clipBehavior, Clip.hardEdge);
        expect(
          view.backgroundDecoration,
          const BoxDecoration(color: Color(0xFF000000)),
        );
        expect(view.wantKeepAlive, isFalse);
      }
    });

    PhotoView view({required Set<Gesture> on}) {
      return PhotoView.customChild(
        childSize: const Size(200, 200),
        initialScale: const PhotoViewScale.absolute(4),
        controller: controller,
        panEnabled: on.contains(Gesture.pan),
        scaleEnabled: on.contains(Gesture.pinch),
        rotateEnabled: on.contains(Gesture.twist),
        doubleTapEnabled: on.contains(Gesture.doubleTap),
        child: child,
      );
    }

    /// Tries every gesture, and returns the ones that did something.
    Future<Set<Gesture>> tryAll(WidgetTester tester) async {
      final working = <Gesture>{};
      Future<void> start() async {
        controller.reset();
        await tester.pump(kDoubleTapTimeout);
      }

      await start();
      await drag(tester, center, const Offset(120, 0));
      if (controller.value!.position.dx > 50) working.add(Gesture.pan);
      await start();
      await lift(tester, await pinch(tester, center));
      if (controller.value!.scale > 6) working.add(Gesture.pinch);
      await start();
      await twist(tester);
      if (controller.value!.rotation > 0.5) working.add(Gesture.twist);
      await start();
      await doubleTapAt(tester, center);
      if (controller.value!.scale == 2) working.add(Gesture.doubleTap);
      return working;
    }

    testWidgets('can turn each gesture off', (tester) async {
      for (final gesture in Gesture.values) {
        final others = {...Gesture.values}..remove(gesture);
        await pumpOnScreen(tester, view(on: others));
        expect(await tryAll(tester), others);
        await pumpOnScreen(tester, view(on: {gesture}));
        expect(await tryAll(tester), {gesture});
      }
    });

    testWidgets('turning a gesture on or off keeps the photo as it is',
        (tester) async {
      Widget build({Gesture? changed}) => PhotoView.customChild(
            childSize: const Size(200, 200),
            panEnabled: changed != Gesture.pan,
            scaleEnabled: changed != Gesture.pinch,
            rotateEnabled: changed == Gesture.twist,
            doubleTapEnabled: changed != Gesture.doubleTap,
            child: const _Counter(),
          );
      await pumpOnScreen(tester, build());
      await tester.tap(find.text('0'));
      await tester.pumpAndSettle(kDoubleTapTimeout);
      await lift(tester, await pinch(tester, const Offset(150, 150)));
      final before = childRect(tester);
      expect(before.width, greaterThan(700));
      for (final gesture in Gesture.values) {
        for (final widget in [build(changed: gesture), build()]) {
          await pumpOnScreen(tester, widget);
          await tester.pumpAndSettle();
          expect(find.text('1'), findsOneWidget, reason: '$gesture');
          expect(childRect(tester), before, reason: '$gesture');
        }
      }
    });

    testWidgets('without doubleTapEnabled only the double tap is for the app',
        (tester) async {
      final image = await createImage(tester, width: 200, height: 100);
      var doubleTaps = 0;
      await pumpOnScreen(
        tester,
        GestureDetector(
          onDoubleTap: () => doubleTaps++,
          child: PhotoView(
            image: TestImageProvider.loaded(image),
            doubleTapEnabled: false,
          ),
        ),
      );
      await doubleTapAt(tester, center);
      expect(doubleTaps, 1);
      expect(imageRect(tester).width, 400);
      await lift(tester, await pinch(tester, center));
      expect(imageRect(tester).width, greaterThan(700));
      expect(doubleTaps, 1);
    });

    testWidgets(
        'without panEnabled a list keeps the drags, and a pinch still zooms',
        (tester) async {
      final image = await createImage(tester, width: 200, height: 100);
      final scroll = ScrollController();
      addTearDown(scroll.dispose);
      await pumpOnScreen(
        tester,
        ListView(
          controller: scroll,
          children: [
            PhotoView(
              image: TestImageProvider.loaded(image),
              panEnabled: false,
            ),
            const SizedBox(height: 2000),
          ],
        ),
      );
      const onPhoto = Offset(200, 100);
      await lift(tester, await pinch(tester, onPhoto));
      expect(scroll.offset, 0);
      final zoomed = imageRect(tester);
      expect(zoomed.width, greaterThan(700));

      // The photo goes with the list, not with the finger.
      await drag(tester, onPhoto, const Offset(0, -120), steps: 3);
      expect(scroll.offset, greaterThan(50));
      expect(
        imageRect(tester),
        rectMoreOrLessEquals(zoomed.translate(0, -scroll.offset)),
      );
    });

    testWidgets('without panEnabled a list scrolls as over any tappable item',
        (tester) async {
      /// Where the list is after each step of the finger.
      Future<List<double>> scroll(Widget item, {required int step}) async {
        final controller = ScrollController();
        addTearDown(controller.dispose);
        await pumpOnScreen(
          tester,
          ListView(
            key: UniqueKey(),
            controller: controller,
            children: [
              SizedBox(height: 300, child: item),
              const SizedBox(height: 2000),
            ],
          ),
        );
        final finger = await tester.startGesture(const Offset(200, 280));
        final offsets = <double>[];
        for (var moved = 0; moved < 200; moved += step) {
          await finger.moveBy(Offset(0, -step.toDouble()));
          await tester.pump(const Duration(milliseconds: 16));
          offsets.add(controller.offset);
        }
        await lift(tester, [finger]);
        return offsets;
      }

      final button = GestureDetector(onTap: () {}, child: child);
      const photo = PhotoView.customChild(panEnabled: false, child: child);
      // A slow drag, and flicks that move a lot in each event.
      for (final step in [2, 10, 40, 100]) {
        final expected = await scroll(button, step: step);
        expect(expected.last, greaterThan(90));
        expect(await scroll(photo, step: step), expected);
      }
    });

    testWidgets('customChild shows any other widget, for example a chart',
        (tester) async {
      await pumpOnScreen(
        tester,
        const PhotoView.customChild(
          childSize: Size(600, 400),
          child: _Chart(),
        ),
      );
      final chart = find.byType(_Chart);
      final box = tester.renderObject<RenderBox>(chart);
      expect(box.size, const Size(600, 400));
      expect(
        tester.getRect(chart),
        rectMoreOrLessEquals(
          Rect.fromCenter(center: center, width: 400, height: 800 / 3),
        ),
      );
      await lift(tester, await pinch(tester, center));
      expect(tester.getRect(chart).width, greaterThan(700));
    });
  });

  group('PhotoViewScale', () {
    /// Where a content of [childSize] starts at [scale].
    Future<Rect> rectAt(
      WidgetTester tester,
      PhotoViewScale scale, {
      Size childSize = const Size(200, 100),
    }) async {
      await pumpOnScreen(
        tester,
        PhotoView.customChild(
          key: UniqueKey(),
          childSize: childSize,
          initialScale: scale,
          child: child,
        ),
        screen: const Size(400, 300),
      );
      return childRect(tester);
    }

    testWidgets('absolute(2) is twice the own size of the content',
        (tester) async {
      final image = await createImage(tester, width: 120, height: 60);
      // The second image has two pixels for each logical one, as an asset in a
      // 2.0x folder does.
      for (final (pixelRatio, width) in [(1.0, 240.0), (2.0, 120.0)]) {
        await pumpOnScreen(
          tester,
          PhotoView(
            image: _ImageWithScale(image, pixelRatio),
            initialScale: const PhotoViewScale.absolute(2),
          ),
        );
        await tester.pump();
        expect(imageRect(tester).width, width);
        expect(imageRect(tester).height, width / 2);
      }
    });

    /// Compares the scale that [create] makes with what Flutter does for [fit].
    Future<void> expectLike(
      WidgetTester tester,
      BoxFit fit,
      PhotoViewScale Function([double multiplier]) create,
    ) async {
      for (final size in const [
        Size(200, 100),
        Size(100, 200),
        Size(1200, 700),
        Size(40, 30),
      ]) {
        await pumpOnScreen(
          tester,
          FittedBox(
            fit: fit,
            child: SizedBox.fromSize(size: size, child: child),
          ),
          screen: const Size(400, 300),
        );
        final fitted = childRect(tester);
        expect(await rectAt(tester, create(), childSize: size), isRect(fitted));
        for (final multiplier in [0.8, 1.5]) {
          expect(
            await rectAt(tester, create(multiplier), childSize: size),
            isRect(
              Rect.fromCenter(
                center: fitted.center,
                width: fitted.width * multiplier,
                height: fitted.height * multiplier,
              ),
            ),
          );
        }
      }
    }

    testWidgets('contained fits like BoxFit.contain, times the multiplier',
        (tester) async {
      await expectLike(tester, BoxFit.contain, PhotoViewScale.contained);
    });

    testWidgets(
        'covered fills the view like BoxFit.cover, times the multiplier',
        (tester) async {
      await expectLike(tester, BoxFit.cover, PhotoViewScale.covered);
    });

    test('they can be const', () {
      const scales = [
        PhotoViewScale.absolute(2),
        PhotoViewScale.contained(),
        PhotoViewScale.contained(0.8),
        PhotoViewScale.covered(1.5),
      ];
      expect(scales.toSet(), hasLength(4));
      expect(scales[2], same(const PhotoViewScale.contained(0.8)));
    });

    test('they can be compared', () {
      // None of these is const, so they are different objects.
      List<PhotoViewScale> create(double number) => [
            PhotoViewScale.absolute(number),
            PhotoViewScale.contained(number),
            PhotoViewScale.covered(number),
          ];
      final scales = create(0.8);
      expect(scales, create(0.8));
      expect(scales.first, isNot(same(create(0.8).first)));
      expect(
        scales.map((scale) => scale.hashCode),
        create(0.8).map((scale) => scale.hashCode),
      );
      expect({...scales, ...create(0.5), ...create(0.8)}, hasLength(6));
    });

    testWidgets('a PhotoView knows when nothing changed', (tester) async {
      var calculations = 0;
      final spy = _SpyScale(() => calculations++);
      for (final create in <PhotoViewScale Function(double)>[
        PhotoViewScale.absolute,
        PhotoViewScale.contained,
        PhotoViewScale.covered,
      ]) {
        Widget build(double number) => PhotoView.customChild(
              childSize: const Size(200, 100),
              initialScale: spy,
              minScale: create(number),
              maxScale: create(number * 4),
              child: child,
            );
        await pumpOnScreen(tester, build(0.5));
        final before = calculations;
        await pumpOnScreen(tester, build(0.5));
        expect(calculations, before);
        await pumpOnScreen(tester, build(0.6));
        expect(calculations, greaterThan(before));
      }
    });

    testWidgets('an app can write its own, for example to fit the width',
        (tester) async {
      for (final (width, height) in [(800, 100), (100, 800)]) {
        final image = await createImage(tester, width: width, height: height);
        final view = PhotoView(
          image: TestImageProvider.loaded(image),
          initialScale: const _FitWidth(),
        );
        for (final screen in const [Size(400, 300), Size(600, 200)]) {
          await pumpOnScreen(tester, view, screen: screen);
          final rect = imageRect(tester);
          expect(rect.left, moreOrLessEquals(0));
          expect(rect.width, moreOrLessEquals(screen.width));
          expect(
            rect.height,
            moreOrLessEquals(screen.width * height / width),
          );
        }
      }
    });

    /// What goes wrong when [view] is in a horizontal list.
    Future<List<Object>> errorsInList(WidgetTester tester, Widget view) async {
      final errors = <Object>[];
      final onError = FlutterError.onError;
      FlutterError.onError = (details) => errors.add(details.exception);
      await pumpOnScreen(
        tester,
        ListView(
          key: UniqueKey(),
          scrollDirection: Axis.horizontal,
          children: [view],
        ),
      );
      FlutterError.onError = onError;
      return errors;
    }

    testWidgets('an error says which scale returned something infinite',
        (tester) async {
      final initial = await errorsInList(
        tester,
        const PhotoView.customChild(
          childSize: Size(100, 100),
          initialScale: _FitWidth(),
          child: child,
        ),
      );
      // An assertion, so it is only there in debug mode.
      expect(initial.first, isAssertionError);
      expect(
        '${initial.first}',
        contains("initialScale, Instance of '_FitWidth', is Infinity"),
      );

      final min = await errorsInList(
        tester,
        const PhotoView.customChild(
          childSize: Size(100, 100),
          minScale: _FitWidth(),
          child: child,
        ),
      );
      expect(min.first, isAssertionError);
      expect(
        '${min.first}',
        contains("minScale, Instance of '_FitWidth', is Infinity"),
      );
    });

    testWidgets('only maxScale can be infinite', (tester) async {
      final errors = await errorsInList(
        tester,
        PhotoView.customChild(
          childSize: const Size(100, 100),
          maxScale: const _FitWidth(),
          controller: controller,
          child: child,
        ),
      );
      expect(errors, isEmpty);
      expect(controller.value?.maxScale, double.infinity);
      expect(controller.value?.scale, 4);
    });

    // PhotoViewComputedScale is deprecated, but it has to work.
    // ignore_for_file: deprecated_member_use_from_same_package
    testWidgets('PhotoViewComputedScale still works in a PhotoView',
        (tester) async {
      await pumpOnScreen(
        tester,
        PhotoView.customChild(
          childSize: const Size(200, 100),
          controller: controller,
          minScale: PhotoViewComputedScale.contained * 0.8,
          maxScale: PhotoViewComputedScale.covered * 1.5,
          child: child,
        ),
      );
      expect(controller.value?.minScale, moreOrLessEquals(1.6));
      expect(controller.value?.maxScale, moreOrLessEquals(6));
      await lift(tester, await pinch(tester, center, from: 300, to: 60));
      expect(childRect(tester).width, moreOrLessEquals(320));
    });

    test('PhotoViewComputedScale is a PhotoViewScale', () {
      final scale = PhotoViewComputedScale.contained * 0.8;
      expect(scale, isA<PhotoViewScale>());
      expect(
        scale.resolve(
          viewportSize: const Size(400, 300),
          childSize: const Size(200, 100),
        ),
        const PhotoViewScale.contained(0.8).resolve(
          viewportSize: const Size(400, 300),
          childSize: const Size(200, 100),
        ),
      );
    });

    testWidgets('contained * 2 * 2 is four times contained', (tester) async {
      final once = await rectAt(tester, PhotoViewComputedScale.contained);
      final twice = await rectAt(tester, PhotoViewComputedScale.contained * 2);
      final chained = await rectAt(
        tester,
        PhotoViewComputedScale.contained * 2 * 2,
      );
      expect(twice.size, once.size * 2);
      expect(chained.size, once.size * 4);
    });
  });
}

/// Fits the width of the view.
class _FitWidth extends PhotoViewScale {
  const _FitWidth();

  @override
  double resolve({required Size viewportSize, required Size childSize}) {
    return viewportSize.width / childSize.width;
  }
}

/// Tells when somebody needs its value.
class _SpyScale extends PhotoViewScale {
  const _SpyScale(this.onResolve);

  final VoidCallback onResolve;

  @override
  double resolve({required Size viewportSize, required Size childSize}) {
    onResolve();
    return 1;
  }
}

/// An image with [scale] pixels for each logical one.
class _ImageWithScale extends ImageProvider<_ImageWithScale> {
  const _ImageWithScale(this.image, this.scale);

  final ui.Image image;
  final double scale;

  @override
  Future<_ImageWithScale> obtainKey(ImageConfiguration configuration) {
    return SynchronousFuture(this);
  }

  @override
  ImageStreamCompleter loadImage(
    _ImageWithScale key,
    ImageDecoderCallback decode,
  ) {
    return OneFrameImageStreamCompleter(
      SynchronousFuture(ImageInfo(image: image.clone(), scale: scale)),
    );
  }
}

class _Chart extends StatelessWidget {
  const _Chart();

  @override
  Widget build(BuildContext context) {
    return CustomPaint(painter: _ChartPainter());
  }
}

class _ChartPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = Colors.blue;
    for (var i = 0; i < 4; i++) {
      canvas.drawRect(Rect.fromLTWH(i * 150, i * 100, 100, 400), paint);
    }
  }

  @override
  bool shouldRepaint(_ChartPainter oldDelegate) => false;
}

/// Counts its taps.
class _Counter extends StatefulWidget {
  const _Counter();

  @override
  State<_Counter> createState() => _CounterState();
}

class _CounterState extends State<_Counter> {
  int _count = 0;

  @override
  Widget build(BuildContext context) {
    return SizedBox.expand(
      key: childKey,
      child: GestureDetector(
        onTap: () => setState(() => _count++),
        child: Text('$_count'),
      ),
    );
  }
}

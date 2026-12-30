import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:photo_view/photo_view.dart';
import 'package:photo_view/src/controller/photo_view_controller.dart';

import 'helpers/pump.dart';
import 'helpers/test_image_provider.dart';

// What a controller does while its photo is loading, leaves or comes back.
void main() {
  late PhotoViewController controller;
  setUp(() => controller = PhotoViewController());

  /// Contained at a scale of 2.
  PhotoView view({Key? key}) {
    return PhotoView.customChild(
      key: key,
      childSize: const Size(200, 100),
      controller: controller,
      child: child,
    );
  }

  group('a jumpTo with a focalPoint while another image loads', () {
    /// Where the photo is if [jump] is called before the second image appears,
    /// and if it is called after that.
    Future<(Offset, Offset)> positions(
      WidgetTester tester,
      Widget Function(ImageProvider image) build, {
      required VoidCallback jump,
      Size secondScreen = const Size(400, 400),
    }) async {
      final image = await createImage(tester, width: 200, height: 100);
      final results = <Offset>[];
      for (final isLate in [false, true]) {
        controller = PhotoViewController();
        Widget screen(ImageProvider image) {
          return KeyedSubtree(key: ValueKey(isLate), child: build(image));
        }

        await pumpOnScreen(tester, screen(TestImageProvider.loaded(image)));
        final second = TestImageProvider();
        await pumpOnScreen(tester, screen(second), screen: secondScreen);
        if (!isLate) jump();
        second.completer.emitFrame(image);
        await tester.pump();
        if (isLate) jump();
        await tester.pump();
        expect(tester.takeException(), isNull);
        results.add(controller.value!.position);
      }
      return (results.first, results.last);
    }

    void zoom() {
      controller.jumpTo(scale: 8, focalPoint: const Offset(100, 60));
    }

    for (final unboundedPan in [true, false]) {
      testWidgets('is right in a list, with unboundedPan: $unboundedPan',
          (tester) async {
        final (before, after) = await positions(
          tester,
          (image) => ListView(
            children: [
              PhotoView(
                image: image,
                controller: controller,
                unboundedPan: unboundedPan,
              ),
            ],
          ),
          jump: zoom,
        );
        expect(before.isFinite, isTrue);
        expect(before.dx, after.dx);
      });
    }

    testWidgets('is right with a viewportSize', (tester) async {
      final (before, after) = await positions(
        tester,
        (image) => PhotoView(
          image: image,
          controller: controller,
          viewportSize: const Size(200, 200),
        ),
        jump: zoom,
      );
      expect(before, after);
    });

    testWidgets('is right on a screen that was turned', (tester) async {
      final (before, after) = await positions(
        tester,
        (image) => PhotoView(image: image, controller: controller),
        jump: zoom,
        secondScreen: const Size(800, 400),
      );
      expect(before, after);
    });
  });

  testWidgets('each call starts where the limits leave the one before',
      (tester) async {
    final results = <PhotoViewMetrics>[];
    for (final isLate in [false, true]) {
      controller = PhotoViewController();
      void move() => controller
        ..jumpTo(scale: 4, position: const Offset(9999, 0))
        ..jumpTo(scale: 8, focalPoint: const Offset(100, 60));
      if (!isLate) move();
      await pumpOnScreen(tester, view(key: ValueKey(isLate)));
      if (isLate) move();
      await tester.pump();
      results.add(controller.value!);
    }
    expect(results.first, results.last);
  });

  testWidgets('a reset leaves nothing of the calls before', (tester) async {
    await pumpOnScreen(tester, view());
    await pumpOnScreen(tester, const SizedBox());
    controller
      ..jumpTo(scale: 4, focalPoint: Offset.zero)
      ..jumpTo(scale: 6, focalPoint: const Offset(100, 0))
      ..reset();
    expect(controller.pendingMoves, hasLength(1));
    await pumpOnScreen(tester, view());
    expect(controller.value!.scale, 2);
  });

  testWidgets('jumpTo calls without a view are kept as one', (tester) async {
    await pumpOnScreen(tester, view());
    await pumpOnScreen(tester, const SizedBox());
    for (var i = 1; i <= 100; i++) {
      controller.jumpTo(rotation: i / 100);
    }
    controller
      ..jumpTo(position: const Offset(300, 0))
      ..jumpTo(scale: 8);
    expect(controller.pendingMoves, hasLength(1));
    await pumpOnScreen(tester, view());
    await tester.pump();
    expect(controller.value!.rotation, 1);
    expect(controller.value!.scale, 8);
    expect(controller.value!.position.dx, 300);
  });

  testWidgets('listeners hear when the limits undo a call', (tester) async {
    final image = await createImage(tester, width: 200, height: 100);
    Widget screen(ImageProvider image) => Column(
          children: [
            ValueListenableBuilder(
              valueListenable: controller,
              builder: (context, metrics, _) => Text('${metrics?.scale}'),
            ),
            Expanded(
              child: PhotoView(
                image: image,
                controller: controller,
                maxScale: const PhotoViewScale.absolute(8),
              ),
            ),
          ],
        );
    await pumpOnScreen(tester, screen(TestImageProvider.loaded(image)));
    controller.jumpTo(scale: 8);
    await tester.pump();
    final second = TestImageProvider();
    await pumpOnScreen(tester, screen(second));
    controller.jumpTo(scale: 10);
    second.completer.emitFrame(image);
    await tester.pumpAndSettle();
    expect(controller.value!.scale, 8);
    expect(find.text('8.0'), findsOneWidget);
  });

  group('during an animation', () {
    /// Starts an animation from a scale of 2 to 6, and returns in the middle.
    Future<void> animateHalfway(WidgetTester tester) async {
      controller.animateTo(scale: 6).ignore();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      expect(controller.value!.scale, inExclusiveRange(2, 6));
    }

    testWidgets('a view with a GlobalKey can move in the tree', (tester) async {
      final key = GlobalKey();
      final scales = <double>[];
      await pumpOnScreen(tester, Material(child: view(key: key)));
      controller.addListener(() => scales.add(controller.value!.scale));
      await animateHalfway(tester);
      await pumpOnScreen(tester, view(key: key));
      await tester.pumpAndSettle(const Duration(milliseconds: 16));
      expect(scales.last, 6);
      expect(scales, [...scales]..sort(), reason: 'it only grows');
    });

    testWidgets('the app can dispose of the controller', (tester) async {
      await pumpOnScreen(tester, view());
      await animateHalfway(tester);
      controller.dispose();
      await pumpOnScreen(
        tester,
        const PhotoView.customChild(childSize: Size(200, 100), child: child),
      );
      await tester.pumpAndSettle();
      expect(childRect(tester).width, moreOrLessEquals(1200));
    });

    testWidgets('a view that is built first can take the controller',
        (tester) async {
      Widget screen({required bool isUp}) => Column(
            children: [
              Expanded(child: isUp ? view() : const SizedBox()),
              Expanded(child: isUp ? const SizedBox() : view()),
            ],
          );
      await pumpOnScreen(tester, screen(isUp: false));
      await animateHalfway(tester);
      await pumpOnScreen(tester, screen(isUp: true));
      await tester.pumpAndSettle();
      expect(controller.value!.scale, 6);
    });
  });

  for (final isInitial in [false, true]) {
    testWidgets(
        'a jumpTo to a scale keeps the position that was asked for before, '
        'with initialPosition: $isInitial', (tester) async {
      const position = Offset(100, 0);
      final controller = PhotoViewController(
        initialPosition: isInitial ? position : Offset.zero,
      );
      addTearDown(controller.dispose);
      if (!isInitial) controller.jumpTo(position: position);
      controller.jumpTo(scale: 6);
      await pumpOnScreen(
        tester,
        PhotoView.customChild(
          controller: controller,
          childSize: const Size(200, 100),
          child: child,
        ),
      );
      expect(controller.value!.scale, 6);
      // At this scale the limit is 400.
      expect(controller.value!.position, position);
    });
  }

  testWidgets('two controllers can follow each other while their images load',
      (tester) async {
    final left = PhotoViewController();
    final right = PhotoViewController();
    addTearDown(left.dispose);
    addTearDown(right.dispose);
    final image = await createImage(tester, width: 200, height: 100);
    Widget screen(ImageProvider first, ImageProvider second) => Row(
          children: [
            Expanded(child: PhotoView(image: first, controller: left)),
            Expanded(child: PhotoView(image: second, controller: right)),
          ],
        );
    await pumpOnScreen(
      tester,
      screen(TestImageProvider.loaded(image), TestImageProvider.loaded(image)),
    );
    void follow(PhotoViewController from, PhotoViewController to) {
      from.addListener(() {
        final metrics = from.value!;
        to.jumpTo(
          scale: metrics.scale,
          position: metrics.position,
          rotation: metrics.rotation,
        );
      });
    }

    follow(left, right);
    follow(right, left);
    // While both are shown, it stops as soon as they agree.
    left.jumpTo(scale: 4);
    expect(right.value!.scale, 4);
    expect(tester.takeException(), isNull);

    // The next pair of photos loads, and they start again.
    await pumpOnScreen(
      tester,
      screen(TestImageProvider(), TestImageProvider()),
    );
    left.reset();
    expect(tester.takeException(), isNull);
  });

  testWidgets('listeners do not hear a call that changes nothing',
      (tester) async {
    final controller = PhotoViewController();
    addTearDown(controller.dispose);
    await pumpOnScreen(
      tester,
      PhotoView.customChild(controller: controller, child: child),
    );
    controller.reset();
    var calls = 0;
    controller
      ..addListener(() => calls++)
      ..reset();
    expect(calls, 0, reason: 'while it is shown');
    await pumpOnScreen(tester, const SizedBox());
    final before = controller.value;
    controller.reset();
    expect(controller.value, before);
    expect(calls, 0, reason: 'while it is not shown');
  });

  testWidgets('a reset() while the photo moves in the tree is not lost',
      (tester) async {
    final controller = PhotoViewController();
    addTearDown(controller.dispose);
    final photo = PhotoView.customChild(
      key: GlobalKey(),
      controller: controller,
      childSize: const Size(200, 100),
      child: child,
    );
    await pumpOnScreen(tester, Material(child: photo));
    controller.jumpTo(scale: 6);
    await tester.pump();
    expect(childRect(tester).width, 1200);

    await pumpOnScreen(
      tester,
      _FullScreen(controller: controller, child: photo),
    );
    await tester.pumpAndSettle();
    expect(controller.value!.scale, 2);
    expect(childRect(tester).width, 400);
  });

  for (final scale in [6.0, 20.0]) {
    testWidgets(
        'a photo can start zoomed at a focalPoint, with a scale of $scale',
        (tester) async {
      const point = Offset(300, 200);
      final controller = PhotoViewController()
        ..jumpTo(scale: scale, focalPoint: point);
      addTearDown(controller.dispose);
      await pumpOnScreen(
        tester,
        PhotoView.customChild(
          controller: controller,
          childSize: const Size(200, 100),
          maxScale: const PhotoViewScale.absolute(6),
          child: child,
        ),
      );
      final metrics = controller.value!;
      expect(metrics.scale, 6);
      // What is there when nothing is zoomed. The limits allow it: the
      // position is -200, and it can go to -400.
      expect(metrics.localToChild(point), const Offset(150, 50));
    });
  }

  testWidgets('a view of another size shows the same part of the photo',
      (tester) async {
    final controller = PhotoViewController();
    addTearDown(controller.dispose);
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
    controller.jumpTo(position: const Offset(-300, 0));
    await pumpOnScreen(tester, const SizedBox());
    await pumpOnScreen(tester, view(200));
    expect(controller.value!.scale, 0.5);
    expect(controller.value!.position, const Offset(-150, 0));
  });

  testWidgets(
      'an animateTo that ends without a view is at its focalPoint with '
      'shrinkWrap', (tester) async {
    final controller = PhotoViewController();
    addTearDown(controller.dispose);
    final view = Align(
      alignment: Alignment.topLeft,
      child: PhotoView.customChild(
        controller: controller,
        childSize: const Size(200, 200),
        initialScale: const PhotoViewScale.absolute(1),
        shrinkWrap: true,
        child: child,
      ),
    );
    await pumpOnScreen(tester, view);
    const point = Offset(120, 80);
    final before = controller.value!.localToChild(point);
    controller.animateTo(scale: 4, focalPoint: point).ignore();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    await pumpOnScreen(tester, const SizedBox());
    await pumpOnScreen(tester, view);
    expect(controller.value!.scale, 4);
    expect(
      controller.value!.localToChild(point),
      within<Offset>(distance: 0.01, from: before),
    );
  });
}

/// A screen that starts with the whole photo.
class _FullScreen extends StatefulWidget {
  const _FullScreen({required this.controller, required this.child});

  final PhotoViewController controller;
  final Widget child;

  @override
  State<_FullScreen> createState() => _FullScreenState();
}

class _FullScreenState extends State<_FullScreen> {
  @override
  void initState() {
    super.initState();
    widget.controller.reset();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

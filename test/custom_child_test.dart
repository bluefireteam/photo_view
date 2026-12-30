import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:photo_view/photo_view.dart';

import 'helpers/pump.dart';
import 'helpers/test_image_provider.dart';

const center = Offset(200, 200);

void main() {
  late PhotoViewController controller;
  setUp(() => controller = PhotoViewController());

  tearDown(() => controller.dispose());

  testWidgets('a custom child that changes its size keeps its scale',
      (tester) async {
    Widget view(double side) => PhotoView.customChild(
          childSize: Size.square(side),
          controller: controller,
          child: child,
        );
    await pumpOnScreen(tester, view(100));
    controller.jumpTo(scale: 8);
    await pumpOnScreen(tester, view(1000));
    expect(controller.value?.scale, 8);
    expect(childRect(tester).width, 8000);
  });

  testWidgets('a child that is bigger than the view can be touched everywhere',
      (tester) async {
    final arrived = <Offset>[];
    await pumpOnScreen(
      tester,
      PhotoView.customChild(
        childSize: const Size(1600, 1600),
        controller: controller,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (details) => arrived.add(details.globalPosition),
          child: child,
        ),
      ),
    );
    expect(controller.value?.scale, 0.25);
    final points = [
      for (var x = 20.0; x < 400; x += 40)
        for (var y = 20.0; y < 400; y += 40) Offset(x, y),
    ];
    for (final point in points) {
      final gesture = await tester.startGesture(point);
      await tester.pump(kPressTimeout * 2);
      await gesture.up();
      await tester.pumpAndSettle(kDoubleTapTimeout);
    }
    expect(points, hasLength(100));
    expect(arrived, points);
  });

  testWidgets('without a childSize, contained and covered are the same',
      (tester) async {
    for (final scale in const [
      PhotoViewScale.contained(),
      PhotoViewScale.covered(),
    ]) {
      await pumpOnScreen(
        tester,
        PhotoView.customChild(
          key: ValueKey(scale),
          initialScale: scale,
          child: child,
        ),
        screen: const Size(400, 700),
      );
      expect(childRect(tester), const Rect.fromLTWH(0, 0, 400, 700));
    }
  });

  testWidgets('without a childSize, a double tap has nothing to zoom to',
      (tester) async {
    await pumpOnScreen(
      tester,
      PhotoView.customChild(controller: controller, child: child),
      screen: const Size(400, 700),
    );
    var moves = 0;
    controller.addListener(() => moves++);
    await doubleTapAt(tester, center);
    expect(moves, 0);
    expect(controller.value?.scale, 1);
  });

  testWidgets('without a childSize, a pinch works', (tester) async {
    await pumpOnScreen(
      tester,
      PhotoView.customChild(controller: controller, child: child),
      screen: const Size(400, 700),
    );
    await lift(tester, await pinch(tester, center));
    expect(controller.value?.scale, moreOrLessEquals(2));
    expect(childRect(tester).size, const Size(800, 1400));
  });

  testWidgets('a tap outside of the photo can close it, with deferToChild',
      (tester) async {
    final image = await createImage(tester, width: 200, height: 100);
    final taps = <String>[];
    await pumpOnScreen(
      tester,
      GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => taps.add('behind'),
        child: Stack(
          children: [
            PhotoViewCallbacks(
              onTapUp: (_) => taps.add('photo'),
              child: PhotoView(
                image: TestImageProvider.loaded(image),
                hitTestBehavior: HitTestBehavior.deferToChild,
              ),
            ),
          ],
        ),
      ),
    );
    // The photo goes from 100 to 300, vertically.
    for (final y in [20.0, 200.0, 380.0]) {
      await tester.tapAt(Offset(200, y));
      await tester.pumpAndSettle(kDoubleTapTimeout);
    }
    expect(taps, ['behind', 'photo', 'behind']);
  });
}

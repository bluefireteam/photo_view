import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:photo_view/photo_view.dart';

import 'helpers/pump.dart';

const center = Offset(200, 200);

void main() {
  late PhotoViewController controller;
  setUp(() => controller = PhotoViewController());

  tearDown(() => controller.dispose());

  testWidgets('an animation never goes past the edge of the photo',
      (tester) async {
    await pumpOnScreen(
      tester,
      PhotoView.customChild(
        childSize: const Size(200, 100),
        controller: controller,
        child: child,
      ),
    );
    // Halfway, a photo that does not fill the view yet has no place to go.
    controller.animateTo(scale: 8, position: const Offset(600, 200)).ignore();
    var frames = 0;
    do {
      await tester.pump(const Duration(milliseconds: 16));
      final rect = childRect(tester);
      expect(rect.left, lessThanOrEqualTo(0.001));
      expect(rect.right, greaterThanOrEqualTo(399.999));
      if (rect.height > 400) {
        expect(rect.top, lessThanOrEqualTo(0.001));
        expect(rect.bottom, greaterThanOrEqualTo(399.999));
      } else {
        expect(rect.center.dy, moreOrLessEquals(200));
      }
      frames++;
    } while (tester.hasRunningAnimations);
    expect(frames, greaterThan(10));
    expect(controller.value?.position, const Offset(600, 200));
  });

  testWidgets(
      'an animation without space gets to its end when there is space again',
      (tester) async {
    Widget sized(double side) => Center(
          child: SizedBox.square(
            dimension: side,
            child: PhotoView.customChild(
              childSize: const Size(200, 200),
              controller: controller,
              child: child,
            ),
          ),
        );
    await pumpOnScreen(tester, sized(400));
    controller
        .animateTo(scale: 6, position: const Offset(150, 100), rotation: 1)
        .ignore();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(controller.value?.scale, inExclusiveRange(2, 6));
    await pumpOnScreen(tester, sized(0));
    await tester.pump(const Duration(seconds: 1));
    await pumpOnScreen(tester, sized(400));
    expect(controller.value?.scale, 6);
    expect(controller.value?.position, const Offset(150, 100));
    expect(controller.value?.rotation, 1);
  });
}

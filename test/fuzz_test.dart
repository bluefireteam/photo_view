// Does random things to a PhotoView, and checks what must always be true.
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:photo_view/photo_view.dart';
import 'package:photo_view/src/controller/photo_view_geometry.dart';
import 'package:photo_view/src/view/photo_view_viewport.dart';

import 'helpers/pump.dart';

void main() {
  for (var seed = 0; seed < 40; seed++) {
    testWidgets('seed $seed', (tester) async {
      final random = math.Random(seed);
      T any<T>(List<T> values) => values[random.nextInt(values.length)];
      Offset anyPoint([double side = 400]) =>
          Offset(random.nextDouble() * side, random.nextDouble() * side);

      final controller = PhotoViewController();
      final alignment = any([
        Alignment.center,
        Alignment.topLeft,
        Alignment.bottomRight,
        const Alignment(0.3, -0.7),
      ]);
      final isInGallery = random.nextBool();
      final rotateEnabled = random.nextBool();
      final strictScale = random.nextBool();
      final shrinkWrap = random.nextBool();
      final straightens = random.nextBool();
      var isLocked = false;
      var isDragging = false;
      var lastState = PhotoViewScaleState.initial;
      var childSize = const Size(300, 200);
      PhotoViewMetrics? lastTold;

      Object? lastView;
      void check(PhotoViewTransformNotification notification) {
        final metrics = notification.metrics;
        // A view that appears does not tell its scale state.
        if (notification.context != lastView) lastState = metrics.scaleState;
        lastView = notification.context;
        lastTold = metrics;
        expect(metrics.scale.isFinite, isTrue);
        expect(metrics.position.isFinite, isTrue);
        expect(metrics.minScale, lessThanOrEqualTo(metrics.initialScale));
        expect(metrics.initialScale, lessThanOrEqualTo(metrics.maxScale));
        expect(
          metrics.clamp(metrics.position),
          within<Offset>(distance: 0.01, from: metrics.position),
          reason: 'there is never a gap',
        );
        if (strictScale && isDragging) {
          expect(
            metrics.scale,
            inInclusiveRange(metrics.minScale - 1e-9, metrics.maxScale + 1e-9),
          );
        }
      }

      Future<void> show() async {
        final view = PhotoViewCallbacks(
          // Fingers may catch an animation that is still coming back to the
          // limits. Then the content comes back when they leave.
          onScaleStart: (n) => isDragging =
              n.metrics.clampScale(n.metrics.scale) == n.metrics.scale,
          onScaleEnd: (n) {
            isDragging = false;
            if (straightens) n.controller.animateTo(rotation: 0);
          },
          onTransformChanged: check,
          onScaleStateChanged: (n) {
            expect(n.previousScaleState, lastState);
            expect(n.scaleState, isNot(lastState));
            lastState = n.scaleState;
          },
          child: PhotoView.customChild(
            controller: controller,
            childSize: childSize,
            minScale: const PhotoViewScale.contained(0.8),
            maxScale: const PhotoViewScale.covered(3),
            alignment: alignment,
            rotateEnabled: rotateEnabled && !isLocked,
            panEnabled: !isLocked,
            scaleEnabled: !isLocked,
            strictScale: strictScale,
            shrinkWrap: shrinkWrap,
            child: child,
          ),
        );
        await tester.pumpWidget(
          MaterialApp(
            home: isInGallery
                ? PhotoViewGallery(children: [view, const SizedBox()])
                : Center(child: view),
          ),
        );
      }

      setScreenSize(tester, const Size(400, 400));
      await show();
      for (var step = 0; step < 25; step++) {
        switch (random.nextInt(10)) {
          case 0:
            setScreenSize(
              tester,
              Size(200 + random.nextDouble() * 400, 300),
            );
            await tester.pump();
          case 1:
            childSize =
                any(const [Size(300, 200), Size(50, 80), Size(2000, 9)]);
            await show();
          case 2:
            controller.jumpTo(
              // It may go past the limits, but that is not for this test.
              scale: controller.value?.clampScale(random.nextDouble() * 5),
              focalPoint: anyPoint(),
            );
          case 3:
            controller.animateTo(
              position: anyPoint(),
              rotation: random.nextDouble() * 4,
            );
          case 4:
            controller.animateToScaleState(
              any(const [
                PhotoViewScaleState.initial,
                PhotoViewScaleState.covering,
                PhotoViewScaleState.originalSize,
              ]),
            );
          case 5:
            await doubleTapAt(tester, const Offset(100, 100));
          case 6:
            await tester.flingFrom(
              const Offset(100, 100),
              Offset(random.nextDouble() * 80 - 40, 60),
              2000,
            );
          case 7:
            final fingers = [
              await tester.startGesture(anyPoint(200)),
              await tester.startGesture(anyPoint(200)),
            ];
            for (var i = 0; i < 10; i++) {
              await any(fingers).moveBy(anyPoint(60) - const Offset(30, 30));
              await tester.pump(const Duration(milliseconds: 8));
            }
            await any([
              () async {},
              // The app turns the gestures off under the fingers.
              () {
                isLocked = true;
                return show();
              },
              // The last finger stays a bit longer.
              () async {
                await fingers.removeAt(0).up();
                await tester.pump(Duration(milliseconds: random.nextInt(400)));
                await fingers.first.moveBy(const Offset(5, 0));
                await tester.pump();
              },
            ])();
            for (final finger in fingers) {
              await finger.up();
            }
          case 8:
            isLocked = !isLocked;
            await show();
          case 9:
            // For example, a panel takes all the space and gives it back.
            setScreenSize(tester, const Size(400, 0));
            await tester.pump();
            setScreenSize(tester, const Size(400, 400));
            await tester.pump();
        }
        await tester.pump(Duration(milliseconds: random.nextInt(200)));
        expect(tester.takeException(), isNull);
      }

      await tester.pumpAndSettle();
      await tester.pump(kDoubleTapTimeout);
      // The gallery may show the other page now.
      if (find.byKey(childKey).evaluate().isEmpty) return;
      final value = controller.value!;
      expect(lastTold, value, reason: 'everybody knows how it ended');
      expect(lastState, value.scaleState);
      expect(
        value.scale,
        inInclusiveRange(value.minScale - 1e-9, value.maxScale + 1e-9),
        reason: 'the fingers never leave it past the limits',
      );
      final box = tester.renderObject<RenderBox>(find.byKey(childKey));
      final view = tester.renderObject<RenderBox>(find.byType(PhotoView));
      expect(
        box.localToGlobal(const Offset(5, 5), ancestor: view),
        within<Offset>(
          distance: 1e-3,
          from: value.childToLocal(const Offset(5, 5)),
        ),
        reason: 'it is where it says',
      );
      final viewport = tester.renderObject(find.byType(PhotoViewViewport));
      final clip = viewport.debugLayer!.firstChild! as ClipRectLayer;
      final painted = clip.firstChild! as TransformLayer;
      expect(painted.transform, value.transform, reason: 'it is painted there');
    });
  }
}

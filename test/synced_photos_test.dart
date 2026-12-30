import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:photo_view/photo_view.dart';

import 'helpers/pump.dart';
import 'helpers/test_image_provider.dart';

// The two photos in sync of MIGRATION.md.
void main() {
  final left = PhotoViewController();
  final right = PhotoViewController();
  var isSyncing = false;

  Widget synced(
    ImageProvider image,
    PhotoViewController mine,
    PhotoViewController other,
  ) {
    return PhotoViewCallbacks(
      // Stops the other photo if it is still moving.
      onScaleStart: (notification) => other.jumpTo(),
      onTransformChanged: (notification) {
        final PhotoViewMetrics(:scale, :position, :rotation) =
            notification.metrics;
        final isInSync = other.value?.scale == scale &&
            other.value?.position == position &&
            other.value?.rotation == rotation;
        // This movement can also come from the other photo.
        if (isInSync || isSyncing) return;
        isSyncing = true;
        other.jumpTo(scale: scale, position: position, rotation: rotation);
        isSyncing = false;
      },
      child: PhotoView(image: image, controller: mine),
    );
  }

  Future<void> pumpPhotos(
    WidgetTester tester, {
    ImageProvider? rightImage,
    bool hidesAppBar = false,
  }) async {
    final image = TestImageProvider.loaded(
      await createImage(tester, width: 200, height: 100),
    );
    left.reset();
    right.reset();
    var isAppBarVisible = true;
    await pumpOnScreen(
      tester,
      StatefulBuilder(
        builder: (context, setState) => PhotoViewCallbacks(
          onScaleStateChanged: (notification) {
            setState(() => isAppBarVisible = !notification.isZoomedIn);
          },
          child: Scaffold(
            appBar: hidesAppBar && isAppBarVisible
                ? AppBar(toolbarHeight: 50)
                : null,
            body: Row(
              children: [
                Expanded(child: synced(image, left, right)),
                Expanded(child: synced(rightImage ?? image, right, left)),
              ],
            ),
          ),
        ),
      ),
      screen: const Size(800, 450),
    );
    await tester.pump();
  }

  for (final hidesAppBar in [false, true]) {
    group('with an app bar that hides: $hidesAppBar,', () {
      for (final (name, center) in [
        ('left', const Offset(200, 250)),
        ('right', const Offset(600, 250)),
      ]) {
        testWidgets('a pinch on the $name photo zooms both', (tester) async {
          await pumpPhotos(tester, hidesAppBar: hidesAppBar);
          final fingers = await pinch(tester, center, to: 300);
          expect(find.byType(AppBar), findsNothing);
          expect(left.value!.scale, moreOrLessEquals(6, epsilon: 0.01));
          expect(right.value!.scale, left.value!.scale);
          await lift(tester, fingers);
          expect(right.value!.position, left.value!.position);
        });

        testWidgets('a double tap on the $name photo zooms both',
            (tester) async {
          await pumpPhotos(tester, hidesAppBar: hidesAppBar);
          await doubleTapAt(tester, center);
          expect(left.value!.scale, 4.5);
          expect(right.value!.scale, 4.5);
          await doubleTapAt(tester, center);
          await doubleTapAt(tester, center);
          expect(right.value!.scale, left.value!.scale);
        });
      }
    });
  }

  testWidgets('a finger gets a photo while the other one flings',
      (tester) async {
    await pumpPhotos(tester);
    left.jumpTo(scale: 8);
    await tester.pump();
    await tester.flingFrom(const Offset(200, 200), const Offset(-60, 0), 1500);
    await tester.pump(const Duration(milliseconds: 16));
    final finger = await tester.startGesture(const Offset(600, 200));
    await finger.moveBy(const Offset(20, 0));
    final start = right.value!.position.dx;
    for (var i = 0; i < 20; i++) {
      await finger.moveBy(const Offset(10, 0));
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(right.value!.position.dx, start + 200);
    expect(left.value!.position, right.value!.position);
    await lift(tester, [finger]);
  });

  testWidgets('a photo that loads during a pinch does not stop it',
      (tester) async {
    final slow = TestImageProvider();
    await pumpPhotos(tester, rightImage: slow);
    final fingers = await pinch(tester, const Offset(200, 200));
    slow.completer
        .emitFrame(await createImage(tester, width: 200, height: 100));
    await tester.pump();
    await tester.pump();
    await fingers.first.moveBy(const Offset(-50, 0));
    await fingers.last.moveBy(const Offset(50, 0));
    await tester.pump();
    expect(left.value!.scale, moreOrLessEquals(6));
    expect(right.value!.scale, left.value!.scale);
    await lift(tester, fingers);
  });
}

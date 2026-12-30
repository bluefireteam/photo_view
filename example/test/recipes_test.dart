import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:photo_view/photo_view.dart';
import 'package:photo_view_example/screens/recipes/double_tap_recipe.dart';
import 'package:photo_view_example/screens/recipes/endless_recipe.dart';
import 'package:photo_view_example/screens/recipes/fling_recipe.dart';
import 'package:photo_view_example/screens/recipes/gap_recipe.dart';
import 'package:photo_view_example/screens/recipes/instant_buttons_recipe.dart';
import 'package:photo_view_example/screens/recipes/long_press_recipe.dart';
import 'package:photo_view_example/screens/recipes/mouse_wheel_recipe.dart';
import 'package:photo_view_example/screens/recipes/scale_down_recipe.dart';
import 'package:photo_view_example/screens/recipes/spring_back_recipe.dart';

const _portrait = Size(390, 844);
const _landscape = Size(844, 390);
const _assets = [
  'assets/large-image.jpg',
  'assets/small-image.jpg',
  'assets/gallery1.jpg',
  'assets/gallery2.jpg',
  'assets/gallery3.jpg',
];

void main() {
  /// The latest metrics of each [PhotoView], the last one that moved at the
  /// end.
  final moved = <PhotoViewController, PhotoViewMetrics>{};

  PhotoViewMetrics metrics() => moved.values.last;

  Future<void> pumpRecipe(
    WidgetTester tester,
    Widget recipe, {
    Size screen = _portrait,
    double textScale = 1,
  }) async {
    tester.view
      ..physicalSize = screen
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(fontFamily: 'PTSans'),
        home: MediaQuery(
          data: MediaQueryData(
            size: screen,
            textScaler: TextScaler.linear(textScale),
          ),
          child: NotificationListener<PhotoViewTransformNotification>(
            onNotification: (notification) {
              moved
                ..remove(notification.controller)
                ..[notification.controller] = notification.metrics;
              return false;
            },
            child: recipe,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  setUp(moved.clear);

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    // The letters of the default font for tests are much wider.
    final loader = FontLoader('PTSans')
      ..addFont(rootBundle.load('assets/fonts/ptasans-regular.ttf'));
    await loader.load();
  });

  /// Images only load in real time, so they have to be there before.
  Future<void> loadImages(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    final context = tester.element(find.byType(SizedBox));
    await tester.runAsync(
      () => Future.wait([
        for (final asset in _assets) precacheImage(AssetImage(asset), context),
      ]),
    );
  }

  Future<void> doubleTapAt(WidgetTester tester, Offset position) async {
    await tester.tapAt(position);
    await tester.pump(const Duration(milliseconds: 60));
    await tester.tapAt(position);
    await tester.pumpAndSettle();
    await tester.pump(kDoubleTapTimeout);
  }

  /// Moves two fingers at [center] until their distance is [to], in frames of
  /// 8 milliseconds.
  Future<(TestGesture, TestGesture)> pinch(
    WidgetTester tester,
    Offset center, {
    double from = 60,
    double to = 180,
    int steps = 20,
  }) async {
    final left = await tester.startGesture(center - Offset(from / 2, 0));
    final right = await tester.startGesture(center + Offset(from / 2, 0));
    for (var i = 1; i <= steps; i++) {
      final half = Offset((from + (to - from) * i / steps) / 2, 0);
      final time = Duration(milliseconds: 8 * i);
      await left.moveTo(center - half, timeStamp: time);
      await right.moveTo(center + half, timeStamp: time);
      await tester.pump(const Duration(milliseconds: 8));
    }
    return (left, right);
  }

  testWidgets('a double tap zooms at the finger', (tester) async {
    await loadImages(tester);
    await pumpRecipe(tester, const DoubleTapRecipe());
    final view = tester.getRect(find.byType(PhotoView));
    final start = metrics();
    final finger = view.center + const Offset(100, 20);
    final point = start.localToChild(finger - view.topLeft);

    await doubleTapAt(tester, finger);
    expect(metrics().scale, moreOrLessEquals(start.initialScale * 3));
    expect(
      metrics().childToLocal(point).dx,
      moreOrLessEquals((finger - view.topLeft).dx, epsilon: 0.01),
    );

    await doubleTapAt(tester, finger);
    expect(metrics().scale, start.scale);
    expect(metrics().position, Offset.zero);
  });

  testWidgets('a long press opens a menu, zoomed or not', (tester) async {
    await loadImages(tester);
    await pumpRecipe(tester, const LongPressRecipe());
    final center = tester.getCenter(find.byType(PhotoView));

    await tester.longPressAt(center);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save photo 1'));
    await tester.pumpAndSettle();
    expect(find.text('Save photo 1'), findsNothing);

    // The other gestures still work.
    await doubleTapAt(tester, center);
    expect(metrics().isZoomedIn, isTrue);
    await tester.longPressAt(center);
    await tester.pumpAndSettle();
    expect(find.text('Save photo 1'), findsOneWidget);
  });

  testWidgets('a photo of the feed goes back when the fingers leave',
      (tester) async {
    await loadImages(tester);
    await pumpRecipe(tester, const SpringBackRecipe());
    final center = tester.getCenter(find.byType(PhotoView).first);
    final start = metrics();

    final (left, right) = await pinch(tester, center);
    expect(metrics().scale, greaterThan(metrics().initialScale * 2.5));
    await left.up();
    await right.up();
    await tester.pumpAndSettle();
    expect(metrics().scale, metrics().initialScale);
    expect(metrics().position, Offset.zero);
    expect(start.position, Offset.zero);

    // One finger scrolls the list.
    final before = tester.getTopLeft(find.byType(PhotoView).first);
    await tester.dragFrom(center, const Offset(0, -100));
    await tester.pumpAndSettle();
    final after = tester.getTopLeft(find.byType(PhotoView).first);
    expect(after.dy, lessThan(before.dy - 50));
  });

  group('a fling', () {
    Future<double> fling(WidgetTester tester, double velocity) async {
      await pumpRecipe(tester, FlingRecipe(key: UniqueKey()));
      final center = tester.getCenter(find.byType(PhotoView));
      await tester.flingFrom(center, const Offset(50, 0), velocity);
      await tester.pumpAndSettle();
      return metrics().position.dx;
    }

    testWidgets('goes further if it is faster', (tester) async {
      await loadImages(tester);
      final slow = await fling(tester, 500);
      final fast = await fling(tester, 2000);
      expect(slow, greaterThan(100));
      expect(fast, greaterThan(slow + 200));
    });

    testWidgets('is not the end of a pinch', (tester) async {
      await loadImages(tester);
      await pumpRecipe(tester, const FlingRecipe());
      final center = tester.getCenter(find.byType(PhotoView));
      final (left, right) =
          await pinch(tester, center, from: 100, to: 150, steps: 6);
      final x = metrics().position.dx;
      await left.up(timeStamp: const Duration(milliseconds: 49));
      for (var i = 1; i <= 2; i++) {
        await right.moveBy(
          const Offset(8, 0),
          timeStamp: Duration(milliseconds: 49 + 5 * i),
        );
      }
      await right.up(timeStamp: const Duration(milliseconds: 60));
      await tester.pumpAndSettle();
      expect(metrics().position.dx, moreOrLessEquals(x, epsilon: 30));
    });

    testWidgets('does not keep a photo out of its limits', (tester) async {
      await loadImages(tester);
      await pumpRecipe(tester, const FlingRecipe());
      final center = tester.getCenter(find.byType(PhotoView));
      final (left, right) = await pinch(tester, center, from: 40, to: 360);
      expect(metrics().scale, greaterThan(metrics().maxScale));
      await left.up();
      await right.up();
      await tester.pumpAndSettle();
      expect(metrics().scale, moreOrLessEquals(metrics().maxScale));
    });
  });

  testWidgets('the mouse wheel zooms at the pointer', (tester) async {
    await loadImages(tester);
    await pumpRecipe(tester, const MouseWheelRecipe());
    final view = tester.getRect(find.byType(PhotoView));
    final start = metrics();
    final pointer = view.center + const Offset(80, 10);
    final point = start.localToChild(pointer - view.topLeft);
    final mouse = TestPointer(1, PointerDeviceKind.mouse)..hover(pointer);

    await tester.sendEventToBinding(mouse.scroll(const Offset(0, -240)));
    await tester.pump();
    expect(metrics().scale, greaterThan(start.scale * 3));
    expect(
      metrics().childToLocal(point).dx,
      moreOrLessEquals((pointer - view.topLeft).dx, epsilon: 0.01),
    );

    await tester.sendEventToBinding(mouse.scroll(const Offset(0, 5000)));
    await tester.pump();
    expect(metrics().scale, metrics().minScale);
  });

  testWidgets('the gap is only there while swiping', (tester) async {
    await loadImages(tester);
    await pumpRecipe(tester, const GapRecipe());
    Rect photo(int page) =>
        tester.getRect(find.byType(PhotoView, skipOffstage: false).at(page));
    expect(photo(0).left, 0);
    expect(photo(0).right, _portrait.width);

    final finger = await tester.startGesture(const Offset(300, 500));
    for (var i = 0; i < 10; i++) {
      await finger.moveBy(const Offset(-20, 0));
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(photo(1).left - photo(0).right, 20);
    await finger.up();
    await tester.pumpAndSettle();
    expect(tester.getRect(find.byType(PhotoView)).left, 0);

    // The phone is turned.
    await pumpRecipe(tester, const GapRecipe(), screen: _landscape);
    final turned = tester.getRect(find.byType(PhotoView));
    expect(turned.left, 0);
    expect(turned.right, _landscape.width);
  });

  testWidgets('the endless gallery goes to both sides', (tester) async {
    await loadImages(tester);
    await pumpRecipe(tester, const EndlessRecipe());
    final seen = <String?>[];
    Future<void> swipe(double distance) async {
      await tester.dragFrom(const Offset(195, 500), Offset(distance, 0));
      await tester.pumpAndSettle();
      seen.add(tester.widget<Text>(find.textContaining(' of 3')).data);
    }

    expect(find.text('Photo 1 of 3'), findsOneWidget);
    await swipe(300);
    await swipe(300);
    for (var i = 0; i < 3; i++) {
      await swipe(-300);
    }
    expect(seen, [
      'Photo 3 of 3',
      'Photo 2 of 3',
      'Photo 3 of 3',
      'Photo 1 of 3',
      'Photo 2 of 3',
    ]);
  });

  testWidgets('a small photo is only stretched on request', (tester) async {
    await loadImages(tester);
    await pumpRecipe(tester, const ScaleDownRecipe());
    expect(metrics().scale, 1);
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    expect(metrics().scale, _portrait.width / 200);
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    expect(metrics().scale, 1);
  });

  testWidgets('the buttons only wait if a double tap zooms', (tester) async {
    await pumpRecipe(tester, const InstantButtonsRecipe());
    int lightsOn() => tester.widgetList(find.byIcon(Icons.lightbulb)).length;

    await tester.tap(find.byTooltip('Light 5'));
    await tester.pump();
    expect(lightsOn(), 1);

    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Light 1'));
    await tester.pump(const Duration(milliseconds: 200));
    expect(lightsOn(), 1);
    await tester.pump(const Duration(milliseconds: 200));
    expect(lightsOn(), 2);
  });

  testWidgets('everything fits on small screens and with big letters',
      (tester) async {
    await loadImages(tester);
    for (final recipe in const [
      DoubleTapRecipe(),
      LongPressRecipe(),
      SpringBackRecipe(),
      FlingRecipe(),
      MouseWheelRecipe(),
      GapRecipe(),
      EndlessRecipe(),
      ScaleDownRecipe(),
      InstantButtonsRecipe(),
    ]) {
      for (final screen in const [Size(320, 568), Size(568, 320)]) {
        await pumpRecipe(tester, recipe, screen: screen, textScale: 1.5);
        expect(tester.takeException(), isNull, reason: '$recipe on $screen');
        final photo = tester.getSize(find.byType(PhotoView).first);
        expect(photo.height, greaterThan(80), reason: '$recipe on $screen');
      }
    }
  });
}

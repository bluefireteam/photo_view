import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:photo_view/photo_view.dart';

import 'helpers/pump.dart';
import 'helpers/test_image_provider.dart';

const center = Offset(200, 200);

/// Away from the center, so that a zoom around the wrong point shows.
const pointer = Offset(300, 120);

/// How much bigger one turn of [zoomIn] makes the content.
final double step = math.exp(0.5);

const zoomIn = Offset(0, -100);
const zoomOut = Offset(0, 100);

/// Without the default loading indicator, which never stops moving.
PhotoView loadingPhoto(ImageProvider image) {
  return PhotoView(
    image: image,
    loadingBuilder: (context, loadingProgress) => const SizedBox.expand(),
  );
}

void main() {
  late PhotoViewController controller;

  setUp(() => controller = PhotoViewController());
  tearDown(() => controller.dispose());

  PhotoViewMetrics metrics() => controller.value!;

  /// On the screen of 400x400, it starts at a scale of 1, which covers it.
  PhotoView view({
    PhotoViewScale initialScale = const PhotoViewScale.contained(),
    PhotoViewScale minScale = const PhotoViewScale.contained(0.5),
    PhotoViewScale maxScale = const PhotoViewScale.contained(4),
    bool scaleEnabled = true,
    bool scrollWheelEnabled = true,
    HitTestBehavior hitTestBehavior = HitTestBehavior.opaque,
    Widget content = child,
  }) {
    return PhotoView.customChild(
      childSize: const Size(400, 400),
      controller: controller,
      initialScale: initialScale,
      minScale: minScale,
      maxScale: maxScale,
      scaleEnabled: scaleEnabled,
      scrollWheelEnabled: scrollWheelEnabled,
      hitTestBehavior: hitTestBehavior,
      child: content,
    );
  }

  Future<void> send(WidgetTester tester, PointerSignalEvent event) async {
    await tester.sendEventToBinding(event);
    await tester.pumpAndSettle();
  }

  Future<void> turnWheel(
    WidgetTester tester,
    Offset delta, {
    Offset at = pointer,
    PointerDeviceKind kind = PointerDeviceKind.mouse,
  }) {
    return send(
      tester,
      PointerScrollEvent(position: at, scrollDelta: delta, kind: kind),
    );
  }

  Future<void> turnWheelWith(
    WidgetTester tester,
    LogicalKeyboardKey key,
    Offset delta,
  ) async {
    await tester.sendKeyDownEvent(key);
    await turnWheel(tester, delta);
    await tester.sendKeyUpEvent(key);
  }

  /// A list with a photo of 400x300 on top, on a screen of 400x400.
  Widget list({
    Widget? photo,
    ScrollController? scrollController,
    ScrollPhysics? physics,
    double restHeight = 2000,
    Key? key,
  }) {
    return ListView(
      key: key,
      controller: scrollController,
      physics: physics,
      children: [
        SizedBox(height: 300, child: photo ?? view()),
        SizedBox(height: restHeight),
      ],
    );
  }

  group('the wheel of a mouse', () {
    testWidgets('zooms at the pointer', (tester) async {
      await pumpOnScreen(tester, view());
      final point = metrics().localToChild(pointer);

      for (var i = 1; i <= 2; i++) {
        await turnWheel(tester, zoomIn);
        expect(metrics().scale, moreOrLessEquals(math.pow(step, i).toDouble()));
        expect(
          metrics().localToChild(pointer),
          within<Offset>(distance: 0.001, from: point),
        );
      }
      expect(metrics().scaleState, PhotoViewScaleState.zoomedIn);

      await turnWheel(tester, zoomOut);
      expect(metrics().scale, moreOrLessEquals(step));
      expect(
        metrics().localToChild(pointer),
        within<Offset>(distance: 0.001, from: point),
      );
    });

    testWidgets('zooms at the pointer in a view that is not at the corner',
        (tester) async {
      await pumpOnScreen(
        tester,
        Padding(
          padding: const EdgeInsets.fromLTRB(80, 40, 0, 0),
          child: view(),
        ),
      );
      final point = metrics().localToChild(pointer - const Offset(80, 40));
      await turnWheel(tester, zoomIn);
      expect(
        metrics().localToChild(pointer - const Offset(80, 40)),
        within<Offset>(distance: 0.001, from: point),
      );
    });

    testWidgets('zooms at the pointer on a rotated photo', (tester) async {
      await pumpOnScreen(tester, view());
      controller.jumpTo(rotation: 0.6, scale: 2);
      await tester.pump();
      final point = metrics().localToChild(pointer);

      await turnWheel(tester, zoomIn / 2);
      expect(metrics().scale, moreOrLessEquals(2 * math.exp(0.25)));
      expect(metrics().rotation, 0.6);
      expect(
        metrics().localToChild(pointer),
        within<Offset>(distance: 0.001, from: point),
      );
    });

    testWidgets('zooms at the pointer in a rotated view', (tester) async {
      await pumpOnScreen(tester, RotatedBox(quarterTurns: 1, child: view()));
      final box = tester.renderObject<RenderBox>(find.byType(PhotoView));
      final local = box.globalToLocal(pointer);
      final point = metrics().localToChild(local);
      await turnWheel(tester, zoomIn);
      expect(metrics().scale, moreOrLessEquals(step));
      expect(
        metrics().localToChild(local),
        within<Offset>(distance: 0.001, from: point),
      );
    });

    testWidgets('stops at the limits', (tester) async {
      await pumpOnScreen(tester, view());
      await turnWheel(tester, zoomIn * 50);
      expect(metrics().scale, 4);
      await turnWheel(tester, zoomIn);
      expect(metrics().scale, 4);

      await turnWheel(tester, zoomOut * 50);
      expect(metrics().scale, 0.5);
      expect(metrics().scaleState, PhotoViewScaleState.zoomedOut);
      await turnWheel(tester, zoomOut);
      expect(metrics().scale, 0.5);
    });

    testWidgets('has no other limits than the ones of the photo',
        (tester) async {
      await pumpOnScreen(
        tester,
        PhotoView.customChild(
          childSize: const Size(400, 400),
          controller: controller,
          child: child,
        ),
      );
      await turnWheel(tester, zoomIn * 10);
      expect(metrics().scale, moreOrLessEquals(math.exp(5), epsilon: 0.01));
      await turnWheel(tester, zoomOut * 20);
      expect(metrics().scale, moreOrLessEquals(math.exp(-5)));

      // Far more than anybody turns it.
      for (final delta in [zoomIn * 1e6, zoomOut * 1e6]) {
        await turnWheel(tester, delta);
        expect(tester.takeException(), isNull);
        expect(metrics().scale, allOf(greaterThan(0), lessThan(1e9)));
      }
    });

    testWidgets(
        'does not bring back a photo that is past a limit, unless it '
        'zooms that way', (tester) async {
      await pumpOnScreen(tester, view());
      controller.jumpTo(scale: 10);
      await tester.pump();
      await turnWheel(tester, zoomIn);
      await turnWheel(tester, const Offset(100, 0));
      expect(metrics().scale, 10);
      await turnWheel(tester, zoomOut);
      expect(metrics().scale, 4);

      controller.jumpTo(scale: 0.1);
      await tester.pump();
      await turnWheel(tester, zoomOut);
      expect(metrics().scale, 0.1);
      await turnWheel(tester, zoomIn);
      expect(metrics().scale, 0.5);
    });

    testWidgets('gets back to the initial scale', (tester) async {
      await pumpOnScreen(tester, view());
      // Without rounding, none of these would end at exactly 1.
      for (final (turns, dy) in const [(1, 120.0), (2, 100.0), (4, 60.0)]) {
        for (var i = 0; i < turns; i++) {
          await turnWheel(tester, Offset(0, -dy));
        }
        expect(metrics().scaleState, PhotoViewScaleState.zoomedIn);
        for (var i = 0; i < turns; i++) {
          await turnWheel(tester, Offset(0, dy));
        }
        expect(metrics().scale, 1);
        expect(metrics().scaleState, PhotoViewScaleState.initial);
        expect(metrics().position, Offset.zero);
      }
    });

    testWidgets('does nothing if it is turned off', (tester) async {
      await pumpOnScreen(tester, view(scrollWheelEnabled: false));
      await turnWheel(tester, zoomIn);
      await turnWheelWith(tester, LogicalKeyboardKey.controlLeft, zoomIn);
      expect(metrics().scale, 1);
      expect(metrics().scaleState, PhotoViewScaleState.initial);

      await lift(tester, await pinch(tester, center));
      expect(metrics().scale, greaterThan(1.5), reason: 'can pinch');
    });

    testWidgets('does nothing if the photo cannot be scaled', (tester) async {
      await pumpOnScreen(tester, view(scaleEnabled: false));
      await turnWheel(tester, zoomIn);
      expect(metrics().scale, 1);
    });

    testWidgets('does not zoom sideways', (tester) async {
      await pumpOnScreen(tester, view());
      await turnWheel(tester, const Offset(-100, 0));
      await turnWheelWith(tester, LogicalKeyboardKey.shiftLeft, zoomIn);
      expect(metrics().scale, 1);
    });

    testWidgets('does nothing while the image loads', (tester) async {
      final image = TestImageProvider();
      await pumpOnScreen(tester, loadingPhoto(image));
      await turnWheel(tester, zoomIn, at: center);
      expect(tester.takeException(), isNull);

      final loaded = await createImage(tester, width: 400, height: 400);
      image.completer.emitFrame(loaded);
      await tester.pumpAndSettle();
      Rect photo() => tester.getRect(find.byType(RawImage));
      expect(photo(), const Rect.fromLTWH(0, 0, 400, 400));
      await turnWheel(tester, zoomIn, at: center);
      expect(photo().width, moreOrLessEquals(400 * step, epsilon: 0.001));
    });

    testWidgets('goes on from the middle of an animation', (tester) async {
      await pumpOnScreen(tester, view());
      controller.animateTo(
        scale: 3,
        duration: const Duration(milliseconds: 200),
        curve: Curves.linear,
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(metrics().scale, moreOrLessEquals(2));
      await turnWheel(tester, zoomIn);
      expect(metrics().scale, moreOrLessEquals(2 * step));
    });

    testWidgets('zooms in the middle of a drag, which goes on', (tester) async {
      await pumpOnScreen(tester, view());
      controller.jumpTo(scale: 2);
      await tester.pump();
      final mouse = await tester.startGesture(
        center,
        kind: PointerDeviceKind.mouse,
      );
      for (var i = 0; i < 5; i++) {
        await mouse.moveBy(const Offset(10, 0));
        await tester.pump();
      }
      const at = Offset(250, 200);
      final point = metrics().localToChild(at);
      await tester.sendEventToBinding(
        const PointerScrollEvent(position: at, scrollDelta: Offset(0, -60)),
      );
      await tester.pump();
      expect(metrics().scale, moreOrLessEquals(2 * math.exp(0.3)));
      expect(
        metrics().localToChild(at),
        within<Offset>(distance: 0.001, from: point),
      );

      await mouse.moveBy(const Offset(20, -15));
      await tester.pump();
      expect(
        metrics().localToChild(at + const Offset(20, -15)),
        within<Offset>(distance: 0.001, from: point),
      );
      await mouse.up();
      await tester.pumpAndSettle();
    });

    testWidgets('does not give the photo back to a drag that lost it',
        (tester) async {
      await pumpOnScreen(tester, view());
      controller.jumpTo(scale: 2);
      await tester.pump();
      final mouse = await tester.startGesture(
        center,
        kind: PointerDeviceKind.mouse,
      );
      for (var i = 0; i < 5; i++) {
        await mouse.moveBy(const Offset(10, 0));
        await tester.pump();
      }
      controller.jumpTo(position: Offset.zero);
      await turnWheel(tester, zoomIn, at: center);
      final position = metrics().position;
      await mouse.moveBy(const Offset(20, 0));
      await tester.pump();
      expect(metrics().position, position);
      await mouse.up();
      await tester.pumpAndSettle();
    });

    testWidgets('is for what is behind, next to a photo that lets it through',
        (tester) async {
      for (final (behavior, zooms) in const [
        (HitTestBehavior.opaque, true),
        (HitTestBehavior.deferToChild, false),
      ]) {
        await pumpOnScreen(
          tester,
          view(
            initialScale: const PhotoViewScale.contained(0.5),
            hitTestBehavior: behavior,
          ),
        );
        controller.reset();
        await tester.pump();
        await turnWheel(tester, zoomIn, at: const Offset(20, 20));
        expect(metrics().scale, zooms ? greaterThan(0.5) : 0.5);
      }
    });
  });

  group('the listeners', () {
    late List<String> calls;

    setUp(() => calls = []);

    Widget logged(Widget child) {
      String two(double value) => value.toStringAsFixed(2);

      controller.addListener(() => calls.add('controller'));
      return PhotoViewCallbacks(
        onTapDown: (_) => calls.add('tap down'),
        onScaleStart: (_) => calls.add('start'),
        onScaleUpdate: (_) => calls.add('update'),
        onScaleEnd: (_) => calls.add('end'),
        onScaleStateChanged: (notification) {
          final PhotoViewScaleStateNotification(:scaleState, :targetScale) =
              notification;
          calls.add('${scaleState.name} at ${two(targetScale)}');
        },
        onTransformChanged: (notification) {
          calls.add('transform to ${two(notification.metrics.scale)}');
        },
        child: child,
      );
    }

    testWidgets('hear about it in the same order as for any other movement',
        (tester) async {
      await pumpOnScreen(tester, logged(view()));
      await tester.pump();
      calls.clear();
      await turnWheel(tester, zoomIn);
      expect(calls, ['controller', 'zoomedIn at 1.65', 'transform to 1.65']);
      calls.clear();
      await turnWheel(tester, zoomIn);
      expect(calls, ['controller', 'transform to 2.72']);
      calls.clear();
      await turnWheel(tester, zoomOut * 50);
      expect(calls, ['controller', 'zoomedOut at 0.50', 'transform to 0.50']);
      calls.clear();
      await turnWheel(tester, zoomOut);
      expect(calls, isEmpty, reason: 'it is at the limit');
    });

    testWidgets('can move the photo elsewhere', (tester) async {
      await pumpOnScreen(
        tester,
        PhotoViewCallbacks(
          onScaleStateChanged: (notification) {
            if (notification.isZoomedIn) notification.controller.reset();
          },
          child: view(),
        ),
      );
      await turnWheel(tester, zoomIn);
      expect(metrics().scale, 1);
    });
  });

  group('in a scroll view', () {
    late ScrollController scroll;

    setUp(() => scroll = ScrollController());
    tearDown(() => scroll.dispose());

    testWidgets('the wheel scrolls instead of zooming', (tester) async {
      Widget box() => SizedBox(height: 300, child: view());
      const rest = SizedBox(height: 2000);
      final scrollViews = <String, Widget>{
        'ListView': list(scrollController: scroll),
        'SingleChildScrollView': SingleChildScrollView(
          controller: scroll,
          child: Column(children: [box(), rest]),
        ),
        'GridView': GridView.count(
          controller: scroll,
          crossAxisCount: 1,
          children: [view(), rest, rest],
        ),
        'CustomScrollView': CustomScrollView(
          controller: scroll,
          slivers: [
            SliverToBoxAdapter(child: box()),
            const SliverToBoxAdapter(child: rest),
          ],
        ),
      };
      for (final MapEntry(key: name, value: widget) in scrollViews.entries) {
        await pumpOnScreen(tester, KeyedSubtree(key: Key(name), child: widget));
        scroll.jumpTo(0);
        await tester.pump();
        await turnWheel(tester, const Offset(0, 50));
        expect(scroll.offset, 50, reason: name);
        await turnWheel(tester, const Offset(0, -20));
        expect(scroll.offset, 30, reason: name);
        expect(metrics().scale, metrics().initialScale, reason: name);
      }
    });

    testWidgets('the wheel does not zoom at the ends either', (tester) async {
      await pumpOnScreen(tester, list(scrollController: scroll));
      await turnWheel(tester, zoomIn);
      expect(scroll.offset, 0);
      expect(metrics().scale, metrics().initialScale);
    });

    testWidgets('the wheel scrolls a zoomed photo away too', (tester) async {
      await pumpOnScreen(tester, list(scrollController: scroll));
      controller.jumpTo(scale: 2);
      await tester.pump();
      await turnWheel(tester, const Offset(0, 50));
      expect(scroll.offset, 50);
      expect(metrics().scale, 2);
    });

    testWidgets('the wheel zooms with the Ctrl or the Cmd key', (tester) async {
      await pumpOnScreen(tester, list(scrollController: scroll));
      final start = metrics().scale;
      for (final key in [
        LogicalKeyboardKey.controlLeft,
        LogicalKeyboardKey.metaLeft,
      ]) {
        controller.reset();
        await turnWheelWith(tester, key, const Offset(0, -20));
        expect(metrics().scale, moreOrLessEquals(start * math.exp(0.1)));
        await turnWheelWith(tester, key, const Offset(0, 40));
        expect(metrics().scale, moreOrLessEquals(start * math.exp(-0.1)));
      }
      expect(scroll.offset, 0);
    });

    testWidgets('the wheel zooms if there is nothing to scroll',
        (tester) async {
      for (final (restHeight, physics) in const [
        (0.0, null),
        (0.0, AlwaysScrollableScrollPhysics()),
        (2000.0, NeverScrollableScrollPhysics()),
      ]) {
        controller.reset();
        await pumpOnScreen(
          tester,
          list(restHeight: restHeight, physics: physics, key: UniqueKey()),
        );
        final start = metrics().scale;
        await turnWheel(tester, zoomIn);
        expect(metrics().scale, moreOrLessEquals(start * step));
      }
    });

    testWidgets('the wheel is for an outer one that has something to scroll',
        (tester) async {
      await pumpOnScreen(
        tester,
        ListView(
          controller: scroll,
          children: [
            SizedBox(
              height: 300,
              child: PageView(
                children: [
                  SingleChildScrollView(
                    child: SizedBox(height: 300, child: view()),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 2000),
          ],
        ),
      );
      await turnWheel(tester, const Offset(0, 50));
      expect(scroll.offset, 50);
      expect(metrics().scale, metrics().initialScale);
    });

    testWidgets('the wheel zooms in a horizontal one', (tester) async {
      await pumpOnScreen(
        tester,
        ListView(
          controller: scroll,
          scrollDirection: Axis.horizontal,
          children: [
            SizedBox(width: 400, child: view()),
            const SizedBox(width: 2000),
          ],
        ),
      );
      await turnWheel(tester, zoomIn);
      expect(metrics().scale, moreOrLessEquals(step));
      await turnWheel(tester, const Offset(50, 0));
      expect(scroll.offset, 50);
      await turnWheelWith(
        tester,
        LogicalKeyboardKey.shiftLeft,
        const Offset(0, 30),
      );
      expect(scroll.offset, 80);
      expect(metrics().scale, moreOrLessEquals(step));
    });

    testWidgets('the wheel zooms in an overlay that it opens', (tester) async {
      final overlay = OverlayPortalController();
      await pumpOnScreen(
        tester,
        ListView(
          controller: scroll,
          children: [
            OverlayPortal(
              controller: overlay,
              overlayChildBuilder: (context) => view(),
              child: const SizedBox(height: 300),
            ),
            const SizedBox(height: 2000),
          ],
        ),
      );
      overlay.show();
      await tester.pump();
      await turnWheel(tester, zoomIn);
      expect(metrics().scale, moreOrLessEquals(step));
      expect(scroll.offset, 0);
    });

    testWidgets('the wheel scrolls while the image loads', (tester) async {
      await pumpOnScreen(
        tester,
        list(
          scrollController: scroll,
          photo: loadingPhoto(TestImageProvider()),
        ),
      );
      await turnWheelWith(
        tester,
        LogicalKeyboardKey.controlLeft,
        const Offset(0, 50),
      );
      expect(scroll.offset, 50);
      expect(tester.takeException(), isNull);
    });

    testWidgets('the wheel scrolls a list in a custom child', (tester) async {
      await pumpOnScreen(
        tester,
        view(content: list(scrollController: scroll, photo: const SizedBox())),
      );
      await turnWheel(tester, const Offset(0, 50));
      expect(scroll.offset, 50);
      expect(metrics().scale, 1);
    });
  });

  group('in a gallery', () {
    testWidgets('the wheel zooms, and with the Shift key it scrolls',
        (tester) async {
      final pages = PageController();
      addTearDown(pages.dispose);
      await pumpOnScreen(
        tester,
        PhotoViewGallery(
          controller: pages,
          children: [view(), const SizedBox()],
        ),
      );
      final point = metrics().localToChild(pointer);
      await turnWheel(tester, zoomIn);
      expect(metrics().scale, moreOrLessEquals(step));
      expect(
        metrics().localToChild(pointer),
        within<Offset>(distance: 0.001, from: point),
      );
      expect(pages.page, 0);

      await turnWheelWith(
        tester,
        LogicalKeyboardKey.shiftLeft,
        const Offset(0, 300),
      );
      expect(pages.page, 1);
    });

    testWidgets('the wheel is for the pages if they are vertical',
        (tester) async {
      final pages = PageController();
      addTearDown(pages.dispose);
      await pumpOnScreen(
        tester,
        PhotoViewGallery(
          controller: pages,
          scrollDirection: Axis.vertical,
          children: [view(), const SizedBox()],
        ),
      );
      await turnWheel(tester, zoomIn);
      expect(metrics().scale, 1);
      await turnWheel(tester, const Offset(0, 300));
      expect(pages.page, 1);
    });
  });

  group('a trackpad in a browser', () {
    testWidgets('zooms with a pinch, even in a list', (tester) async {
      for (final isInList in [false, true]) {
        controller.reset();
        await pumpOnScreen(tester, isInList ? list() : view());
        final start = metrics().scale;
        final point = metrics().localToChild(pointer);
        await send(
          tester,
          const PointerScaleEvent(position: pointer, scale: 1.5),
        );
        expect(metrics().scale, moreOrLessEquals(start * 1.5));
        // The photo of the list still fits, so it stays in the middle.
        if (!isInList) {
          expect(
            metrics().localToChild(pointer),
            within<Offset>(distance: 0.001, from: point),
          );
        }
        await send(
          tester,
          const PointerScaleEvent(position: pointer, scale: 100),
        );
        expect(metrics().scale, metrics().maxScale);
      }
    });

    testWidgets('follows scaleEnabled instead of scrollWheelEnabled',
        (tester) async {
      const event = PointerScaleEvent(position: pointer, scale: 1.5);
      await pumpOnScreen(tester, view(scrollWheelEnabled: false));
      await send(tester, event);
      expect(metrics().scale, 1.5);
      await pumpOnScreen(tester, view(scaleEnabled: false));
      await send(tester, event);
      expect(metrics().scale, 1.5);
    });

    testWidgets('does not zoom with two fingers that scroll', (tester) async {
      await pumpOnScreen(tester, view());
      await turnWheel(tester, zoomIn, kind: PointerDeviceKind.trackpad);
      expect(metrics().scale, 1);
    });
  });

  group('only one widget reacts', () {
    testWidgets('and it is the photo before what is around', (tester) async {
      final outer = <PointerSignalEvent>[];
      await pumpOnScreen(
        tester,
        Listener(
          onPointerSignal: (event) => GestureBinding
              .instance.pointerSignalResolver
              .register(event, outer.add),
          child: view(),
        ),
      );
      await turnWheel(tester, zoomIn);
      expect(metrics().scale, moreOrLessEquals(step));
      expect(outer, isEmpty);

      await turnWheel(tester, zoomIn * 50);
      expect(outer, isEmpty);
      await turnWheel(tester, zoomIn);
      expect(outer, hasLength(1), reason: 'the photo cannot be bigger');
    });

    testWidgets('and a browser knows if it is the photo', (tester) async {
      await pumpOnScreen(tester, view());
      final responses = <bool>[];
      Future<void> turn(Offset delta) {
        return send(
          tester,
          PointerScrollEvent(
            position: pointer,
            scrollDelta: delta,
            onRespond: ({required allowPlatformDefault}) =>
                responses.add(allowPlatformDefault),
          ),
        );
      }

      await turn(zoomIn * 50);
      expect(responses, [false]);
      await turn(zoomIn);
      expect(responses, [false, true]);
    });
  });
}

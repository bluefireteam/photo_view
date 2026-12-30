// The behaviour of PhotoViewGallery that apps rely on, see behaviour_test.dart.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:photo_view/photo_view.dart';

import 'helpers/pump.dart';

const center = Offset(200, 200);

PhotoView page(
  int index, {
  PhotoViewScale initialScale = const PhotoViewScale.contained(),
  PhotoViewController? controller,
  bool wantKeepAlive = false,
}) {
  return PhotoView.customChild(
    childSize: const Size(200, 200),
    initialScale: initialScale,
    controller: controller,
    wantKeepAlive: wantKeepAlive,
    child: SizedBox.expand(key: ValueKey('page $index')),
  );
}

Finder pageFinder(int index) => find.byKey(ValueKey('page $index'));

void main() {
  testWidgets('swipes between pages', (tester) async {
    final pages = <int>[];
    await pumpOnScreen(
      tester,
      PhotoViewGallery.builder(
        itemCount: 3,
        itemBuilder: (context, index) => page(index),
        onPageChanged: pages.add,
      ),
    );
    expect(pageFinder(0), findsOneWidget);
    await tester.dragFrom(center, const Offset(-300, 0));
    await tester.pumpAndSettle();
    expect(pages, [1]);
    expect(pageFinder(1), findsOneWidget);
  });

  testWidgets('accepts a static list of pages', (tester) async {
    await pumpOnScreen(
      tester,
      PhotoViewGallery(children: [page(0), page(1)]),
    );
    await tester.dragFrom(center, const Offset(-300, 0));
    await tester.pumpAndSettle();
    expect(pageFinder(1), findsOneWidget);
  });

  testWidgets('pans a zoomed page before swiping to the next one',
      (tester) async {
    final controller = PhotoViewController();
    final pages = <int>[];
    await pumpOnScreen(
      tester,
      PhotoViewGallery.builder(
        itemCount: 2,
        itemBuilder: (context, index) => page(
          index,
          initialScale: const PhotoViewScale.absolute(4),
          controller: index == 0 ? controller : null,
        ),
        onPageChanged: pages.add,
      ),
    );
    await tester.timedDragFrom(
      center,
      const Offset(-150, 0),
      const Duration(milliseconds: 600),
    );
    await tester.pumpAndSettle();
    expect(pages, isEmpty);
    expect(controller.value?.position.dx, lessThan(-50));

    controller.jumpTo(position: const Offset(-200, 0));
    await tester.pump();
    await tester.timedDragFrom(
      center,
      const Offset(-300, 0),
      const Duration(milliseconds: 600),
    );
    await tester.pumpAndSettle();
    expect(pages, [1]);
  });

  testWidgets('scrolls vertically and in reverse', (tester) async {
    final pages = <int>[];
    await pumpOnScreen(
      tester,
      PhotoViewGallery.builder(
        itemCount: 3,
        scrollDirection: Axis.vertical,
        reverse: true,
        itemBuilder: (context, index) => page(index),
        onPageChanged: pages.add,
      ),
    );
    await tester.dragFrom(center, const Offset(0, 300));
    await tester.pumpAndSettle();
    expect(pages, [1]);
  });

  testWidgets('follows the given page controller', (tester) async {
    final pageController = PageController(initialPage: 2);
    await pumpOnScreen(
      tester,
      PhotoViewGallery.builder(
        itemCount: 3,
        controller: pageController,
        itemBuilder: (context, index) => page(index),
      ),
    );
    expect(pageFinder(2), findsOneWidget);
    pageController.jumpToPage(0);
    await tester.pump();
    expect(pageFinder(0), findsOneWidget);
  });

  testWidgets('reports scale state changes', (tester) async {
    final states = <PhotoViewScaleState>[];
    await pumpOnScreen(
      tester,
      PhotoViewCallbacks(
        onScaleStateChanged: (n) => states.add(n.scaleState),
        child: PhotoViewGallery.builder(
          itemCount: 1,
          itemBuilder: (context, index) => page(index),
        ),
      ),
    );
    await doubleTapAt(tester, center);
    expect(states, [PhotoViewScaleState.originalSize]);
  });

  for (final keepAlive in [true, false]) {
    testWidgets('wantKeepAlive: $keepAlive', (tester) async {
      final pageController = PageController();
      await pumpOnScreen(
        tester,
        PhotoViewGallery.builder(
          itemCount: 3,
          controller: pageController,
          itemBuilder: (context, index) =>
              page(index, wantKeepAlive: keepAlive),
        ),
      );
      await doubleTapAt(tester, center);
      expect(tester.getSize(pageFinder(0)), const Size(200, 200));
      pageController.jumpToPage(2);
      await tester.pumpAndSettle();
      pageController.jumpToPage(0);
      await tester.pumpAndSettle();
      expect(
        tester.getRect(pageFinder(0)).width,
        keepAlive ? moreOrLessEquals(200) : moreOrLessEquals(400),
      );
    });
  }
}

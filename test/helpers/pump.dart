import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const childKey = Key('photo-view-child');

/// The content used by most tests: a box whose rect can be measured.
const child = SizedBox.expand(
  key: childKey,
  child: ColoredBox(color: Color(0xFF00FF00)),
);

/// Pumps [widget] alone on a screen with the given logical [screen] size.
Future<void> pumpOnScreen(
  WidgetTester tester,
  Widget widget, {
  Size screen = const Size(400, 400),
}) async {
  setScreenSize(tester, screen);
  await tester.pumpWidget(
    MaterialApp(debugShowCheckedModeBanner: false, home: widget),
  );
}

void setScreenSize(WidgetTester tester, Size screen) {
  tester.view.physicalSize = screen;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
}

/// The on-screen rect of the content.
///
/// Only meaningful while the content is not rotated.
Rect childRect(WidgetTester tester) => tester.getRect(find.byKey(childKey));

Future<void> doubleTapAt(WidgetTester tester, Offset position) async {
  await tester.tapAt(position);
  await tester.pump(const Duration(milliseconds: 60));
  await tester.tapAt(position);
  await tester.pumpAndSettle(const Duration(milliseconds: 16));
  // The recognizer has a timer of its own.
  await tester.pump(kDoubleTapTimeout);
}

/// Pinches with two fingers placed symmetrically around [center].
///
/// The distance between the fingers goes from [from] to [to] in small steps.
/// Returns the gestures so the caller decides when to lift the fingers.
Future<List<TestGesture>> pinch(
  WidgetTester tester,
  Offset center, {
  double from = 100,
  double to = 200,
  int steps = 20,
}) async {
  Offset half(double distance) => Offset(distance / 2, 0);

  final first = await tester.startGesture(center - half(from), pointer: 11);
  final second = await tester.startGesture(center + half(from), pointer: 12);
  await tester.pump();
  for (var i = 1; i <= steps; i++) {
    final distance = from + (to - from) * i / steps;
    await first.moveTo(center - half(distance));
    await second.moveTo(center + half(distance));
    await tester.pump(const Duration(milliseconds: 16));
  }
  return [first, second];
}

Future<void> lift(WidgetTester tester, List<TestGesture> gestures) async {
  for (final gesture in gestures) {
    await gesture.up();
  }
  await tester.pumpAndSettle();
}

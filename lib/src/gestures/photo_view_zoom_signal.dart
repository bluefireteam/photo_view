import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// How many times bigger [event] makes the content of the `PhotoView` at
/// [context], or null if it is for something else.
///
/// It can be the wheel of a mouse, unless [isWheelEnabled] is false. In a
/// browser, it can also be a pinch on a trackpad. Everywhere else, a trackpad
/// is up to the gesture recognizers.
double? zoomFactorOf(
  PointerSignalEvent event, {
  required BuildContext context,
  required bool isWheelEnabled,
}) {
  return switch (event) {
    // Browsers also send this for the wheel together with the Ctrl key.
    PointerScaleEvent() => event.scale,
    PointerScrollEvent() when isWheelEnabled && _isForZoom(event, context) =>
      math.exp(-event.scrollDelta.dy / kDefaultMouseScrollToScaleFactor),
    _ => null,
  };
}

bool _isForZoom(PointerScrollEvent event, BuildContext context) {
  // In a browser, these are two fingers that scroll.
  if (event.kind == PointerDeviceKind.trackpad) return false;
  final keyboard = HardwareKeyboard.instance;
  if (keyboard.isControlPressed || keyboard.isMetaPressed) return true;
  return !_isSideways(context) && !_isInScrollView(context);
}

/// Whether there is a key pressed, by default Shift, that makes the wheel
/// scroll sideways. For example, that changes the page of a gallery.
bool _isSideways(BuildContext context) {
  final configuration =
      context.getInheritedWidgetOfExactType<ScrollConfiguration>();
  final behavior = configuration?.behavior ?? const ScrollBehavior();
  return HardwareKeyboard.instance.logicalKeysPressed
      .any(behavior.pointerAxisModifiers.contains);
}

/// Whether [context] is in a scroll view that the wheel scrolls.
///
/// It does not matter if the scroll view is at its end. Otherwise, a photo
/// would start to zoom in the middle of a long scroll.
bool _isInScrollView(BuildContext context) {
  final ancestors = <RenderObject>{};
  for (var object = context.findRenderObject();
      object != null;
      object = object.parent) {
    ancestors.add(object);
  }
  var scrollView = context.findAncestorStateOfType<ScrollableState>();
  while (scrollView != null) {
    // An [OverlayPortal] in a list shows its child outside of the list.
    final isAround = ancestors.contains(scrollView.context.findRenderObject());
    if (isAround && _isScrolledByWheel(scrollView.position)) return true;
    scrollView = scrollView.context.findAncestorStateOfType<ScrollableState>();
  }
  return false;
}

bool _isScrolledByWheel(ScrollPosition position) {
  return position.axis == Axis.vertical &&
      position.minScrollExtent < position.maxScrollExtent &&
      position.physics.shouldAcceptUserOffset(position);
}

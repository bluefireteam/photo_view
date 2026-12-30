import 'package:flutter/gestures.dart';

/// Whether a drag that went from [start] to [current], in global coordinates,
/// moves the content of the `PhotoView`, instead of something around it.
///
/// Only drags longer than [slop] count.
typedef PhotoViewDragPredicate = bool Function(
  Offset start,
  Offset current,
  double slop,
);

/// How much two fingers on a trackpad have to turn before it is a twist, in
/// radians.
const _trackpadTwistSlop = 0.05;

/// Recognizes pans, pinches and twists, and shares the pans with the widgets
/// around the `PhotoView`.
///
/// A [ScaleGestureRecognizer] alone cannot live inside of a `PageView`. It
/// needs the finger to move twice as far, so the page would always win. It also
/// waits until a pinch is a big one, and by then the content has to jump.
class PhotoViewGestureRecognizer extends ScaleGestureRecognizer {
  /// Creates a recognizer for the gestures that move the content.
  PhotoViewGestureRecognizer({super.debugOwner});

  /// Whether a single finger does anything.
  bool isPanEnabled = true;

  /// Whether a twist rotates the content.
  bool isRotationEnabled = false;

  /// Decides who gets the drags of a single finger.
  ///
  /// Null when there is nobody to share them with.
  PhotoViewDragPredicate? movesContent;

  /// How many times a finger has touched the content.
  int get touches => _touches;
  int _touches = 0;

  final _pointers = <int, Offset>{};
  Offset _start = Offset.zero;
  bool _isPinching = false;
  bool _isAccepted = false;
  bool _hasYielded = false;

  Offset get _focalPoint {
    if (_pointers.isEmpty) return Offset.zero;
    return _pointers.values.reduce((a, b) => a + b) /
        _pointers.length.toDouble();
  }

  @override
  void handleEvent(PointerEvent event) {
    _track(event);
    final isMove =
        event is PointerMoveEvent || event is PointerPanZoomUpdateEvent;
    if (isMove && !_isAccepted && _shouldAccept(event)) {
      super.resolve(GestureDisposition.accepted);
    }
    super.handleEvent(event);
  }

  void _track(PointerEvent event) {
    switch (event) {
      case PointerDownEvent():
        _touches++;
        _pointers[event.pointer] = event.position;
        _start = _focalPoint;
        _isPinching = _pointers.length > 1;
      case PointerMoveEvent():
        _pointers[event.pointer] = event.position;
      case PointerUpEvent() || PointerCancelEvent():
        _pointers.remove(event.pointer);
        _start = _focalPoint;
        _isPinching = _pointers.length > 1;
      case PointerPanZoomStartEvent():
        _touches++;
        _pointers[event.pointer] = event.position;
        _start = _focalPoint;
      case PointerPanZoomUpdateEvent():
        _pointers[event.pointer] = event.position + event.pan;
        // The same threshold as in a [ScaleGestureRecognizer].
        _isPinching = event.scale > 1.05 ||
            event.scale < 1 / 1.05 ||
            isRotationEnabled && event.rotation.abs() > _trackpadTwistSlop;
      case PointerPanZoomEndEvent():
        _pointers.remove(event.pointer);
        _isPinching = false;
    }
  }

  /// Whether this is a gesture for the content, before
  /// [ScaleGestureRecognizer] can tell.
  bool _shouldAccept(PointerEvent event) {
    if (_isPinching) return true;
    return movesContent?.call(
          _start,
          _focalPoint,
          computeHitSlop(event.kind, gestureSettings),
        ) ??
        false;
  }

  @override
  void resolve(GestureDisposition disposition) {
    if (disposition == GestureDisposition.accepted &&
        !_isAccepted &&
        !_isPinching) {
      if (!isPanEnabled) return;
      if (movesContent != null) {
        // The content cannot move that way, so there is no hurry. A thumb often
        // starts a swipe in the wrong direction, and it is still a swipe.
        if ((_focalPoint - _start).distance < kPanSlop) return;
        // A fast flick moves so far in one event that everybody accepts it at
        // once, and the first one to do it wins. Let the others go first.
        if (!_hasYielded) {
          _hasYielded = true;
          return;
        }
      }
    }
    super.resolve(disposition);
  }

  @override
  void acceptGesture(int pointer) {
    // A recognizer of double taps waits for a second tap, so the arena of a
    // finger can stay open until after that finger left the screen.
    if (!_pointers.containsKey(pointer)) return;
    _isAccepted = true;
    super.acceptGesture(pointer);
  }

  @override
  void rejectGesture(int pointer) {
    _pointers.remove(pointer);
    super.rejectGesture(pointer);
  }

  @override
  void didStopTrackingLastPointer(int pointer) {
    super.didStopTrackingLastPointer(pointer);
    _pointers.clear();
    _isPinching = false;
    _isAccepted = false;
    _hasYielded = false;
  }

  @override
  String get debugDescription => 'photo view';
}

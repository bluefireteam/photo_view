import 'package:flutter/widgets.dart';
import 'package:photo_view/src/notifications/photo_view_notification.dart';

/// The events that somebody above a `PhotoView` wants to know about, among the
/// ones that cannot be sent just in case.
///
/// A gesture recognizer competes with the ones around the `PhotoView`, so it
/// only exists when there is somebody interested in it.
@immutable
class PhotoViewInterest {
  /// Creates a set of interests.
  const PhotoViewInterest({
    this.tap = false,
    this.doubleTap = false,
    this.imageError = false,
  });

  /// Whether to detect taps.
  final bool tap;

  /// Whether to detect double taps even if they do not zoom.
  final bool doubleTap;

  /// Whether the errors of the image are taken care of.
  final bool imageError;

  /// Whatever interests this or [other].
  PhotoViewInterest union(PhotoViewInterest other) {
    return PhotoViewInterest(
      tap: tap || other.tap,
      doubleTap: doubleTap || other.doubleTap,
      imageError: imageError || other.imageError,
    );
  }

  @override
  bool operator ==(Object other) {
    return other is PhotoViewInterest &&
        other.tap == tap &&
        other.doubleTap == doubleTap &&
        other.imageError == imageError;
  }

  @override
  int get hashCode => Object.hash(tap, doubleTap, imageError);
}

/// Tells the `PhotoView`s below what the widgets above are interested in.
class PhotoViewInterestScope extends InheritedWidget {
  /// Makes [interest] known to the widgets in [child].
  const PhotoViewInterestScope({
    required this.interest,
    required super.child,
    super.key,
  });

  /// Everything that somebody above is interested in.
  final PhotoViewInterest interest;

  /// What the widgets above [context] are interested in.
  static PhotoViewInterest of(BuildContext context) {
    final scope =
        context.dependOnInheritedWidgetOfExactType<PhotoViewInterestScope>();
    return scope?.interest ?? const PhotoViewInterest();
  }

  @override
  bool updateShouldNotify(PhotoViewInterestScope oldWidget) {
    return oldWidget.interest != interest;
  }
}

/// Reports an [exception] of the app, thrown when it was told about
/// [notification].
void reportListenerError(
  PhotoViewNotification notification,
  Object exception,
  StackTrace stackTrace,
) {
  FlutterError.reportError(
    FlutterErrorDetails(
      exception: exception,
      stack: stackTrace,
      library: 'photo_view',
      context: ErrorDescription('while sending a $notification'),
    ),
  );
}

/// @docImport 'package:photo_view/src/gallery/photo_view_gallery.dart';
/// @docImport 'package:photo_view/src/notifications/photo_view_callbacks.dart';
/// @docImport 'package:photo_view/src/notifications/photo_view_notification.dart';
/// @docImport 'package:photo_view/src/photo_view.dart';
library;

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:photo_view/src/controller/photo_view_metrics.dart';
import 'package:photo_view/src/controller/photo_view_move.dart';
import 'package:photo_view/src/scale/photo_view_scale_state.dart';

/// Moves the content of a [PhotoView] from your own code, and listens to it.
///
/// To use it, pass an instance on [PhotoView.controller]. Then you can listen
/// to every movement of the content, whether it comes from the fingers, from
/// the wheel of a mouse or from a change of size, and you can start movements
/// of your own.
///
/// Since it follows the standard controller pattern found in widgets like
/// [PageView] and [ListView], whoever instantiates it should [dispose] it
/// afterwards.
///
/// **Note:** Use a controller for only one [PhotoView] at a time. Do not share
/// it between several of them, such as the pages of a [PhotoViewGallery].
///
/// ## Listening to the content
///
/// This is a [ChangeNotifier], and its [value] says how the content is shown:
/// its scale, its position, its rotation and more, see [PhotoViewMetrics]. It
/// is null until the content is laid out for the first time, which for an image
/// is when it loads.
///
/// Sample using a controller only to listen:
///
/// ```dart
/// class _ExampleWidgetState extends State<ExampleWidget> {
///   final controller = PhotoViewController();
///   double? scaleCopy;
///
///   @override
///   void initState() {
///     super.initState();
///     controller.addListener(listener);
///   }
///
///   @override
///   void dispose() {
///     controller.dispose();
///     super.dispose();
///   }
///
///   void listener() {
///     setState(() => scaleCopy = controller.value?.scale);
///   }
///
///   @override
///   Widget build(BuildContext context) {
///     return Stack(
///       children: [
///         Positioned.fill(
///           child: PhotoView(
///             image: const AssetImage('assets/pudim.jpg'),
///             controller: controller,
///           ),
///         ),
///         Text('Scale applied: $scaleCopy'),
///       ],
///     );
///   }
/// }
/// ```
///
/// The listeners are called for every step of a movement. To build only the
/// widgets that need it, use a [ValueListenableBuilder], which works because
/// this is also a [ValueListenable]. For example, this one does the same as the
/// sample above, without building the [PhotoView] again:
///
/// ```dart
/// ValueListenableBuilder(
///   valueListenable: controller,
///   builder: (context, metrics, child) {
///     return Text('Scale applied: ${metrics?.scale}');
///   },
/// )
/// ```
///
/// ## Moving the content
///
/// There are four methods for it:
///
///  * [jumpTo] puts the content somewhere at once.
///  * [animateTo] does the same little by little.
///  * [animateToScaleState] goes to one of the scales that a double tap goes
///    to.
///  * [reset] jumps back to the start.
///
/// Sample using a controller to move the photo when a button is pressed:
///
/// ```dart
/// class _ExampleWidgetState extends State<ExampleWidget> {
///   final controller = PhotoViewController();
///
///   @override
///   void dispose() {
///     controller.dispose();
///     super.dispose();
///   }
///
///   void zoomIn() {
///     final metrics = controller.value;
///     if (metrics == null) return; // The image is still loading.
///     controller.animateTo(scale: metrics.scale * 2);
///   }
///
///   void goBack() {
///     controller.animateToScaleState(PhotoViewScaleState.initial);
///   }
///
///   @override
///   Widget build(BuildContext context) {
///     return Stack(
///       children: [
///         Positioned.fill(
///           child: PhotoView(
///             image: const AssetImage('assets/pudim.jpg'),
///             controller: controller,
///           ),
///         ),
///         Row(
///           children: [
///             TextButton(onPressed: zoomIn, child: const Text('Zoom in')),
///             TextButton(onPressed: goBack, child: const Text('Go back')),
///           ],
///         ),
///       ],
///     );
///   }
/// }
/// ```
///
/// You can call these methods at any time. While there is nothing on the
/// screen, for example because the image is loading, they decide how the
/// content starts.
///
/// ## What it remembers
///
/// The controller keeps its [value] when its [PhotoView] goes away, and the
/// next [PhotoView] that uses it starts from there. Useful in a gallery, where
/// the pages that leave the screen are disposed of. For example, with a
/// controller for each page, every photo comes back the way it was left:
///
/// ```dart
/// // In the State, which also has to dispose of all of them.
/// late final controllers = [
///   for (final _ in images) PhotoViewController(),
/// ];
///
/// // In its build method.
/// PhotoViewGallery.builder(
///   itemCount: images.length,
///   itemBuilder: (context, index) => PhotoView(
///     image: images[index],
///     controller: controllers[index],
///   ),
/// )
/// ```
///
/// If a [PhotoView] is given another controller, it shows the content the way
/// that the new controller remembers, or the way that it starts.
///
/// See also:
///
///  * [PhotoViewMetrics], which explains what the scale, the position and the
///    rotation of the content are.
///  * [PhotoView.controller], the parameter that takes it.
///  * [PhotoViewNotification.controller], to move the content in a callback
///    without creating a controller.
///  * [PhotoViewCallbacks], which tells you what happens to all the
///    [PhotoView]s below it, without any controller.
///  * [ScrollController] and [PageController], which do a similar job for the
///    scrollable widgets of Flutter.
class PhotoViewController extends ChangeNotifier
    implements ValueListenable<PhotoViewMetrics?> {
  /// Creates a controller for one [PhotoView].
  ///
  /// By default the content starts at its resting place and without any
  /// rotation. Pass an [initialPosition] or an [initialRotation] to change
  /// that. For example, a photo with this controller starts upside down:
  ///
  /// ```dart
  /// final controller = PhotoViewController(initialRotation: math.pi);
  /// ```
  ///
  /// The initial scale is not here, because it is up to the [PhotoView].
  ///
  /// See also:
  ///
  ///  * [PhotoView.initialScale], the scale that the content starts at.
  ///  * [jumpTo], which can also decide how the content starts.
  ///  * [dispose], which has to be called when the controller is not needed
  ///    anymore.
  PhotoViewController({
    this.initialPosition = Offset.zero,
    this.initialRotation = 0,
  });

  /// The position that the content starts at and that [reset] goes to.
  ///
  /// By default it is [Offset.zero], the resting place of the content. See
  /// [PhotoViewMetrics.position] for what other values mean.
  ///
  /// Unless [PhotoView.unboundedPan] is `true`, it is kept within the limits of
  /// the content, like any other position. A content that is not bigger than
  /// the view stays at its resting place then, so this is useful together with
  /// a [PhotoView.initialScale] that makes it bigger. For example, this wide
  /// photo starts 100 logical pixels to the right, which shows more of its left
  /// side:
  ///
  /// ```dart
  /// // In the State.
  /// final controller = PhotoViewController(
  ///   initialPosition: const Offset(100, 0),
  /// );
  ///
  /// // In its build method.
  /// PhotoView(
  ///   image: const AssetImage('assets/pudim.jpg'),
  ///   controller: controller,
  ///   initialScale: const PhotoViewScale.covered(),
  /// )
  /// ```
  final Offset initialPosition;

  /// The rotation, in radians, that the content starts at and that [reset] goes
  /// to.
  ///
  /// By default it is zero. Positive values turn the content clockwise, see
  /// [PhotoViewMetrics.rotation]. A double tap that zooms goes back to this
  /// rotation too.
  ///
  /// This works even if [PhotoView.rotateEnabled] is `false`, which is only
  /// about the fingers. Useful, for example, to straighten a scan that is a bit
  /// tilted.
  final double initialRotation;

  PhotoViewMetrics? _value;
  final _views = <PhotoViewControllerClient>[];

  /// What the last view showed. The calls since then are in
  /// [_movesBeforeLayout], because the next view may have another size.
  PhotoViewMetrics? _lastShown;
  final _movesBeforeLayout = <PhotoViewMove>[];
  int _scaleStateCount = 0;
  bool _isDisposed = false;

  /// How the content is shown now.
  ///
  /// It is null until the content is laid out for the first time, which for an
  /// image is when it loads. After that it is never null again. For example,
  /// this is how to read it at any moment:
  ///
  /// ```dart
  /// final metrics = controller.value;
  /// if (metrics == null) return; // The image is still loading.
  /// debugPrint('The scale is ${metrics.scale}, at ${metrics.position}');
  /// ```
  ///
  /// While the content is not on the screen, it is how it was left, or where it
  /// was going, with the calls made since then. The limits are applied when it
  /// is shown again.
  ///
  /// You cannot set it. To change it, use [jumpTo] or [animateTo].
  ///
  /// See also:
  ///
  ///  * [PhotoViewMetrics], which explains each of the values.
  ///  * [addListener], to know when it changes.
  @override
  PhotoViewMetrics? get value => _value;

  /// Whether a [PhotoView] is using this controller.
  ///
  /// It is also `true` while the image is loading. To know if the content has
  /// been laid out, check if [value] is null instead.
  ///
  /// There is no need to check this before you call a method, unlike with
  /// [ScrollController.hasClients]. Without a [PhotoView], [jumpTo] and the
  /// others decide how the next one starts.
  bool get isAttached => _views.isNotEmpty;

  /// Moves the content at once, stopping any other movement.
  ///
  /// The values that you leave out do not change. For example, this one only
  /// changes the scale:
  ///
  /// ```dart
  /// controller.jumpTo(scale: 2);
  /// ```
  ///
  /// You can also change several values with a single call, and then the
  /// listeners are only called once. For example, this one zooms, moves and
  /// turns the content:
  ///
  /// ```dart
  /// controller.jumpTo(
  ///   scale: 2,
  ///   position: const Offset(40, 0),
  ///   rotation: math.pi / 2,
  /// );
  /// ```
  ///
  /// The [rotation] is in radians. See [PhotoViewMetrics] for what each of the
  /// values means.
  ///
  /// ## Choosing what stays in its place
  ///
  /// Pass a [focalPoint] to zoom or to rotate around a point of the view, in
  /// the same way that a pinch does around the fingers. It is in the
  /// coordinates of the [PhotoView], which start at its top left corner. What
  /// is there stays there, as much as the limits allow. For example, this one
  /// zooms at a point near that corner:
  ///
  /// ```dart
  /// controller.jumpTo(scale: 3, focalPoint: const Offset(120, 80));
  /// ```
  ///
  /// **Note:** The [focalPoint] replaces the [position], so you cannot pass
  /// both.
  ///
  /// ## The limits
  ///
  /// The [position] is kept within the limits of the content, unless
  /// [PhotoView.unboundedPan] is `true`.
  ///
  /// The [scale] has to be finite, and it cannot be negative. It can go past
  /// [PhotoView.minScale] and [PhotoView.maxScale], until the next gesture ends
  /// or the [PhotoView] changes its size.
  ///
  /// To stay within them, use [PhotoViewMetrics.minScale] and
  /// [PhotoViewMetrics.maxScale]. For example, this one makes the content twice
  /// as big, if it is allowed to:
  ///
  /// ```dart
  /// final metrics = controller.value;
  /// if (metrics == null) return; // The image is still loading.
  /// controller.jumpTo(
  ///   scale: (metrics.scale * 2).clamp(metrics.minScale, metrics.maxScale),
  /// );
  /// ```
  ///
  /// ## While there are fingers on the content
  ///
  /// If there are fingers moving the content, they lose it until they touch it
  /// again, unless this call changes nothing. In a callback about the movement
  /// of those fingers, they keep the content, and go on from where this call
  /// puts it.
  ///
  /// A call without any value stops the content where it is. In a callback, it
  /// also prevents what the [PhotoView] was about to do, for example to go on
  /// after a fling. [PhotoViewScaleEndNotification] has a sample of that.
  ///
  /// ## While there is nothing on the screen
  ///
  /// While the content is not being shown, this sets how it starts, within all
  /// the limits. For example, this one starts at a scale of 3:
  ///
  /// ```dart
  /// final controller = PhotoViewController()..jumpTo(scale: 3);
  /// ```
  ///
  /// It is not the initial scale. A double tap and [reset] still go back to
  /// [PhotoView.initialScale].
  ///
  /// See also:
  ///
  ///  * [animateTo], which moves the content there little by little.
  ///  * [reset], which jumps back to the start.
  ///  * [ScrollController.jumpTo], which does this for a scrollable widget.
  void jumpTo({
    Offset? position,
    double? scale,
    double? rotation,
    Offset? focalPoint,
  }) {
    _debugCheckMove(position, scale, focalPoint);
    _jump(
      PhotoViewMove(
        position: position,
        scale: scale,
        rotation: rotation,
        focalPoint: focalPoint,
      ),
    );
  }

  /// Moves the content little by little, to the same place as [jumpTo].
  ///
  /// By default it moves in the same way as after a double tap. Use [duration]
  /// and [curve] to change that. For example, this one takes a whole second:
  ///
  /// ```dart
  /// controller.animateTo(
  ///   scale: 4,
  ///   duration: const Duration(seconds: 1),
  ///   curve: Curves.easeInOut,
  /// );
  /// ```
  ///
  /// The [position], the [scale], the [rotation] and the [focalPoint] work as
  /// in [jumpTo], and so do their limits. For example, this one zooms in, and
  /// what the user sees in the middle of the view stays there:
  ///
  /// ```dart
  /// final metrics = controller.value;
  /// if (metrics == null) return; // The image is still loading.
  /// controller.animateTo(
  ///   scale: metrics.scale * 2,
  ///   focalPoint: metrics.boxSize.center(Offset.zero),
  /// );
  /// ```
  ///
  /// To zoom at the finger of a double tap, see the sample of
  /// [PhotoViewCallbacks.onDoubleTap].
  ///
  /// The returned future completes when the content gets there, or earlier if
  /// something else moves it or if the [PhotoView] goes away. While another
  /// screen covers the [PhotoView], it waits until that screen goes away.
  ///
  /// If there are fingers moving the content, they lose it until they touch it
  /// again, unless this call changes nothing. If the content is not on the
  /// screen, this jumps instead.
  ///
  /// See also:
  ///
  ///  * [jumpTo], which has more about each of the values.
  ///  * [animateToScaleState], which goes to a scale that depends on the sizes.
  ///  * [PhotoViewCallbacks.onDoubleTap], to replace what a double tap does.
  ///  * [ScrollController.animateTo], which does this for a scrollable widget.
  Future<void> animateTo({
    Offset? position,
    double? scale,
    double? rotation,
    Offset? focalPoint,
    Duration duration = const Duration(milliseconds: 300),
    Curve curve = Curves.ease,
  }) {
    _debugCheckMove(position, scale, focalPoint);
    return _animate(
      PhotoViewMove(
        position: position,
        scale: scale,
        rotation: rotation,
        focalPoint: focalPoint,
      ),
      duration: duration,
      curve: curve,
    );
  }

  /// Moves the content to the scale of [scaleState], the way that a double tap
  /// does.
  ///
  /// For example, this one makes the photo fill the whole view:
  ///
  /// ```dart
  /// controller.animateToScaleState(PhotoViewScaleState.covering);
  /// ```
  ///
  /// The content also goes back to [initialRotation] and to its resting place.
  /// With [PhotoViewScaleState.initial], it goes to [initialPosition] instead
  /// of its resting place. It ends at the right scale even if the [PhotoView]
  /// is resized on the way.
  ///
  /// As with [animateTo], the returned future completes when the content gets
  /// there, or earlier if something else moves it. If the content is not on the
  /// screen, this jumps instead. For example, this method of a [State] lets the
  /// photo go back before it closes the screen:
  ///
  /// ```dart
  /// Future<void> close() async {
  ///   await controller.animateToScaleState(PhotoViewScaleState.initial);
  ///   if (mounted) Navigator.pop(context);
  /// }
  /// ```
  ///
  /// **Note:** Only the states that have a scale are possible, which leaves
  /// [PhotoViewScaleState.zoomedIn] and [PhotoViewScaleState.zoomedOut] out. To
  /// zoom to a scale of your choice, use [animateTo].
  ///
  /// See also:
  ///
  ///  * [PhotoViewScaleState], which explains each of the states.
  ///  * [PhotoView.scaleStateCycle], which chooses the state that a double tap
  ///    goes to.
  ///  * [reset], which goes to the initial state at once.
  Future<void> animateToScaleState(PhotoViewScaleState scaleState) {
    assert(
      !scaleState.isZooming,
      '$scaleState does not say how much to zoom. Use animateTo(scale: ...).',
    );
    return _animate(wayTo(scaleState));
  }

  /// Jumps back to the [PhotoView.initialScale], the [initialPosition] and the
  /// [initialRotation].
  ///
  /// Useful when the same controller is going to be used for another photo,
  /// because it remembers how the last one was left. For example, this method
  /// of a [State] shows the next photo of a list, and does not leave it zoomed:
  ///
  /// ```dart
  /// void showNext() {
  ///   controller.reset();
  ///   setState(() => index = (index + 1) % images.length);
  /// }
  /// ```
  ///
  /// If the content has never been shown, this forgets the calls made before.
  ///
  /// To get there little by little, use [animateToScaleState] with
  /// [PhotoViewScaleState.initial].
  ///
  /// See also:
  ///
  ///  * [jumpTo], which goes to any other place.
  ///  * [PhotoView.image], which explains what happens to a zoomed photo when
  ///    the image changes.
  void reset() {
    if (_value == null) return _movesBeforeLayout.clear();
    _jump(wayTo(PhotoViewScaleState.initial));
  }

  /// Releases the controller, which cannot be used anymore after this.
  ///
  /// Call it in the [State.dispose] of the widget that instantiated the
  /// controller, as in the samples of [PhotoViewController].
  ///
  /// If an [animateTo] is still running, its future completes anyway, so
  /// nothing waits for it forever.
  @override
  void dispose() {
    _isDisposed = true;
    _views.clear();
    super.dispose();
  }

  // Lets the extension below call it.
  void _notify() => notifyListeners();

  void _jump(PhotoViewMove move) {
    assert(ChangeNotifier.debugAssertNotDisposed(this), '');
    if (_displayingView case final view?) {
      if (_isBuilding) {
        _afterFrame(() => _jump(move));
      } else {
        view.jump(move);
      }
      return;
    }
    // A move that says everything leaves nothing of the ones before.
    if (move.isComplete) _movesBeforeLayout.clear();
    final last = _movesBeforeLayout.lastOrNull;
    if (last?.followedBy(move) case final both?) {
      _movesBeforeLayout.last = both;
    } else {
      _movesBeforeLayout.add(move);
    }
    final value = _value;
    if (value == null) return;
    final next = move.resolve(value);
    if (next == value) return;
    _value = next;
    _notifySoon();
  }

  void _notifySoon() {
    _isBuilding ? _afterFrame(notifyListeners) : notifyListeners();
  }

  Future<void> _animate(
    PhotoViewMove move, {
    Duration duration = defaultMoveDuration,
    Curve curve = defaultMoveCurve,
  }) async {
    assert(ChangeNotifier.debugAssertNotDisposed(this), '');
    if (_displayingView != null && _isBuilding) {
      // It is sync, so that calls made in the same frame keep their order.
      final frame = Completer<void>.sync();
      SchedulerBinding.instance.addPostFrameCallback((_) => frame.complete());
      await frame.future;
      if (_isDisposed) return;
    }
    if (_displayingView case final view?) {
      await view.animate(move, duration: duration, curve: curve);
    } else {
      _jump(move);
    }
  }

  PhotoViewControllerClient? get _displayingView {
    final view = _views.lastOrNull;
    return view != null && view.isDisplaying ? view : null;
  }

  /// Whether widgets are being built or laid out, when nothing can be told to
  /// rebuild.
  static bool get _isBuilding {
    return SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks;
  }

  void _afterFrame(VoidCallback callback) {
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (!_isDisposed) callback();
    });
  }

  static void _debugCheckMove(
    Offset? position,
    double? scale,
    Offset? focalPoint,
  ) {
    assert(
      position == null || focalPoint == null,
      'Either choose the position or keep the focalPoint where it is.',
    );
    assert(
      scale == null || (scale >= 0 && scale.isFinite),
      'The scale has to be finite, and it cannot be negative. It is $scale.',
    );
  }
}

/// How long the content takes to move when nobody says otherwise.
const defaultMoveDuration = Duration(milliseconds: 300);

/// How the content moves when nobody says otherwise.
const Curve defaultMoveCurve = Curves.ease;

/// The view that a [PhotoViewController] moves.
abstract interface class PhotoViewControllerClient {
  /// Whether there is content on the screen, instead of a loading indicator.
  bool get isDisplaying;

  /// How the content is going to be shown when it stops moving.
  PhotoViewMetrics? get destination;

  /// Tells the controller where the content is going, because another view is
  /// about to show it.
  void rememberDestination();

  /// Moves the content at once.
  void jump(PhotoViewMove move);

  /// Moves the content little by little.
  Future<void> animate(
    PhotoViewMove move, {
    Duration duration = defaultMoveDuration,
    Curve curve = defaultMoveCurve,
  });
}

/// The part of a [PhotoViewController] that is only for this package.
///
/// `photo_view.dart` does not export it.
extension PhotoViewControllerAttachment on PhotoViewController {
  /// Lets [view] receive the calls made to this controller.
  void attach(PhotoViewControllerClient view) {
    assert(ChangeNotifier.debugAssertNotDisposed(this), '');
    _views.lastOrNull?.rememberDestination();
    _views.add(view);
    assert(_debugCheckIsTheOnlyView(view), '');
  }

  bool _debugCheckIsTheOnlyView(PhotoViewControllerClient view) {
    // Another view may leave later in the same frame.
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (_views.length < 2 || _views.last != view) return;
      throw FlutterError.fromParts([
        ErrorSummary(
          'A PhotoViewController is used by more than one PhotoView.',
        ),
        ErrorDescription(
          'A controller remembers how one PhotoView shows its content, but '
          'this one has ${_views.length}.',
        ),
        ErrorHint(
          'Create a controller for each PhotoView. In a PhotoViewGallery, that '
          'is one for each page. To know what happens in all of them, wrap the '
          'gallery in a PhotoViewCallbacks. To keep two of them in sync, see '
          'https://github.com/bluefireteam/photo_view/blob/main/MIGRATION.md',
        ),
      ]);
    });
    return true;
  }

  /// Whether it is too late to [attach] a view.
  bool get isDisposed => _isDisposed;

  /// Repeats a call that was made while no view was attached, for the view that
  /// is attached now.
  void repeat(PhotoViewMove move) => _jump(move);

  /// The scale that the content is going to, or that it has.
  double? get targetScale {
    return (_displayingView?.destination ?? _value)?.scale;
  }

  /// How many changes of the scale state were told with a
  /// [PhotoViewScaleStateNotification].
  ///
  /// If it changes while one is being handled, there is a newer one.
  int get scaleStateCount => _scaleStateCount;

  /// Has to be called before a [PhotoViewScaleStateNotification] about a new
  /// change.
  ///
  /// One that only replaces another one, because a callback moved the content,
  /// does not count.
  void countScaleState() => _scaleStateCount++;

  /// Stops sending calls to [view].
  void detach(PhotoViewControllerClient view) => _views.remove(view);

  /// Remembers how [view] shows its content now, without telling anyone.
  void remember(PhotoViewControllerClient view, PhotoViewMetrics metrics) {
    if (_views.lastOrNull != view) return;
    _value = metrics;
    _lastShown = metrics;
    // The calls made before this layout are part of [metrics] by now.
    _movesBeforeLayout.clear();
  }

  /// The same as [remember], for a [view] that is about to stop showing its
  /// content and cannot [announce] it.
  void rememberLast(PhotoViewControllerClient view, PhotoViewMetrics metrics) {
    if (_views.lastOrNull != view || metrics == _value) return;
    remember(view, metrics);
    _notifySoon();
  }

  /// Tells the listeners that [value] is another one.
  void announce(PhotoViewControllerClient view) {
    if (_views.lastOrNull == view) _notify();
  }

  /// How to get to [scaleState], for a double tap or for this controller.
  PhotoViewMove wayTo(PhotoViewScaleState scaleState) {
    return PhotoViewMove.toScaleState(
      scaleState,
      position: scaleState == PhotoViewScaleState.initial
          ? initialPosition
          : Offset.zero,
      rotation: initialRotation,
    );
  }

  /// Another controller that remembers the same as this one, with a content
  /// that is at [shown] if there is any.
  PhotoViewController duplicate({PhotoViewMetrics? shown}) {
    return PhotoViewController(
      initialPosition: initialPosition,
      initialRotation: initialRotation,
    )
      .._value = shown ?? _value
      .._lastShown = shown ?? _lastShown
      .._movesBeforeLayout.addAll(_movesBeforeLayout);
  }

  /// How the content was when it was shown for the last time.
  PhotoViewMetrics? get lastShown => _lastShown;

  /// The calls made since the content was shown for the last time.
  List<PhotoViewMove> get pendingMoves => _movesBeforeLayout;

  /// How a content that would start at [initial] starts with this controller,
  /// before the [pendingMoves].
  ///
  /// The [adapt] function converts what was shown last to the size that the
  /// content has now.
  PhotoViewMetrics restore(
    PhotoViewMetrics initial,
    PhotoViewMetrics Function(PhotoViewMetrics last) adapt,
  ) {
    final lastShown = _lastShown;
    final last = lastShown == null ? null : adapt(lastShown);
    return initial.copyWith(
      position: last?.position ?? initialPosition,
      rotation: last?.rotation ?? initialRotation,
      scale: last?.scale,
      scaleState: last?.scaleState,
    );
  }
}

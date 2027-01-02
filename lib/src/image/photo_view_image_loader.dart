import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

/// Loads the image of a `PhotoView`, and keeps what is known about it.
///
/// There is a single stream for what is measured and for what is painted, so
/// they cannot be two different images.
class PhotoViewImageLoader extends ChangeNotifier {
  /// What [load] was called with.
  (ImageProvider, ImageConfiguration)? _request;
  ImageStream? _stream;
  ImageStreamCompleterHandle? _keepAlive;
  bool _isListening = false;
  bool _isPaused = false;
  bool _wasImageLoadedFromStream = false;

  /// The current frame of the image, or null if there is none to show.
  ///
  /// Belongs to this object. Clone it to keep it.
  ImageInfo? get info => _info;
  ImageInfo? _info;

  /// The size of the image, in the same units as [Image]: the image of a
  /// high density asset is as big as the original one.
  Size? get size => switch (_info) {
        final info? => Size(
            info.image.width / info.scale,
            info.image.height / info.scale,
          ),
        null => null,
      };

  /// How much of the image is there, if it is loading and somebody knows.
  ImageChunkEvent? get progress => _progress;
  ImageChunkEvent? _progress;

  /// Why the image could not be loaded, or null if that did not happen.
  Object? get error => _error;
  Object? _error;

  /// Where [error] comes from.
  StackTrace? get stackTrace => _stackTrace;
  StackTrace? _stackTrace;

  /// Called once for each image that loads.
  VoidCallback? onLoaded;

  /// Called once for each error.
  VoidCallback? onError;

  /// Whether the app does something about errors. If it does not, they are
  /// reported to [FlutterError.onError] in debug mode.
  bool areErrorsHandled = false;

  late final _listener = ImageStreamListener(
    _handleFrame,
    onChunk: _handleChunk,
    onError: _handleError,
  );

  /// Loads the image of [provider], unless it is the current one.
  ///
  /// If [keepPrevious] is true, the previous image stays until the new one
  /// loads. With [isReload], the same [provider] may mean another image now.
  void load(
    ImageProvider provider,
    ImageConfiguration configuration, {
    required bool keepPrevious,
    bool isReload = false,
  }) {
    // The image cache forgets about big images. Asking again would load the one
    // that is on the screen from the start.
    final request = (provider, configuration);
    if (request == _request && _error == null && !isReload) return;
    _request = request;

    final stream = provider.resolve(configuration);
    // Another provider may still mean the same image.
    if (stream.key == _stream?.key) return;

    _stopListening();
    _stream = stream;
    _wasImageLoadedFromStream = false;
    // An old image is of no use if there is an error instead of it.
    if (!keepPrevious || _error != null) _replaceInfo(null);
    _progress = null;
    _error = null;
    _stackTrace = null;
    _listen();
    notifyListeners();
  }

  /// Stops loading, and forgets about the image.
  void clear() {
    _stopListening();
    _request = null;
    _stream = null;
    _replaceInfo(null);
    _progress = null;
    _error = null;
    _stackTrace = null;
  }

  /// Whether an animated image stays at the same frame.
  // Reading it back makes no sense.
  // ignore: avoid_setters_without_getters
  set isPaused(bool value) {
    if (value == _isPaused) return;
    _isPaused = value;
    if (!_isPaused) {
      _listen();
    } else if (_wasImageLoadedFromStream) {
      _stopListening(keepsAlive: true);
    }
  }

  @override
  void dispose() {
    clear();
    super.dispose();
  }

  void _listen() {
    if (_isListening || _stream == null) return;
    _isListening = true;
    // The listener can be called at once, and then it may set another handle.
    final keepAlive = _keepAlive;
    _keepAlive = null;
    _stream!.addListener(_listener);
    keepAlive?.dispose();
  }

  void _stopListening({bool keepsAlive = false}) {
    final completer = _stream?.completer;
    if (keepsAlive) {
      _keepAlive ??= completer?.keepAlive();
    } else {
      _keepAlive?.dispose();
      _keepAlive = null;
    }
    if (!_isListening) return;
    _isListening = false;
    // Nobody wants to know about an image that failed after it was gone.
    if (areErrorsHandled) {
      completer?.addEphemeralErrorListener((error, stackTrace) {});
    }
    _stream!.removeListener(_listener);
  }

  void _handleFrame(ImageInfo info, bool wasSynchronous) {
    final isFirstFrame = !_wasImageLoadedFromStream;
    _wasImageLoadedFromStream = true;
    _replaceInfo(info);
    _progress = null;
    _error = null;
    _stackTrace = null;
    notifyListeners();
    if (isFirstFrame) onLoaded?.call();
    if (_isPaused) _stopListening(keepsAlive: true);
  }

  void _handleChunk(ImageChunkEvent event) {
    // An animated image can report these after it is shown.
    if (_wasImageLoadedFromStream) return;
    _progress = event;
    _error = null;
    _stackTrace = null;
    notifyListeners();
  }

  void _handleError(Object error, StackTrace? stackTrace) {
    _progress = null;
    _error = error;
    _stackTrace = stackTrace;
    notifyListeners();
    onError?.call();
    if (kDebugMode && !areErrorsHandled) {
      // The stream reports the error when a listener throws it back.
      Error.throwWithStackTrace(error, stackTrace ?? StackTrace.empty);
    }
  }

  /// Shows [info], and gets rid of the previous one when it is not on the
  /// screen anymore.
  void _replaceInfo(ImageInfo? info) {
    final old = _info;
    _info = info;
    if (old == null) return;
    SchedulerBinding.instance.addPostFrameCallback((_) => old.dispose());
  }
}

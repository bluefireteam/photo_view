import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// An [ImageStreamCompleter] driven by the test.
class TestImageStreamCompleter extends ImageStreamCompleter {
  void emitFrame(ui.Image image) => setImage(ImageInfo(image: image.clone()));

  void emitChunk(int loaded, int? total) => reportImageChunkEvent(
        ImageChunkEvent(
          cumulativeBytesLoaded: loaded,
          expectedTotalBytes: total,
        ),
      );

  void fail(Object error, {bool isSilent = true}) => reportError(
        exception: error,
        stack: StackTrace.current,
        silent: isSilent,
      );
}

/// An [ImageProvider] whose loading is driven by the test through [completer].
class TestImageProvider extends ImageProvider<TestImageProvider> {
  TestImageProvider() : completer = TestImageStreamCompleter();

  /// A provider that has already loaded [image].
  factory TestImageProvider.loaded(ui.Image image) =>
      TestImageProvider()..completer.emitFrame(image);

  final TestImageStreamCompleter completer;

  @override
  Future<TestImageProvider> obtainKey(ImageConfiguration configuration) {
    return SynchronousFuture<TestImageProvider>(this);
  }

  @override
  ImageStreamCompleter loadImage(
    TestImageProvider key,
    ImageDecoderCallback decode,
  ) {
    return completer;
  }
}

/// Creates a real [ui.Image]; image decoding needs real async work.
Future<ui.Image> createImage(
  WidgetTester tester, {
  int width = 100,
  int height = 100,
}) async {
  final image = await tester.runAsync(
    () => createTestImage(width: width, height: height, cache: false),
  );
  addTearDown(image!.dispose);
  return image;
}

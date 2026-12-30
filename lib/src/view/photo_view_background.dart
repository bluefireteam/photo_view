import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// Paints a decoration behind its child, without being touched itself.
///
/// This leaves it to `PhotoView.hitTestBehavior` to decide what happens next to
/// the content.
class PhotoViewBackground extends DecoratedBox {
  /// Creates a background with a [decoration].
  const PhotoViewBackground({
    required super.decoration,
    required Widget super.child,
    super.key,
  });

  @override
  RenderDecoratedBox createRenderObject(BuildContext context) {
    return _RenderBackground(
      decoration: decoration,
      configuration: createLocalImageConfiguration(context),
    );
  }
}

class _RenderBackground extends RenderDecoratedBox {
  _RenderBackground({required super.decoration, required super.configuration});

  @override
  bool hitTestSelf(Offset position) => false;
}

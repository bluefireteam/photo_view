import 'package:flutter/widgets.dart';
import 'package:photo_view/src/image/photo_view_image_loader.dart';

/// Paints the current frame of [loader].
///
/// Only this widget is built again for each frame of an animated image.
class PhotoViewImage extends StatelessWidget {
  /// Creates a widget that paints what [loader] has.
  const PhotoViewImage({
    required this.loader,
    required this.filterQuality,
    this.semanticLabel,
    super.key,
  });

  /// What has the image.
  final PhotoViewImageLoader loader;

  /// How to paint the image at other sizes than its own.
  final FilterQuality filterQuality;

  /// What screen readers say about the image.
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: semanticLabel != null,
      image: true,
      label: semanticLabel ?? '',
      child: ListenableBuilder(
        listenable: loader,
        builder: (context, child) => RawImage(
          image: loader.info?.image,
          debugImageLabel: loader.info?.debugLabel,
          scale: loader.info?.scale ?? 1,
          fit: BoxFit.contain,
          filterQuality: filterQuality,
          invertColors: MediaQuery.maybeInvertColorsOf(context) ?? false,
        ),
      ),
    );
  }
}

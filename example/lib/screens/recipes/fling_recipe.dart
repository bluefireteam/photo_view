import 'package:flutter/material.dart';
import 'package:photo_view/photo_view.dart';
import 'package:photo_view_example/screens/common/example_scaffold.dart';

/// A fling that goes further when the finger is faster.
class FlingRecipe extends StatefulWidget {
  const FlingRecipe({super.key});

  @override
  State<FlingRecipe> createState() => _FlingRecipeState();
}

class _FlingRecipeState extends State<FlingRecipe> {
  /// The last time that there were two fingers on the photo.
  DateTime _lastPinch = DateTime(0);

  void _handleScaleUpdate(PhotoViewScaleUpdateNotification notification) {
    if (notification.details.pointerCount > 1) _lastPinch = DateTime.now();
  }

  void _handleScaleEnd(PhotoViewScaleEndNotification notification) {
    final details = notification.details;
    final metrics = notification.metrics;
    // Two fingers never leave at the same moment, and the last one is fast.
    final isPinch = details.pointerCount > 0 ||
        DateTime.now().difference(_lastPinch).inMilliseconds < 100;
    final isWithinLimits =
        metrics.scale >= metrics.minScale && metrics.scale <= metrics.maxScale;
    // The photo already knows how to end a pinch, and how to go back to its
    // limits.
    if (isPinch || !isWithinLimits) return;
    notification.controller.animateTo(
      position: metrics.position + details.velocity.pixelsPerSecond * 0.2,
      duration: const Duration(milliseconds: 600),
      curve: Curves.decelerate,
    );
  }

  @override
  Widget build(BuildContext context) {
    return RecipeScaffold(
      title: 'Longer flings',
      description: 'Throw the photo to a side. The faster the finger, the '
          'further it goes.',
      child: PhotoViewCallbacks(
        onScaleUpdate: _handleScaleUpdate,
        onScaleEnd: _handleScaleEnd,
        child: const PhotoView(
          image: AssetImage('assets/large-image.jpg'),
          initialScale: PhotoViewScale.covered(2),
          minScale: PhotoViewScale.contained(),
          maxScale: PhotoViewScale.covered(4),
        ),
      ),
    );
  }
}

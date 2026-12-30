import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:photo_view/photo_view.dart';
import 'package:photo_view_example/screens/common/example_scaffold.dart';

/// A double tap that zooms at the finger, instead of at the center.
class DoubleTapRecipe extends StatelessWidget {
  const DoubleTapRecipe({super.key});

  void _handleDoubleTap(PhotoViewDoubleTapNotification notification) {
    final controller = notification.controller;
    final metrics = notification.metrics;
    // The image is still loading.
    if (metrics == null) return;
    if (metrics.isZoomedIn) {
      controller.animateToScaleState(PhotoViewScaleState.initial);
    } else {
      controller.animateTo(
        scale: math.min(metrics.initialScale * 3, metrics.maxScale),
        focalPoint: notification.localPosition,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return RecipeScaffold(
      title: 'Double tap at the finger',
      description: 'Double tap a detail to zoom to it. Double tap again to go '
          'back.',
      child: PhotoViewCallbacks(
        onDoubleTap: _handleDoubleTap,
        child: const PhotoView(
          image: AssetImage('assets/large-image.jpg'),
          minScale: PhotoViewScale.contained(),
          maxScale: PhotoViewScale.covered(4),
        ),
      ),
    );
  }
}

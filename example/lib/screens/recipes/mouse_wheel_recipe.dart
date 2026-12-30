import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:photo_view/photo_view.dart';
import 'package:photo_view_example/screens/common/example_scaffold.dart';

/// Zooms with the wheel of the mouse, at the pointer.
class MouseWheelRecipe extends StatefulWidget {
  const MouseWheelRecipe({super.key});

  @override
  State<MouseWheelRecipe> createState() => _MouseWheelRecipeState();
}

class _MouseWheelRecipeState extends State<MouseWheelRecipe> {
  final _controller = PhotoViewController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _handlePointerSignal(PointerSignalEvent event) {
    if (event is! PointerScrollEvent) return;
    // The resolver lets only one widget react to the wheel. Without it, a list
    // around the photo would scroll while the photo zooms.
    GestureBinding.instance.pointerSignalResolver.register(
      event,
      (_) => _zoom(event),
    );
  }

  void _zoom(PointerScrollEvent event) {
    final metrics = _controller.value;
    if (metrics == null) return;
    _controller.jumpTo(
      scale: (metrics.scale * math.exp(-event.scrollDelta.dy / 200))
          .clamp(metrics.minScale, metrics.maxScale),
      focalPoint: event.localPosition,
    );
  }

  @override
  Widget build(BuildContext context) {
    return RecipeScaffold(
      title: 'Zoom with the mouse wheel',
      description: 'Turn the wheel over the photo. This one needs a mouse.',
      child: Listener(
        onPointerSignal: _handlePointerSignal,
        child: PhotoView(
          image: const AssetImage('assets/large-image.jpg'),
          controller: _controller,
          minScale: const PhotoViewScale.contained(),
          maxScale: const PhotoViewScale.covered(4),
        ),
      ),
    );
  }
}

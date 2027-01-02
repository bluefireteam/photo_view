import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:photo_view/photo_view.dart';
import 'package:photo_view_example/screens/common/example_scaffold.dart';

/// Fits the photo in the view, but never makes it bigger than it is.
///
/// The same as [BoxFit.scaleDown].
class ScaleDown extends PhotoViewScale {
  const ScaleDown();

  @override
  double resolve({required Size viewportSize, required Size childSize}) {
    final contained = const PhotoViewScale.contained()
        .resolve(viewportSize: viewportSize, childSize: childSize);
    return math.min(1, contained);
  }
}

class ScaleDownRecipe extends StatefulWidget {
  const ScaleDownRecipe({super.key});

  @override
  State<ScaleDownRecipe> createState() => _ScaleDownRecipeState();
}

class _ScaleDownRecipeState extends State<ScaleDownRecipe> {
  bool _isStretched = false;

  @override
  Widget build(BuildContext context) {
    final scale =
        _isStretched ? const PhotoViewScale.contained() : const ScaleDown();
    return RecipeScaffold(
      title: 'Never stretch a small photo',
      description: 'This photo has only 200 x 160 pixels.',
      control: SwitchListTile(
        title: const Text('Stretch it, as usual'),
        value: _isStretched,
        onChanged: (value) => setState(() => _isStretched = value),
      ),
      child: PhotoView(
        image: const AssetImage('assets/small-image.jpg'),
        initialScale: scale,
        // With "contained" here, it would be stretched again.
        minScale: scale,
        maxScale: const PhotoViewScale.covered(2),
      ),
    );
  }
}

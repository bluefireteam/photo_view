import 'package:flutter/material.dart';
import 'package:photo_view/photo_view.dart';
import 'package:photo_view_example/screens/common/example_scaffold.dart';

const _gap = 20.0;
const _images = [
  AssetImage('assets/gallery1.jpg'),
  AssetImage('assets/gallery2.jpg'),
  AssetImage('assets/gallery3.jpg'),
];

/// A gap between the photos, which is only there while swiping.
class GapRecipe extends StatelessWidget {
  const GapRecipe({super.key});

  @override
  Widget build(BuildContext context) {
    return RecipeScaffold(
      title: 'A gap between the photos',
      description: 'Swipe slowly. The gap is only there on the way.',
      child: LayoutBuilder(
        builder: (context, constraints) => OverflowBox(
          // Half of the gap is outside of the screen, at each side.
          maxWidth: constraints.maxWidth + _gap,
          child: PhotoViewGallery.builder(
            itemCount: _images.length,
            itemBuilder: (context, index) => Padding(
              padding: const EdgeInsets.symmetric(horizontal: _gap / 2),
              child: PhotoView(
                image: _images[index],
                minScale: const PhotoViewScale.contained(),
                maxScale: const PhotoViewScale.covered(4),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

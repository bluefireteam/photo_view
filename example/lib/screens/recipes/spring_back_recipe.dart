import 'package:flutter/material.dart';
import 'package:photo_view/photo_view.dart';
import 'package:photo_view_example/screens/common/example_scaffold.dart';

const _images = [
  AssetImage('assets/large-image.jpg'),
  AssetImage('assets/gallery1.jpg'),
  AssetImage('assets/gallery2.jpg'),
  AssetImage('assets/gallery3.jpg'),
];

/// Photos in a feed, which go back to their place when the fingers leave.
class SpringBackRecipe extends StatelessWidget {
  const SpringBackRecipe({super.key});

  @override
  Widget build(BuildContext context) {
    return RecipeScaffold(
      title: 'Back when the fingers leave',
      description: 'Pinch any photo and let go. One finger scrolls the list.',
      child: ListView.separated(
        itemCount: _images.length,
        separatorBuilder: (context, index) => const SizedBox(height: 20),
        itemBuilder: (context, index) => AspectRatio(
          aspectRatio: 4 / 3,
          child: PhotoViewCallbacks(
            onScaleEnd: (notification) => notification.controller
                .animateToScaleState(PhotoViewScaleState.initial),
            child: PhotoView(
              image: _images[index],
              initialScale: const PhotoViewScale.covered(),
              // Leaves the drags of one finger to the list.
              panEnabled: false,
              doubleTapEnabled: false,
            ),
          ),
        ),
      ),
    );
  }
}

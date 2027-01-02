import 'package:flutter/material.dart';
import 'package:photo_view/photo_view.dart';
import 'package:photo_view_example/screens/common/example_scaffold.dart';

const _images = [
  AssetImage('assets/gallery1.jpg'),
  AssetImage('assets/gallery2.jpg'),
  AssetImage('assets/gallery3.jpg'),
];

/// A gallery that never ends, in both directions.
class EndlessRecipe extends StatefulWidget {
  const EndlessRecipe({super.key});

  @override
  State<EndlessRecipe> createState() => _EndlessRecipeState();
}

class _EndlessRecipeState extends State<EndlessRecipe> {
  // Pages cannot be negative, so it starts far from zero to go backwards.
  final _pages = PageController(initialPage: _images.length * 1000);

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  Widget _buildPage(BuildContext context, int page) {
    final index = page % _images.length;
    return Stack(
      alignment: Alignment.bottomCenter,
      children: [
        PhotoView(
          image: _images[index],
          minScale: const PhotoViewScale.contained(),
          maxScale: const PhotoViewScale.covered(4),
        ),
        Padding(
          padding: const EdgeInsets.all(20),
          child: Text(
            'Photo ${index + 1} of ${_images.length}',
            style: const TextStyle(color: Colors.white, fontSize: 17),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return RecipeScaffold(
      title: 'A gallery that never ends',
      description: 'Swipe to any side. After the last photo comes the first.',
      child: PhotoViewGallery.builder(
        controller: _pages,
        itemBuilder: _buildPage,
      ),
    );
  }
}

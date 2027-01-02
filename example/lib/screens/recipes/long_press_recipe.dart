import 'package:flutter/material.dart';
import 'package:photo_view/photo_view.dart';
import 'package:photo_view_example/screens/common/example_scaffold.dart';

const _images = [
  AssetImage('assets/gallery1.jpg'),
  AssetImage('assets/gallery2.jpg'),
  AssetImage('assets/gallery3.jpg'),
];

/// A long press on a photo, for example to save it.
///
/// A [GestureDetector] around the [PhotoView] is enough.
class LongPressRecipe extends StatelessWidget {
  const LongPressRecipe({super.key});

  Future<void> _openMenu(BuildContext context, int index) {
    return showModalBottomSheet<void>(
      context: context,
      builder: (context) => SafeArea(
        child: ListTile(
          leading: const Icon(Icons.download),
          title: Text('Save photo ${index + 1}'),
          onTap: () => Navigator.pop(context),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return RecipeScaffold(
      title: 'A menu on a long press',
      description: 'Hold a finger on a photo to open a menu.',
      child: PhotoViewGallery.builder(
        itemCount: _images.length,
        itemBuilder: (context, index) => GestureDetector(
          onLongPress: () => _openMenu(context, index),
          child: PhotoView(
            image: _images[index],
            minScale: const PhotoViewScale.contained(),
            maxScale: const PhotoViewScale.covered(4),
          ),
        ),
      ),
    );
  }
}

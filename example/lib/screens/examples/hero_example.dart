import 'package:flutter/material.dart';
import 'package:photo_view/photo_view.dart';
import 'package:photo_view_example/screens/common/example_scaffold.dart';

const _image = AssetImage('assets/large-image.jpg');
const _tag = 'someTag';

class HeroExample extends StatelessWidget {
  const HeroExample({super.key});

  @override
  Widget build(BuildContext context) {
    return ExampleScaffold(
      title: 'Hero',
      body: Center(
        child: GestureDetector(
          onTap: () => openScreen(
            context,
            const PhotoView(
              image: _image,
              heroAttributes: PhotoViewHeroAttributes(tag: _tag),
            ),
          ),
          child: const Hero(
            tag: _tag,
            child: Image(image: _image, width: 350),
          ),
        ),
      ),
    );
  }
}

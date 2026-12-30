import 'package:flutter/material.dart';
import 'package:photo_view/photo_view.dart';
import 'package:photo_view_example/screens/common/example_scaffold.dart';

const _image = NetworkImage(
  'https://raw.githubusercontent.com/bluefireteam/photo_view/main/example/assets/large-image.jpg',
);
const _missingImage = NetworkImage('https://pudim.com.br/sss.jpg');

class NetworkExamples extends StatelessWidget {
  const NetworkExamples({super.key});

  @override
  Widget build(BuildContext context) {
    return ExampleScaffold(
      title: 'Network',
      body: ListView(
        children: [
          ExampleButton(
            title: 'Image from the internet (with custom loader)',
            builder: (context) => PhotoView(
              image: _image,
              loadingBuilder: (context, loadingProgress) => Center(
                child: Text(
                  switch (loadingProgress) {
                    ImageChunkEvent(
                      :final cumulativeBytesLoaded,
                      :final expectedTotalBytes?,
                    ) =>
                      '${100 * cumulativeBytesLoaded ~/ expectedTotalBytes}%',
                    _ => 'Loading',
                  },
                  style: const TextStyle(color: Colors.white),
                ),
              ),
            ),
          ),
          ExampleButton(
            title: 'Error image',
            builder: (context) => const PhotoView(
              image: _missingImage,
              backgroundDecoration: BoxDecoration(color: Color(0xffa1a1a1)),
            ),
          ),
          ExampleButton(
            title: 'Error image with custom error screen',
            builder: (context) => PhotoView(
              image: _missingImage,
              errorBuilder: (context, error, stackTrace) => Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Image.asset('assets/neat.gif'),
                  const Text(
                    'well, that went badly',
                    style: TextStyle(color: Colors.white),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

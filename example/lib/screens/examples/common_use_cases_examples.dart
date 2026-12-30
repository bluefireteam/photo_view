import 'package:flutter/material.dart';
import 'package:photo_view/photo_view.dart';
import 'package:photo_view_example/screens/common/example_scaffold.dart';

const _largeImage = AssetImage('assets/large-image.jpg');
const _smallImage = AssetImage('assets/small-image.jpg');

class CommonUseCasesExamples extends StatelessWidget {
  const CommonUseCasesExamples({super.key});

  @override
  Widget build(BuildContext context) {
    return ExampleScaffold(
      title: 'Common use cases',
      body: ListView(
        children: [
          ExampleButton(
            title: 'Large image',
            builder: (context) => const PhotoView(image: _largeImage),
          ),
          ExampleButton(
            title: 'Large image (filter quality: none)',
            builder: (context) => const PhotoView(
              image: _largeImage,
              filterQuality: FilterQuality.none,
            ),
          ),
          ExampleButton(
            title: 'Small image (custom background)',
            builder: (context) => const PhotoView(
              image: _smallImage,
              backgroundDecoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [Colors.white, Colors.grey],
                  stops: [0.1, 1],
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                ),
              ),
            ),
          ),
          ExampleButton(
            title: 'Small image (custom alignment)',
            builder: (context) => const PhotoView(
              image: _smallImage,
              backgroundDecoration: BoxDecoration(color: Colors.white),
              initialScale: PhotoViewScale.absolute(1),
              alignment: Alignment(0.5, 0),
            ),
          ),
          ExampleButton(
            title: 'Animated GIF',
            builder: (context) => const PhotoView(
              image: AssetImage('assets/neat.gif'),
            ),
          ),
          ExampleButton(
            title: 'Limited scale',
            builder: (context) => const PhotoView(
              image: _largeImage,
              minScale: PhotoViewScale.contained(0.8),
              maxScale: PhotoViewScale.covered(1.1),
              initialScale: PhotoViewScale.covered(1.1),
            ),
          ),
          ExampleButton(
            title: 'Strictly limited scale',
            builder: (context) => const PhotoView(
              image: _largeImage,
              minScale: PhotoViewScale.contained(0.8),
              maxScale: PhotoViewScale.covered(1.1),
              strictScale: true,
            ),
          ),
          ExampleButton(
            title: 'Custom initial scale',
            builder: (context) => const PhotoView(
              image: _largeImage,
              initialScale: PhotoViewScale.contained(0.7),
            ),
          ),
          ExampleButton(
            title: 'One tap to dismiss',
            builder: (context) => PhotoViewCallbacks(
              onTapUp: (notification) => Navigator.pop(context),
              child: const PhotoView(image: _largeImage),
            ),
          ),
          ExampleButton(
            title: 'No gestures',
            builder: (context) => const PhotoView(
              image: _largeImage,
              panEnabled: false,
              scaleEnabled: false,
              doubleTapEnabled: false,
            ),
          ),
        ],
      ),
    );
  }
}

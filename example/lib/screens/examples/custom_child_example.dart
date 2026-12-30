import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:photo_view/photo_view.dart';
import 'package:photo_view_example/screens/common/example_scaffold.dart';

class CustomChildExample extends StatefulWidget {
  const CustomChildExample({super.key});

  @override
  State<CustomChildExample> createState() => _CustomChildExampleState();
}

class _CustomChildExampleState extends State<CustomChildExample> {
  int _likes = 0;

  @override
  Widget build(BuildContext context) {
    return ExampleScaffold(
      title: 'Custom child',
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const ExampleDescription(
            'Example of usage with something different than an image',
          ),
          Expanded(
            child: PhotoView.customChild(
              childSize: const Size(300, 400),
              minScale: const PhotoViewScale.contained(0.8),
              maxScale: const PhotoViewScale.covered(4),
              child: ColoredBox(
                color: Colors.lightGreenAccent,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Text('Hello there, this is a text, that is a svg:'),
                    SvgPicture.asset('assets/firefox.svg', height: 250),
                    TextButton.icon(
                      onPressed: () => setState(() => _likes++),
                      icon: const Icon(Icons.favorite),
                      label: Text('And this is a button: $_likes'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

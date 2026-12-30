import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:photo_view/photo_view.dart';
import 'package:photo_view_example/screens/common/example_scaffold.dart';

const _image = AssetImage('assets/large-image.jpg');

class GestureRotationExample extends StatelessWidget {
  const GestureRotationExample({super.key});

  @override
  Widget build(BuildContext context) {
    return const ExampleScaffold(
      title: 'Rotation gesture',
      body: Column(
        children: [
          ExampleDescription(
            'Example using the option rotateEnabled, just pinch and rotate',
          ),
          Expanded(
            child: PhotoView(
              image: _image,
              maxScale: PhotoViewScale.covered(),
              initialScale: PhotoViewScale.contained(0.8),
              rotateEnabled: true,
            ),
          ),
        ],
      ),
    );
  }
}

class ProgrammaticRotationExample extends StatefulWidget {
  const ProgrammaticRotationExample({super.key});

  @override
  State<ProgrammaticRotationExample> createState() =>
      _ProgrammaticRotationExampleState();
}

class _ProgrammaticRotationExampleState
    extends State<ProgrammaticRotationExample> {
  final _controller = PhotoViewController();
  int _quarterTurns = 0;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ExampleScaffold(
      title: 'Rotation from code',
      body: Column(
        children: [
          const ExampleDescription(
            'Example without manual rotation, click the button to rotate',
          ),
          Expanded(
            child: PhotoView(
              image: _image,
              controller: _controller,
              maxScale: const PhotoViewScale.covered(),
              initialScale: const PhotoViewScale.contained(0.8),
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () {
          _quarterTurns++;
          _controller.animateTo(rotation: math.pi / 2 * _quarterTurns);
        },
        child: const Icon(Icons.rotate_right),
      ),
    );
  }
}

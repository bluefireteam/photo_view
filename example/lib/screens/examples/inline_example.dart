import 'package:flutter/material.dart';
import 'package:photo_view/photo_view.dart';
import 'package:photo_view_example/screens/common/example_scaffold.dart';

class InlineExample extends StatelessWidget {
  const InlineExample({super.key});

  @override
  Widget build(BuildContext context) {
    return ExampleScaffold(
      title: 'Inline usage',
      body: ListView(
        children: const [
          ExampleDescription('Example of usage in a contained context'),
          Padding(
            padding: EdgeInsets.all(20),
            child: SizedBox(
              height: 200,
              child: PhotoView(
                image: AssetImage('assets/large-image.jpg'),
                maxScale: PhotoViewScale.covered(2),
                minScale: PhotoViewScale.contained(0.8),
                initialScale: PhotoViewScale.covered(),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

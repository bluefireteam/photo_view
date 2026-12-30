import 'package:flutter/material.dart';
import 'package:photo_view/photo_view.dart';
import 'package:photo_view_example/screens/common/example_scaffold.dart';

const _image = AssetImage('assets/large-image.jpg');

class DialogExample extends StatelessWidget {
  const DialogExample({super.key});

  Future<void> _openDialog(BuildContext context) {
    return showDialog<void>(
      context: context,
      builder: (context) => const Dialog(
        clipBehavior: Clip.antiAlias,
        // The dialog is as big as the photo, until there is no more space.
        child: PhotoView(image: _image, shrinkWrap: true),
      ),
    );
  }

  void _openBottomSheet(BuildContext context) {
    showBottomSheet(
      context: context,
      builder: (context) => const PhotoViewGestureDetectorScope(
        axis: Axis.vertical,
        child: PhotoView(image: _image),
      ),
    );
  }

  Future<void> _openModalBottomSheet(BuildContext context) {
    return showModalBottomSheet<void>(
      context: context,
      clipBehavior: Clip.antiAlias,
      builder: (context) => const SizedBox(
        height: 250,
        // A drag down closes the sheet, unless the photo can be panned down.
        child: PhotoViewGestureDetectorScope(
          axis: Axis.vertical,
          child: PhotoView(
            image: _image,
            initialScale: PhotoViewScale.covered(),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ExampleScaffold(
      title: 'Dialogs integration',
      body: Builder(
        builder: (context) => Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            spacing: 20,
            children: [
              FilledButton(
                onPressed: () => _openDialog(context),
                child: const Text('Dialog'),
              ),
              FilledButton(
                onPressed: () => _openBottomSheet(context),
                child: const Text('Bottom sheet'),
              ),
              FilledButton(
                onPressed: () => _openModalBottomSheet(context),
                child: const Text('Modal bottom sheet'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

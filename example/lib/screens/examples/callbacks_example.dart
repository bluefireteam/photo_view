import 'package:flutter/material.dart';
import 'package:photo_view/photo_view.dart';

const _images = [
  AssetImage('assets/gallery1.jpg'),
  AssetImage('assets/gallery2.jpg'),
  AssetImage('assets/gallery3.jpg'),
];

/// One [PhotoViewCallbacks] around a gallery hears about all of its photos.
class CallbacksExample extends StatefulWidget {
  const CallbacksExample({super.key});

  @override
  State<CallbacksExample> createState() => _CallbacksExampleState();
}

class _CallbacksExampleState extends State<CallbacksExample> {
  final _zoomedPages = <int>{};
  int _page = 0;
  String _lastEvent = 'Tap, double tap or pinch a photo';

  void _show(String event) => setState(() => _lastEvent = event);

  void _updateZoomedPages(PhotoViewTransformNotification notification) {
    final page = notification.pageIndex!;
    final isZoomedIn = notification.metrics.isZoomedIn;
    if (isZoomedIn == _zoomedPages.contains(page)) return;
    setState(() {
      isZoomedIn ? _zoomedPages.add(page) : _zoomedPages.remove(page);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      extendBodyBehindAppBar: true,
      appBar: _zoomedPages.contains(_page)
          ? null
          : AppBar(title: const Text('Callbacks')),
      body: Stack(
        alignment: Alignment.bottomCenter,
        children: [
          PhotoViewCallbacks(
            onTapUp: (notification) {
              final pixel = notification.childPosition;
              _show(
                pixel == null
                    ? 'Tapped next to photo ${notification.pageIndex}'
                    : 'Tapped photo ${notification.pageIndex} at the pixel '
                        '${pixel.dx.floor()}, ${pixel.dy.floor()}',
              );
            },
            onDoubleTap: (notification) {
              _show('Double tapped photo ${notification.pageIndex}');
            },
            onScaleStateChanged: (notification) {
              _show('Photo ${notification.pageIndex} is now '
                  '${notification.scaleState.name}');
            },
            onTransformChanged: _updateZoomedPages,
            child: PhotoViewGallery(
              onPageChanged: (index) => setState(() => _page = index),
              children: [
                for (final image in _images)
                  PhotoView(
                    image: image,
                    minScale: const PhotoViewScale.contained(),
                    maxScale: const PhotoViewScale.covered(4),
                  ),
              ],
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Text(
                _lastEvent,
                style: const TextStyle(color: Colors.white),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

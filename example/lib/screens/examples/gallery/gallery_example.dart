import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:photo_view/photo_view.dart';
import 'package:photo_view_example/screens/common/example_scaffold.dart';
import 'package:photo_view_example/screens/examples/gallery/gallery_example_item.dart';

class GalleryExample extends StatefulWidget {
  const GalleryExample({super.key});

  @override
  State<GalleryExample> createState() => _GalleryExampleState();
}

class _GalleryExampleState extends State<GalleryExample> {
  bool _isVertical = false;

  @override
  Widget build(BuildContext context) {
    return ExampleScaffold(
      title: 'Gallery',
      body: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            spacing: 10,
            children: [
              for (final (index, item) in galleryItems.indexed)
                if (!item.isSvg)
                  GalleryExampleItemThumbnail(
                    item: item,
                    onTap: () => openScreen(
                      context,
                      GalleryScreen(
                        items: galleryItems,
                        initialIndex: index,
                        scrollDirection:
                            _isVertical ? Axis.vertical : Axis.horizontal,
                      ),
                    ),
                  ),
            ],
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Text('Vertical'),
              Checkbox(
                value: _isVertical,
                onChanged: (value) => setState(() => _isVertical = value!),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class GalleryScreen extends StatefulWidget {
  const GalleryScreen({
    required this.items,
    this.initialIndex = 0,
    this.scrollDirection = Axis.horizontal,
    super.key,
  });

  final List<GalleryExampleItem> items;
  final int initialIndex;
  final Axis scrollDirection;

  @override
  State<GalleryScreen> createState() => _GalleryScreenState();
}

class _GalleryScreenState extends State<GalleryScreen> {
  late final _pageController = PageController(initialPage: widget.initialIndex);
  late int _index = widget.initialIndex;

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  Widget _buildPage(BuildContext context, int index) {
    final item = widget.items[index];
    final minScale = PhotoViewScale.contained(0.5 + index / 10);
    const maxScale = PhotoViewScale.covered(4.1);
    final heroAttributes = PhotoViewHeroAttributes(tag: item.id);
    if (item.isSvg) {
      return PhotoView.customChild(
        childSize: const Size(300, 300),
        minScale: minScale,
        maxScale: maxScale,
        heroAttributes: heroAttributes,
        child: SvgPicture.asset(item.asset),
      );
    }
    return PhotoView(
      image: AssetImage(item.asset),
      minScale: minScale,
      maxScale: maxScale,
      heroAttributes: heroAttributes,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        alignment: Alignment.bottomRight,
        children: [
          PhotoViewGallery.builder(
            physics: const BouncingScrollPhysics(),
            controller: _pageController,
            scrollDirection: widget.scrollDirection,
            onPageChanged: (index) => setState(() => _index = index),
            itemCount: widget.items.length,
            itemBuilder: _buildPage,
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Text(
                'Image ${_index + 1}',
                style: const TextStyle(color: Colors.white, fontSize: 17),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

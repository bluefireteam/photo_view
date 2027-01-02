import 'package:flutter/widgets.dart';

class GalleryExampleItem {
  const GalleryExampleItem({
    required this.id,
    required this.asset,
    this.isSvg = false,
  });

  final String id;
  final String asset;
  final bool isSvg;
}

class GalleryExampleItemThumbnail extends StatelessWidget {
  const GalleryExampleItemThumbnail({
    required this.item,
    required this.onTap,
    super.key,
  });

  final GalleryExampleItem item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Hero(tag: item.id, child: Image.asset(item.asset, height: 80)),
    );
  }
}

const galleryItems = [
  GalleryExampleItem(id: 'tag1', asset: 'assets/gallery1.jpg'),
  GalleryExampleItem(id: 'tag2', asset: 'assets/firefox.svg', isSvg: true),
  GalleryExampleItem(id: 'tag3', asset: 'assets/gallery2.jpg'),
  GalleryExampleItem(id: 'tag4', asset: 'assets/gallery3.jpg'),
];

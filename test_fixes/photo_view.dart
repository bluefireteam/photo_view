// Code for photo_view 0.15. The file photo_view.dart.expect has what
// `dart fix` turns it into, with the renames of lib/fix_data.yaml.
//
// To check it, run `dart fix --compare-to-golden` in this directory.
import 'package:flutter/widgets.dart';
import 'package:photo_view/photo_view.dart';

Widget photo(ImageProvider provider, ScaleStateCycle cycle) {
  return PhotoView(
    imageProvider: provider,
    basePosition: Alignment.topCenter,
    customSize: const Size(200, 100),
    tightMode: true,
    gestureDetectorBehavior: HitTestBehavior.opaque,
    enableRotation: true,
    enablePanAlways: true,
    scaleStateCycle: cycle,
  );
}

Widget custom(Widget child, LoadingBuilder builder) {
  return PhotoView.customChild(
    basePosition: Alignment.topCenter,
    customSize: const Size(200, 100),
    tightMode: true,
    gestureDetectorBehavior: HitTestBehavior.opaque,
    enableRotation: true,
    enablePanAlways: true,
    child: child,
  );
}

Widget gallery(ImageProvider provider, PageController controller) {
  return PhotoViewGallery(
    pageController: controller,
    scrollPhysics: const BouncingScrollPhysics(),
    pageOptions: [
      PhotoViewGalleryPageOptions(imageProvider: provider),
      PhotoViewGalleryPageOptions.customChild(
        basePosition: Alignment.topCenter,
        child: const Text('page'),
      ),
    ],
  );
}

Widget lazyGallery(ImageProvider provider, PageController controller) {
  return PhotoViewGallery.builder(
    pageController: controller,
    scrollPhysics: const BouncingScrollPhysics(),
    itemCount: 3,
    builder: (context, index) {
      return PhotoViewGalleryPageOptions(imageProvider: provider);
    },
  );
}

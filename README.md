# Flutter Photo View

[![Tests status](https://img.shields.io/github/actions/workflow/status/bluefireteam/photo_view/ci.yml?branch=main)](https://github.com/bluefireteam/photo_view/actions) [![Pub](https://img.shields.io/pub/v/photo_view.svg?style=popout)](https://pub.dev/packages/photo_view) [![Chat](https://img.shields.io/discord/509714518008528896)](https://discord.gg/pxrBmy4)

A simple zoomable image/content widget for Flutter.

PhotoView enables images to be zoomed and panned with user gestures such as pinch, rotate and drag.

It can also show any widget instead of an image, such as a Container, a Text or an SVG.

Even though it is super simple to use, PhotoView is extremely customizable through its options and its controller.

> Coming from version 0.15 or older? Follow the [migration guide](https://github.com/bluefireteam/photo_view/blob/main/MIGRATION.md).

## Installation

Add `photo_view` as a dependency in your pubspec.yaml file. For example, with this command:

```sh
flutter pub add photo_view
```

It needs Flutter 3.27 or newer.

Import Photo View:

```dart
import 'package:photo_view/photo_view.dart';
```

## Docs & API

The [API Docs](https://pub.dev/documentation/photo_view/latest/photo_view/photo_view-library.html) have detailed information about how to use PhotoView.

If you want to see it in practice, check the [example app](https://github.com/bluefireteam/photo_view/tree/main/example/lib) that explores most of Photo View's use cases.

If you want to do something that is not an option of PhotoView, there may be a [recipe](#recipes) for it.

## (Very) Basic usage

Given an `ImageProvider` (such as [AssetImage](https://api.flutter.dev/flutter/painting/AssetImage-class.html) or [NetworkImage](https://api.flutter.dev/flutter/painting/NetworkImage-class.html)):

```dart
@override
Widget build(BuildContext context) {
  return const PhotoView(
    image: AssetImage('assets/large-image.jpg'),
  );
}
```

Result:

![In action](https://user-images.githubusercontent.com/6718144/56463745-45ec0380-63b0-11e9-8e56-0dba5deabb1a.gif)

It takes all the space it can. Pinch to zoom, drag to pan, and double tap to go through a few scales.

Read more about the `PhotoView` widget [here](https://pub.dev/documentation/photo_view/latest/photo_view/PhotoView-class.html).

## Scale

By default, the photo starts at the biggest scale at which all of it is visible, and there are no limits. A pinch can then make the photo so small that nobody can see it, so you probably want to set `minScale` and `maxScale`. Those two and `initialScale` take a `PhotoViewScale`:

| Scale | How big the photo is |
| --- | --- |
| `PhotoViewScale.contained()` | The whole photo is visible, like `BoxFit.contain` |
| `PhotoViewScale.covered()` | The photo leaves no part of the view empty, like `BoxFit.cover` |
| `PhotoViewScale.absolute(1)` | The photo has its original size |

The first two depend on the size of the view and of the photo, and you can multiply them. For example:

```dart
const PhotoView(
  image: AssetImage('assets/large-image.jpg'),
  // The whole photo.
  initialScale: PhotoViewScale.contained(),
  // A bit smaller than that.
  minScale: PhotoViewScale.contained(0.8),
  // Twice as big as what covers the view.
  maxScale: PhotoViewScale.covered(2),
)
```

When a pinch goes past a limit, the photo goes back to it once the fingers leave. If you prefer that the pinch stops at the limit, set `strictScale` to `true`.

You can also create your own scale, by extending `PhotoViewScale`. There is an example of that in the recipe to [keep small images at their original size](#keep-small-images-at-their-original-size).

Read more about the scales [here](https://pub.dev/documentation/photo_view/latest/photo_view/PhotoViewScale-class.html).

## Gestures

Each gesture has its own option. All of them are on by default, except for the rotation:

| Option | Gesture |
| --- | --- |
| `panEnabled` | A drag moves the photo |
| `scaleEnabled` | A pinch zooms |
| `doubleTapEnabled` | A double tap goes to the next scale of `scaleStateCycle` |
| `rotateEnabled` | A twist with two fingers rotates the photo |

For example, this photo can also be rotated:

```dart
const PhotoView(
  image: AssetImage('assets/large-image.jpg'),
  rotateEnabled: true,
)
```

## Loading and errors

While the image loads, PhotoView shows a small progress indicator. If the image cannot be loaded, it shows a drawing of a broken image. You can show your own widgets instead, with `loadingBuilder` and `errorBuilder`. For example:

```dart
PhotoView(
  image: const NetworkImage('https://example.com/large-image.jpg'),
  loadingBuilder: (context, loadingProgress) {
    final loaded = loadingProgress?.cumulativeBytesLoaded;
    final total = loadingProgress?.expectedTotalBytes;
    return Center(
      child: CircularProgressIndicator(
        value: loaded == null || total == null ? null : loaded / total,
      ),
    );
  },
  errorBuilder: (context, error, stackTrace) {
    return const Center(child: Icon(Icons.broken_image, color: Colors.red));
  },
)
```

The `loadingProgress` is null until the first part of the image arrives. Its `expectedTotalBytes` is null when nobody knows how big the image is, for example because the server does not tell.

**Note:** The `backgroundDecoration` is not behind the widgets of these builders. Give them a background of their own if they need one.

## Custom child

To zoom something that is not an image, use `PhotoView.customChild`. For example, it can be a text, a chart or an SVG:

```dart
const PhotoView.customChild(
  childSize: Size(220, 250),
  child: ColoredBox(
    color: Colors.white,
    child: Center(child: Text('Hello there, this is a text')),
  ),
)
```

The child is always laid out with its `childSize`, and then it is scaled. By default, that is the size of the PhotoView.

The gestures of the child work as usual, so there can be buttons in it. See the code of the [example](https://github.com/bluefireteam/photo_view/blob/main/example/lib/screens/examples/custom_child_example.dart), which has a text, an SVG and a button.

## Gallery

To show several images and let the user change between them, use `PhotoViewGallery`. In this example, `images` is a list of `ImageProvider`s:

```dart
PhotoViewGallery.builder(
  itemCount: images.length,
  itemBuilder: (context, index) => PhotoView(
    image: images[index],
    minScale: const PhotoViewScale.contained(0.8),
    maxScale: const PhotoViewScale.covered(2),
  ),
)
```

Gallery sample in the example app:

![In action](https://user-images.githubusercontent.com/6718144/56463769-e93d1880-63b0-11e9-8586-55827c95b89c.gif)

See the code [here](https://github.com/bluefireteam/photo_view/blob/main/example/lib/screens/examples/gallery/gallery_example.dart).

It is a [PageView](https://api.flutter.dev/flutter/widgets/PageView-class.html) that knows when a drag is for the photo and when it is for the page. That is why it has the parameters of a `PageView`, such as `controller`, `onPageChanged`, `physics` and `scrollDirection`.

Each page is just a widget, so you can put anything around or on top of the photo. For example, each of these pages has a text on it:

```dart
PhotoViewGallery.builder(
  itemCount: images.length,
  itemBuilder: (context, index) => Stack(
    children: [
      PhotoView(image: images[index]),
      Text('Photo ${index + 1} of ${images.length}'),
    ],
  ),
)
```

**Note:** A page that leaves the screen is disposed of, and its photo is not zoomed anymore when it comes back. If you want to keep it as it was, set `wantKeepAlive` to `true` in its PhotoView.

Read more about the gallery [here](https://pub.dev/documentation/photo_view/latest/photo_view/PhotoViewGallery-class.html).

## Hero animation

To make the photo fly from one screen to another, give `heroAttributes` the same tag as the [Hero](https://api.flutter.dev/flutter/widgets/Hero-class.html) of the other screen. For example:

```dart
// screen1
Hero(
  tag: 'someTag',
  child: Image.asset('assets/large-image.jpg', width: 150),
)

// screen2
const PhotoView(
  image: AssetImage('assets/large-image.jpg'),
  heroAttributes: PhotoViewHeroAttributes(tag: 'someTag'),
)
```

In a gallery, each photo needs a tag of its own.

**Note:** There is no hero until the image loads. If nothing flies, the image was not ready when the second screen was pushed. That happens, for example, when the first screen shows a smaller version of the image. Load the big one earlier, with [precacheImage](https://api.flutter.dev/flutter/widgets/precacheImage.html).

Read more about the hero animation [here](https://pub.dev/documentation/photo_view/latest/photo_view/PhotoViewHeroAttributes-class.html).

## Callbacks

To know when a photo is tapped, zoomed, loaded and so on, put a `PhotoViewCallbacks` around it. For example, this one closes the screen, hides an app bar and logs the errors:

```dart
PhotoViewCallbacks(
  onTapUp: (notification) => Navigator.pop(context),
  onScaleStateChanged: (notification) {
    setState(() => isAppBarVisible = !notification.isZoomedIn);
  },
  onImageError: (notification) => debugPrint('${notification.error}'),
  child: const PhotoView(image: AssetImage('assets/large-image.jpg')),
)
```

**Note:** If you hide an app bar in this way, put it on top of the photo, with `extendBodyBehindAppBar: true` in the `Scaffold`. Otherwise, the photo changes its size when the app bar goes away.

These are all the callbacks:

| Callback | Called when |
| --- | --- |
| `onTapDown` | a finger touches the photo, and it may be a tap |
| `onTapUp`, `onTapCancel` | it was a tap, or it was not |
| `onDoubleTap` | the photo is tapped twice |
| `onScaleStart`, `onScaleUpdate`, `onScaleEnd` | fingers pan, zoom or rotate the photo |
| `onScaleStateChanged` | the photo zooms in or out |
| `onTransformChanged` | the photo moves, for any reason |
| `onImageLoaded`, `onImageError` | the image loads, or fails to |

Each callback receives a notification, which knows the page of the gallery (`pageIndex`), how the photo is shown (`metrics`) and the `controller` of the photo. Those of taps also know which pixel is under the finger (`childPosition`).

You can use that `controller` to move the photo from a callback. The recipe to [zoom in where the user double taps](#zoom-in-where-the-user-double-taps) does that.

One `PhotoViewCallbacks` is enough for a whole gallery. For example, this one closes the gallery, and tells the previous screen which photo was tapped:

```dart
PhotoViewCallbacks(
  onTapUp: (notification) => Navigator.pop(context, notification.pageIndex),
  child: PhotoViewGallery(
    children: [for (final image in images) PhotoView(image: image)],
  ),
)
```

**Note:** Each page of a gallery has its own zoom. To hide an app bar there, follow the sample in the docs of [PhotoViewGallery](https://pub.dev/documentation/photo_view/latest/photo_view/PhotoViewGallery-class.html).

For any other gesture, put a `GestureDetector` around the PhotoView. For example, there is a recipe to [open a menu on a long press](#open-a-menu-on-a-long-press).

Like the ones of a scroll view, these are [notifications](https://api.flutter.dev/flutter/widgets/Notification-class.html) that bubble up the widget tree. To handle several of them in one place, for example to log them, you can listen to `PhotoViewNotification` with a [NotificationListener](https://api.flutter.dev/flutter/widgets/NotificationListener-class.html) instead.

**Note:** Taps are only sent if there is a `PhotoViewCallbacks` that asks for them. A `NotificationListener` alone is not enough.

Read more about the callbacks [here](https://pub.dev/documentation/photo_view/latest/photo_view/PhotoViewCallbacks-class.html).

## Usage with a controller

When you need to move the photo from your own code, or to know at any time how it is shown, `PhotoViewController` is the way to go.

Since it follows the standard controller pattern found in widgets like `PageView` and `ListView`, whoever instantiates it should `dispose` it afterwards. For example, this widget shows the scale of a photo, and has a button to zoom in:

```dart
class _ExampleWidgetState extends State<ExampleWidget> {
  final controller = PhotoViewController();

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Expanded(
          child: PhotoView(
            image: const AssetImage('assets/large-image.jpg'),
            controller: controller,
          ),
        ),
        ValueListenableBuilder(
          valueListenable: controller,
          builder: (context, metrics, child) {
            // It is null until the image loads.
            return Text('Scale applied: ${metrics?.scale}');
          },
        ),
        TextButton(
          onPressed: () => controller.animateTo(scale: 2),
          child: const Text('Zoom in'),
        ),
      ],
    );
  }
}
```

These are the things that it can do:

| Method | What it does |
| --- | --- |
| `jumpTo` | Changes the `position`, the `scale` and the `rotation` at once |
| `animateTo` | Does the same little by little |
| `animateToScaleState` | Goes to the scale of a `PhotoViewScaleState`, such as `covering`, the way that a double tap does |
| `reset` | Jumps back to how the photo started |

`controller.value` has how the photo is shown now. It is null until the photo is shown for the first time.

**Note:** Use a controller for only one PhotoView at a time. In a gallery, that means one for each page.

In the example app, we can see what can be achieved with a controller:

![In action](https://user-images.githubusercontent.com/6718144/56464051-3328fd00-63b7-11e9-9c4d-73b04f72a81e.gif)

See the code [here](https://github.com/bluefireteam/photo_view/blob/main/example/lib/screens/examples/controller_example.dart), and read more about the controller [here](https://pub.dev/documentation/photo_view/latest/photo_view/PhotoViewController-class.html).

## Inside of dialogs, sheets and other widgets that are dragged

If the PhotoView is inside of a widget that is dragged, such as a [Dismissible](https://api.flutter.dev/flutter/widgets/Dismissible-class.html), a `PageView` or a bottom sheet, put a `PhotoViewGestureDetectorScope` around it. A drag then moves the photo as long as it can move that way, and the widget around it otherwise. For example, a swipe down closes this screen, unless the photo is zoomed and not at its top edge:

```dart
Dismissible(
  key: const ValueKey('photo'),
  direction: DismissDirection.down,
  onDismissed: (direction) => Navigator.pop(context),
  child: const PhotoViewGestureDetectorScope(
    axis: Axis.vertical,
    child: PhotoView(image: AssetImage('assets/large-image.jpg')),
  ),
)
```

A `PhotoViewGallery` already does this for its own direction.

In a dialog, `shrinkWrap` is useful. It makes the PhotoView only as big as its content:

```dart
showDialog<void>(
  context: context,
  builder: (context) => const Dialog(
    child: PhotoView(
      image: AssetImage('assets/large-image.jpg'),
      shrinkWrap: true,
    ),
  ),
);
```

## Recipes

These are things that PhotoView does with a few lines of your own code. Each of them has a screen in the [example app](https://github.com/bluefireteam/photo_view/tree/main/example/lib/screens/recipes), so you can try it before you copy it.

- [Zoom in where the user double taps](#zoom-in-where-the-user-double-taps)
- [Open a menu on a long press](#open-a-menu-on-a-long-press)
- [Reset the zoom when the fingers leave the screen](#reset-the-zoom-when-the-fingers-leave-the-screen)
- [Make a fling go further when it is faster](#make-a-fling-go-further-when-it-is-faster)
- [Add space between the photos of a gallery](#add-space-between-the-photos-of-a-gallery)
- [Make an infinite gallery](#make-an-infinite-gallery)
- [Keep small images at their original size](#keep-small-images-at-their-original-size)
- [Remove the tap delay of buttons in a custom child](#remove-the-tap-delay-of-buttons-in-a-custom-child)

All of them import Photo View and the Material library. In the code, `images` is a list of `ImageProvider`s.

### Zoom in where the user double taps

By default, a double tap zooms around the center of the photo. This one zooms to the detail that was tapped, and the next double tap goes back.

It works because `onDoubleTap` is called before the photo zooms, and a movement that you start there replaces the default one. What is at the `focalPoint` stays under the finger.

```dart
import 'dart:math' as math;

PhotoViewCallbacks(
  onDoubleTap: (notification) {
    final controller = notification.controller;
    final metrics = notification.metrics;
    if (metrics == null) return; // The image is still loading.
    if (metrics.isZoomedIn) {
      controller.animateToScaleState(PhotoViewScaleState.initial);
    } else {
      controller.animateTo(
        scale: math.min(metrics.initialScale * 3, metrics.maxScale),
        focalPoint: notification.localPosition,
      );
    }
  },
  child: const PhotoView(
    image: AssetImage('assets/large-image.jpg'),
    minScale: PhotoViewScale.contained(),
    maxScale: PhotoViewScale.covered(4),
  ),
)
```

See the full version [here](https://github.com/bluefireteam/photo_view/blob/main/example/lib/screens/recipes/double_tap_recipe.dart).

### Open a menu on a long press

This is useful to save or to share a photo, for example. PhotoView does not use long presses, so a `GestureDetector` around it gets them, and the photo can still be zoomed and panned.

```dart
PhotoViewGallery.builder(
  itemCount: images.length,
  itemBuilder: (context, index) => GestureDetector(
    onLongPress: () => showModalBottomSheet<void>(
      context: context,
      builder: (context) => SafeArea(
        child: ListTile(
          leading: const Icon(Icons.download),
          title: Text('Save photo ${index + 1}'),
          // Save the photo here.
          onTap: () => Navigator.pop(context),
        ),
      ),
    ),
    child: PhotoView(image: images[index]),
  ),
)
```

See the full version [here](https://github.com/bluefireteam/photo_view/blob/main/example/lib/screens/recipes/long_press_recipe.dart).

### Reset the zoom when the fingers leave the screen

This is useful for the photos of a feed: pinch one to have a closer look, and it goes back to its place when you let it go.

It works because `onScaleEnd` is called when the fingers leave, and the `controller` of the notification can take the photo back to its initial scale. With `panEnabled: false`, a drag with one finger scrolls the list instead of moving the photo.

```dart
ListView.builder(
  itemCount: images.length,
  itemBuilder: (context, index) => AspectRatio(
    aspectRatio: 4 / 3,
    child: PhotoViewCallbacks(
      onScaleEnd: (notification) => notification.controller
          .animateToScaleState(PhotoViewScaleState.initial),
      child: PhotoView(
        image: images[index],
        initialScale: const PhotoViewScale.covered(),
        // Leaves the drags of one finger to the list.
        panEnabled: false,
        doubleTapEnabled: false,
      ),
    ),
  ),
)
```

See the full version [here](https://github.com/bluefireteam/photo_view/blob/main/example/lib/screens/recipes/spring_back_recipe.dart).

### Make a fling go further when it is faster

By default, a fling always moves the photo by the same distance, however fast the finger is. With this widget around a PhotoView, or around a whole gallery, the photo has inertia: the distance depends on the speed.

It works because `onScaleEnd` knows how fast the finger was, and an `animateTo` in it replaces the default fling. The end of a pinch and a photo that is past its limits are left to PhotoView.

```dart
class LongerFlings extends StatefulWidget {
  const LongerFlings({required this.child, super.key});

  final Widget child;

  @override
  State<LongerFlings> createState() => _LongerFlingsState();
}

class _LongerFlingsState extends State<LongerFlings> {
  /// The last time that there were two fingers on the photo.
  DateTime _lastPinch = DateTime(0);

  void _handleScaleUpdate(PhotoViewScaleUpdateNotification notification) {
    if (notification.details.pointerCount > 1) _lastPinch = DateTime.now();
  }

  void _handleScaleEnd(PhotoViewScaleEndNotification notification) {
    final details = notification.details;
    final metrics = notification.metrics;
    // Two fingers never leave at the same moment, and the last one is fast.
    final isPinch = details.pointerCount > 0 ||
        DateTime.now().difference(_lastPinch).inMilliseconds < 100;
    final isWithinLimits =
        metrics.scale >= metrics.minScale && metrics.scale <= metrics.maxScale;
    // The photo already knows how to end a pinch, and how to go back to its
    // limits.
    if (isPinch || !isWithinLimits) return;
    notification.controller.animateTo(
      position: metrics.position + details.velocity.pixelsPerSecond * 0.2,
      duration: const Duration(milliseconds: 600),
      curve: Curves.decelerate,
    );
  }

  @override
  Widget build(BuildContext context) {
    return PhotoViewCallbacks(
      onScaleUpdate: _handleScaleUpdate,
      onScaleEnd: _handleScaleEnd,
      child: widget.child,
    );
  }
}
```

See the full version [here](https://github.com/bluefireteam/photo_view/blob/main/example/lib/screens/recipes/fling_recipe.dart).

### Add space between the photos of a gallery

This leaves a gap between two photos while the user swipes, and none when a photo is at rest.

It works because the gallery is a bit wider than the screen, and each page has a padding of the same size. Half of the gap is then outside of the screen, at each side.

```dart
LayoutBuilder(
  builder: (context, constraints) => OverflowBox(
    // The gap, and twice the padding of a page.
    maxWidth: constraints.maxWidth + 20,
    child: PhotoViewGallery.builder(
      itemCount: images.length,
      itemBuilder: (context, index) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10),
        child: PhotoView(image: images[index]),
      ),
    ),
  ),
)
```

See the full version [here](https://github.com/bluefireteam/photo_view/blob/main/example/lib/screens/recipes/gap_recipe.dart).

### Make an infinite gallery

In this gallery, the first photo comes after the last one, in a loop.

It works because a gallery without an `itemCount` has no last page, and the remainder of the page tells which photo to show. A page cannot be negative, so the gallery starts far from the first one to be able to go backwards.

```dart
class InfiniteGallery extends StatefulWidget {
  const InfiniteGallery({required this.images, super.key});

  final List<ImageProvider> images;

  @override
  State<InfiniteGallery> createState() => _InfiniteGalleryState();
}

class _InfiniteGalleryState extends State<InfiniteGallery> {
  late final _pages = PageController(initialPage: widget.images.length * 1000);

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return PhotoViewGallery.builder(
      controller: _pages,
      itemBuilder: (context, page) {
        return PhotoView(image: widget.images[page % widget.images.length]);
      },
    );
  }
}
```

See the full version [here](https://github.com/bluefireteam/photo_view/blob/main/example/lib/screens/recipes/endless_recipe.dart).

### Keep small images at their original size

By default, an image that is smaller than the screen is stretched until it fits. With this scale it keeps its original size, and only the images that are too big are scaled, like `BoxFit.scaleDown` does.

It works because you can extend `PhotoViewScale` to compute any scale. Use it for `minScale` too, otherwise the limit of the scale can stretch the image again.

```dart
import 'dart:math' as math;

class ScaleDown extends PhotoViewScale {
  const ScaleDown();

  @override
  double resolve({required Size viewportSize, required Size childSize}) {
    final contained = const PhotoViewScale.contained()
        .resolve(viewportSize: viewportSize, childSize: childSize);
    return math.min(1, contained);
  }
}

const PhotoView(
  image: AssetImage('assets/small-image.jpg'),
  initialScale: ScaleDown(),
  minScale: ScaleDown(),
)
```

See the full version [here](https://github.com/bluefireteam/photo_view/blob/main/example/lib/screens/recipes/scale_down_recipe.dart).

### Remove the tap delay of buttons in a custom child

By default, a button in a custom child waits 300 milliseconds before it answers, because its tap may be the first one of a double tap that zooms. If you do not need the double tap, turn it off, and every tap works at once. The user can still zoom with a pinch.

```dart
PhotoView.customChild(
  childSize: const Size(300, 300),
  doubleTapEnabled: false,
  child: Center(
    child: IconButton(
      onPressed: () => debugPrint('Pressed'),
      icon: const Icon(Icons.lightbulb),
    ),
  ),
)
```

The same is true for `onTapUp` of a `PhotoViewCallbacks`, unless it also has an `onDoubleTap`.

See the full version [here](https://github.com/bluefireteam/photo_view/blob/main/example/lib/screens/recipes/instant_buttons_recipe.dart).

## More screenshots

| **Custom background, <br>small image <br>and custom alignment** | **Limited scale** | **Hero animation** |
| ------------- | ------------- | ------------- |
| ![In action](https://user-images.githubusercontent.com/6718144/56464128-ff4ed700-63b8-11e9-802e-a933b3e79ea3.gif) | ![In action](https://user-images.githubusercontent.com/6718144/56464182-23f77e80-63ba-11e9-87a9-4838ef20af7e.gif) | ![In action](https://user-images.githubusercontent.com/6718144/56464202-9700f500-63ba-11e9-9f47-14e8bf441958.gif) |
| **Part of the screen** | **Custom child** |
| ![In action](https://user-images.githubusercontent.com/6718144/56464215-d92a3680-63ba-11e9-9c37-d4796e992123.gif) | ![In action](https://user-images.githubusercontent.com/6718144/56464225-1b537800-63bb-11e9-9c5b-ea8632c99969.gif) |

## Support us

You can support us by becoming a patron on Patreon, any support is much appreciated.

[![Patreon](https://c5.patreon.com/external/logo/become_a_patron_button.png)](https://www.patreon.com/fireslime)

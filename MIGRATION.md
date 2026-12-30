# Migration guide

## From 0.15 to 1.0

Version 1.0 is a rewrite with a new API. Everything that 0.15 could do is still there, and some of it has another name.

Follow these steps from top to bottom. The first one does most of the renames for you. After it, the analyzer points at each place that is left, and the tables of the other steps have what to write there instead.

- [1. Update the package and run dart fix](#1-update-the-package-and-run-dart-fix)
- [2. Change the parameters of PhotoView](#2-change-the-parameters-of-photoview)
- [3. Give the scales a type](#3-give-the-scales-a-type)
- [4. Move the callbacks to PhotoViewCallbacks](#4-move-the-callbacks-to-photoviewcallbacks)
- [5. Use one controller instead of two](#5-use-one-controller-instead-of-two)
- [6. Return widgets from the gallery](#6-return-widgets-from-the-gallery)
- [7. Check what looks or behaves differently](#7-check-what-looks-or-behaves-differently)

### 1. Update the package and run dart fix

Version 1.0 needs Flutter 3.27 and Dart 3.6, or newer ones. Update the version of `photo_view` in your `pubspec.yaml`:

```yaml
dependencies:
  photo_view: ^1.0.0
```

Then run these two commands:

```sh
flutter pub get
dart fix --apply --code=undefined_named_parameter --code=undefined_class --code=undefined_method --code=undefined_function --code=undefined_identifier --code=non_type_as_type_argument
```

The second one does all the renames that are marked with "Yes" in the tables below.

**Note:** the `--code` options make `dart fix` change only what this package needs. On recent versions of Flutter, a plain `dart fix --apply` also changes the imports of the material library to a package that your app may not have.

### 2. Change the parameters of PhotoView

| 0.15 | 1.0 | Done by `dart fix` |
| --- | --- | --- |
| `imageProvider` | `image` | Yes |
| `basePosition` | `alignment` | Yes |
| `customSize` | `viewportSize` | Yes |
| `tightMode` | `shrinkWrap` | Yes |
| `enableRotation` | `rotateEnabled` | Yes |
| `enablePanAlways` | `unboundedPan` | Yes |
| `gestureDetectorBehavior` | `hitTestBehavior` | Yes |
| `LoadingBuilder`, `ScaleStateCycle` | `PhotoViewLoadingBuilder`, `PhotoViewScaleStateCycle` | Yes |
| `disableGestures: true` | `panEnabled: false, scaleEnabled: false, doubleTapEnabled: false` | |
| `scaleStateController` | `controller`, see [step 5](#5-use-one-controller-instead-of-two) | |
| `onTapUp`, `onTapDown`, `onScaleEnd`, `scaleStateChangedCallback` | `PhotoViewCallbacks`, see [step 4](#4-move-the-callbacks-to-photoviewcallbacks) | |
| `PhotoViewScaleState.isScaleStateZooming` | `PhotoViewScaleState.isZooming` | |
| `filterQuality` of a `PhotoView.customChild` | Remove it. It stopped the child from being scaled | |
| `PhotoViewGestureDetectorScope` without an `axis` | Remove it, it had no effect. Now the `axis` is required | |

The parameters that could be null with a default value now have that default value. Instead of passing null, leave them out. If you have a widget that passes on a value of its own that can be null, it needs the default. For example, write `filterQuality: filterQuality ?? FilterQuality.medium`.

### 3. Give the scales a type

`minScale`, `maxScale` and `initialScale` were `dynamic`. Now they are a `PhotoViewScale`, and the compiler checks them:

| 0.15 | 1.0 |
| --- | --- |
| `2.0` | `PhotoViewScale.absolute(2)` |
| `PhotoViewComputedScale.contained` | `PhotoViewScale.contained()` |
| `PhotoViewComputedScale.contained * 0.8` | `PhotoViewScale.contained(0.8)` |
| `PhotoViewComputedScale.covered * 1.5` | `PhotoViewScale.covered(1.5)` |

`PhotoViewComputedScale` still works, so you can leave that change for later. It is deprecated, and it will be removed in the next breaking version.

### 4. Move the callbacks to PhotoViewCallbacks

The callbacks are not parameters of `PhotoView` anymore. Put a `PhotoViewCallbacks` anywhere above it, and give it your callbacks. For example:

```dart
// 0.15
PhotoView(
  imageProvider: image,
  onTapUp: (context, details, value) => Navigator.pop(context),
  scaleStateChangedCallback: (state) => print(state),
)

// 1.0
PhotoViewCallbacks(
  onTapUp: (notification) => Navigator.pop(context),
  onScaleStateChanged: (notification) => print(notification.scaleState),
  child: PhotoView(image: image),
)
```

Each callback now has one parameter, a notification, which has what the old parameters had:

| 0.15 | 1.0 |
| --- | --- |
| `context` | `notification.context` |
| `details` | `notification.details` |
| `controllerValue`, a `PhotoViewControllerValue` | `notification.metrics`, a `PhotoViewMetrics`. For taps, it is null while there is no image |
| The state of `scaleStateChangedCallback` | `notification.scaleState` |

If you have functions or fields with the types of the callbacks, these are the new ones:

| 0.15 | 1.0 |
| --- | --- |
| `PhotoViewImageTapUpCallback` | `ValueChanged<PhotoViewTapUpNotification>` |
| `PhotoViewImageTapDownCallback` | `ValueChanged<PhotoViewTapDownNotification>` |
| `PhotoViewImageScaleEndCallback` | `ValueChanged<PhotoViewScaleEndNotification>` |

If your photos are in a gallery, one `PhotoViewCallbacks` around it is enough for all of its pages. `notification.pageIndex` tells them apart.

### 5. Use one controller instead of two

There were two controllers, `PhotoViewController` for the position, the scale and the rotation, and `PhotoViewScaleStateController` for the scale state. Now `PhotoViewController` does the work of both, so they cannot disagree, and there is only one object to create, to listen to and to dispose. It is a `ValueListenable` instead of having streams. For example:

```dart
// 0.15
final controller = PhotoViewController();
final scaleStateController = PhotoViewScaleStateController();

controller.outputStateStream.listen((value) => print(value.scale));
controller.scale = 2;
scaleStateController.scaleState = PhotoViewScaleState.covering;

// 1.0
final controller = PhotoViewController();

controller.addListener(() => print(controller.value?.scale));
controller.jumpTo(scale: 2);
controller.animateToScaleState(PhotoViewScaleState.covering);
```

This is what to write instead of each member of `PhotoViewController`:

| 0.15 | 1.0 |
| --- | --- |
| `controller.scale = 2` | `controller.jumpTo(scale: 2)` |
| `controller.position = offset` | `controller.jumpTo(position: offset)` |
| `controller.rotation = 1` | `controller.jumpTo(rotation: 1)` |
| `controller.updateMultiple(...)`, `controller.value = value` | `controller.jumpTo(...)`, with the values that change |
| `controller.rotationFocusPoint = point` | `controller.jumpTo(rotation: 1, focalPoint: point)`, with a point in the coordinates of the `PhotoView` |
| `controller.scale`, `controller.position`, `controller.rotation` | `controller.value?.scale`, `controller.value?.position`, `controller.value?.rotation` |
| `controller.outputStateStream.listen(f)` | `controller.addListener(() => f(controller.value))` |
| `controller.addIgnorableListener(f)` | `controller.addListener(f)` |
| `controller.setScaleInvisibly(2)` | `controller.jumpTo(scale: 2)`, which always tells the listeners |
| `controller.prevValue` | Keep the last value in your listener |
| `controller.initial` | `controller.initialPosition` and `controller.initialRotation` |
| `PhotoViewController(initialScale: 2)` | `PhotoView(initialScale: PhotoViewScale.absolute(2))` |
| `PhotoViewControllerValue` | `PhotoViewMetrics` |
| `PhotoViewControllerBase` | `PhotoViewController`, which you can extend |

And this is for the ones of `PhotoViewScaleStateController`:

| 0.15 | 1.0 |
| --- | --- |
| `scaleStateController.scaleState = state` | `controller.animateToScaleState(state)` |
| `scaleStateController.scaleState` | `controller.value?.scaleState` |
| `scaleStateController.setInvisibly(state)` | `controller.animateToScaleState(state)`, which always tells the listeners |
| `scaleStateController.prevScaleState` | `notification.previousScaleState`, in `onScaleStateChanged` |
| `scaleStateController.hasChanged` | Remove it. `onScaleStateChanged` is only called when the state changes |
| `scaleStateController.isZooming` | `controller.value?.scaleState.isZooming` |
| `scaleStateController.reset()` | `controller.animateToScaleState(PhotoViewScaleState.initial)` |
| `scaleStateController.outputScaleStateStream`, `scaleStateController.addIgnorableListener(f)` | `PhotoViewCallbacks.onScaleStateChanged` |

**Note:** `controller.value` is null until the photo is shown for the first time.

If something still needs a stream, make one in a listener, with a `StreamController` of `dart:async`. For example:

```dart
final stream = StreamController<PhotoViewMetrics?>.broadcast();
controller.addListener(() => stream.add(controller.value));
```

#### If two photos share a controller

A controller belongs to one `PhotoView`. Two of them with the same controller used to mirror each other. To keep two photos in sync now, for example to compare them, let each one move the controller of the other:

```dart
final left = PhotoViewController();
final right = PhotoViewController();
bool isSyncing = false;

Widget synced(
  ImageProvider image,
  PhotoViewController mine,
  PhotoViewController other,
) {
  return PhotoViewCallbacks(
    // Stops the other photo if it is still moving.
    onScaleStart: (notification) => other.jumpTo(),
    onTransformChanged: (notification) {
      final PhotoViewMetrics(:scale, :position, :rotation) =
          notification.metrics;
      final isInSync = other.value?.scale == scale &&
          other.value?.position == position &&
          other.value?.rotation == rotation;
      // This movement can also come from the other photo.
      if (isInSync || isSyncing) return;
      isSyncing = true;
      other.jumpTo(scale: scale, position: position, rotation: rotation);
      isSyncing = false;
    },
    child: PhotoView(image: image, controller: mine),
  );
}
```

Then show `synced(image, left, right)` next to `synced(otherImage, right, left)`.

### 6. Return widgets from the gallery

A page of a `PhotoViewGallery` is any widget now, and `PhotoViewGalleryPageOptions` became `PhotoView`. That is why the parameters that the gallery passed on to its pages are now parameters of each `PhotoView`. For example:

```dart
// 0.15
PhotoViewGallery.builder(
  pageController: pageController,
  scrollPhysics: const BouncingScrollPhysics(),
  itemCount: images.length,
  enableRotation: true,
  loadingBuilder: (context, event) => const Text('Loading'),
  builder: (context, index) => PhotoViewGalleryPageOptions(
    imageProvider: images[index],
  ),
)

// 1.0
PhotoViewGallery.builder(
  controller: pageController,
  physics: const BouncingScrollPhysics(),
  itemCount: images.length,
  itemBuilder: (context, index) => PhotoView(
    image: images[index],
    rotateEnabled: true,
    loadingBuilder: (context, event) => const Text('Loading'),
  ),
)
```

| 0.15 | 1.0 | Done by `dart fix` |
| --- | --- | --- |
| `pageOptions` | `children` | Yes |
| `builder` | `itemBuilder` | Yes |
| `pageController` | `controller` | Yes |
| `scrollPhysics` | `physics` | Yes |
| `PhotoViewGalleryPageOptions` | `PhotoView` | Yes |
| `loadingBuilder`, `backgroundDecoration`, `wantKeepAlive`, `gaplessPlayback` | The same parameters of each `PhotoView` | |
| `enableRotation`, `customSize` | `rotateEnabled` and `viewportSize` of each `PhotoView` | |
| `scaleStateChangedCallback` | `PhotoViewCallbacks` around the gallery, see [step 4](#4-move-the-callbacks-to-photoviewcallbacks) | |
| `semanticLabel` of a `PhotoViewGalleryPageOptions.customChild` | Remove it, it had no effect. Put a `Semantics` around the child instead | |
| `PhotoViewGalleryBuilder` | `NullableIndexedWidgetBuilder` | |
| `PhotoViewGalleryPageChangedCallback` | `ValueChanged<int>` | |

You can also remove the imports of `package:photo_view/photo_view_gallery.dart`. It still exists, but `package:photo_view/photo_view.dart` is enough.

### 7. Check what looks or behaves differently

Your code compiles now. Run your app and have a look at these things, which changed even if you did not touch them:

- **`filterQuality` is `medium` by default.** It was `none`, which makes photos look jagged. If you show pixel art, pass `FilterQuality.none`.
- **The content is clipped.** You do not need a `ClipRect` around a `PhotoView` anymore. If you want the old behaviour, pass `clipBehavior: Clip.none`.
- **`hitTestBehavior` has an effect.** It had none when it was `gestureDetectorBehavior`. If you pass it, check that touches next to the photo go where you want.
- **A pinch zooms where the fingers are**, instead of around the center.
- **The wheel of a mouse zooms.** If you had a `Listener` for that, remove it, or pass `scrollWheelEnabled: false` to keep it. Otherwise, the photo may zoom twice. In a list or in any other scroll view, the wheel still scrolls, and it zooms together with Ctrl or Cmd.
- **A pinch on a trackpad zooms in a browser too.** It did nothing before.
- **Another image** of the same `PhotoView` is as big on the screen as the previous one if it was zoomed. It used to have the same scale, so replacing a thumbnail with the full photo made it many times bigger.
- **A new size of the `PhotoView`** leaves a photo that was zoomed with a pinch at its scale, within the limits. A photo at one of the scales of a double tap follows the new size.
- **`initialPosition`** is kept within the limits from the start.
- **Images with their own `scale`**, for example `ExactAssetImage('2.0x/photo.png', scale: 2)`, have the size that they have in an `Image`, instead of twice as much. If you use a `PhotoViewScale.absolute` for one of them, it may need another value.
- **A gesture on a zoomed photo of a gallery** starts after a few pixels, like everywhere else in Flutter. That is why taps and double taps work there now.
- **Taps** are also told while the image is loading and after it failed. `notification.metrics` is null then.

If you had code to work around something that `PhotoView` could not do, have a look at the [recipes](https://github.com/bluefireteam/photo_view/blob/main/README.md#recipes) of the README before you port it. For example, there is one to open a menu on a long press, and another one to add space between the photos of a gallery.

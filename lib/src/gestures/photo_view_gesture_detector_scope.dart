/// @docImport 'package:flutter/material.dart';
/// @docImport 'package:photo_view/src/gallery/photo_view_gallery.dart';
/// @docImport 'package:photo_view/src/notifications/photo_view_callbacks.dart';
/// @docImport 'package:photo_view/src/photo_view.dart';
library;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

/// Lets a [PhotoView] share its drags with a widget around it.
///
/// Useful when placing a [PhotoView] inside of something that is dragged as
/// well, such as a [PageView], a [Dismissible] or a [BottomSheet]. Both of them
/// want the same drags, and with this widget they take turns:
///
///  * While the content can move in the direction of the drag, the [PhotoView]
///    gets it.
///  * If the content is already at its edge when the drag starts, the widget
///    around it does. A photo that is not zoomed usually cannot move at all, so
///    all of its drags go there.
///  * A pinch always goes to the [PhotoView].
///
/// Without it, the widget around usually gets the drags along its axis, even
/// while the content is zoomed.
///
/// Sample code to use within a bottom sheet, which is dragged down to close it:
///
/// ```dart
/// showModalBottomSheet<void>(
///   context: context,
///   builder: (context) => const SizedBox(
///     height: 300,
///     child: PhotoViewGestureDetectorScope(
///       axis: Axis.vertical,
///       child: PhotoView(image: AssetImage('assets/pudim.jpg')),
///     ),
///   ),
/// );
/// ```
///
/// Sample code to use within a [PageView] in which only one page is a photo:
///
/// ```dart
/// PageView(
///   children: const [
///     Text('Swipe to see a pudim'),
///     PhotoViewGestureDetectorScope(
///       axis: Axis.horizontal,
///       child: PhotoView(image: AssetImage('assets/pudim.jpg')),
///     ),
///   ],
/// )
/// ```
///
/// ## Within a gallery
///
/// A [PhotoViewGallery] already has one of these for its own axis, so you do
/// not need another one to swipe between its pages.
///
/// If there is one inside of another, both of their axes count. For example,
/// this horizontal gallery is also dismissed with a swipe up or down:
///
/// ```dart
/// PhotoViewGestureDetectorScope(
///   axis: Axis.vertical,
///   child: Dismissible(
///     key: const ValueKey('gallery'),
///     direction: DismissDirection.vertical,
///     onDismissed: (direction) => Navigator.pop(context),
///     child: PhotoViewGallery(children: pages),
///   ),
/// )
/// ```
///
/// See also:
///
///  * [PhotoViewGallery], a [PageView] in which any page can be a photo.
///  * [PhotoView.panEnabled], to leave all the drags to the widgets around the
///    [PhotoView].
///  * [PhotoViewCallbacks], which explains who gets the taps.
class PhotoViewGestureDetectorScope extends StatelessWidget {
  /// Shares the drags along [axis] with the widgets around this one.
  ///
  /// It has to be above the [PhotoView]. It can be inside of the widget that is
  /// dragged, or around it. If that widget is dragged in both directions, use
  /// two of these, one inside of the other.
  ///
  /// See also:
  ///
  ///  * [PhotoViewGallery], which already has one for its own axis.
  const PhotoViewGestureDetectorScope({
    required this.axis,
    required this.child,
    super.key,
  });

  /// The direction in which the widget around the [PhotoView] is dragged.
  ///
  /// For example, it is [Axis.vertical] for a [BottomSheet], and the same as
  /// [PageView.scrollDirection] for a [PageView].
  final Axis axis;

  /// The widget below this one, with the [PhotoView].
  ///
  /// It can be the [PhotoView] itself, or any other widget that has it
  /// somewhere inside of it.
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return PhotoViewDragScope(
      axes: {axis, ...PhotoViewDragScope.axesOf(context)},
      child: child,
    );
  }
}

/// The axes of all the [PhotoViewGestureDetectorScope]s around a `PhotoView`.
class PhotoViewDragScope extends InheritedWidget {
  /// Makes [axes] known to the widgets in [child].
  const PhotoViewDragScope({
    required this.axes,
    required super.child,
    super.key,
  });

  /// The directions in which something around [child] is dragged.
  final Set<Axis> axes;

  /// The directions in which something around [context] is dragged.
  static Set<Axis> axesOf(BuildContext context) {
    return context
            .dependOnInheritedWidgetOfExactType<PhotoViewDragScope>()
            ?.axes ??
        const {};
  }

  /// The box whose coordinate system the axes are in, if there is any.
  static RenderBox? boxOf(BuildContext context) {
    final scope = context
        .getElementForInheritedWidgetOfExactType<PhotoViewDragScope>()
        ?.findRenderObject();
    if (scope is RenderBox?) return scope;

    // The scope is around a sliver. Take the outermost box in it.
    RenderBox? box;
    var object = context.findRenderObject();
    while (object != null && object != scope) {
      if (object is RenderBox) box = object;
      object = object.parent;
    }
    return box;
  }

  @override
  bool updateShouldNotify(PhotoViewDragScope oldWidget) {
    return !setEquals(oldWidget.axes, axes);
  }
}

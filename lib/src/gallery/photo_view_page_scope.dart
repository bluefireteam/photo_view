import 'package:flutter/widgets.dart';

/// Tells the `PhotoView`s of a gallery page which page they are in.
class PhotoViewPageScope extends InheritedWidget {
  /// Marks [child] as the page at [index].
  const PhotoViewPageScope({
    required this.index,
    required super.child,
    super.key,
  });

  /// The position of the page in the gallery.
  final int index;

  /// The page that [context] is in, or null outside of a gallery.
  ///
  /// Does not make [context] depend on it.
  static int? indexOf(BuildContext context) {
    return context.getInheritedWidgetOfExactType<PhotoViewPageScope>()?.index;
  }

  @override
  bool updateShouldNotify(PhotoViewPageScope oldWidget) {
    return oldWidget.index != index;
  }
}

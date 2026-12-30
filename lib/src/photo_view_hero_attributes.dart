/// @docImport 'package:photo_view/src/photo_view.dart';
library;

import 'package:flutter/widgets.dart';

/// Makes the content of a [PhotoView] fly from one screen to another.
///
/// These are the attributes of the [Hero] that the [PhotoView] puts around its
/// content. Each field is the one of [Hero] with the same name.
///
/// To use it, put a [Hero] around the image of the first screen, and pass the
/// same [tag] to the [PhotoView] of the second one. The docs of [PhotoView]
/// have a sample with one photo.
///
/// If there are several photos, each of them needs a [tag] of its own. Sample
/// using the index of the photo, for a grid that opens a gallery:
///
/// ```dart
/// // screen1
/// GridView.count(
///   crossAxisCount: 3,
///   children: [
///     for (final (index, image) in images.indexed)
///       Hero(
///         tag: index,
///         child: Image(image: image),
///       ),
///   ],
/// )
///
/// // screen2
/// PhotoViewGallery.builder(
///   itemCount: images.length,
///   itemBuilder: (context, index) => PhotoView(
///     image: images[index],
///     heroAttributes: PhotoViewHeroAttributes(tag: index),
///   ),
/// )
/// ```
///
/// ## If nothing flies
///
/// There is no hero until the image loads. If nothing flies when the screen
/// opens, although both tags are the same, the image was not ready when the
/// screen was pushed. This happens, for example, when the first screen shows a
/// thumbnail and the second one shows the full image.
///
/// Sample using [precacheImage], to load the image before the screen opens:
///
/// ```dart
/// Future<void> openPhoto(BuildContext context) async {
///   const image = NetworkImage('https://example.com/pudim.jpg');
///   await precacheImage(image, context);
///   if (!context.mounted) return;
///   await Navigator.push(
///     context,
///     MaterialPageRoute<void>(
///       builder: (context) => const PhotoView(
///         image: image,
///         heroAttributes: PhotoViewHeroAttributes(tag: 'someTag'),
///       ),
///     ),
///   );
/// }
/// ```
///
/// See also:
///
///  * [PhotoView.heroAttributes], the parameter that takes them.
///  * [Hero], which explains hero animations.
@immutable
class PhotoViewHeroAttributes {
  /// Creates the attributes of the [Hero] around the content.
  ///
  /// Only the [tag] is required. The rest is for changing how the content
  /// flies.
  ///
  /// See also:
  ///
  ///  * [Hero], the widget that receives them.
  const PhotoViewHeroAttributes({
    required this.tag,
    this.createRectTween,
    this.flightShuttleBuilder,
    this.placeholderBuilder,
    this.transitionOnUserGestures = false,
  });

  /// What connects this hero with the one of the other screen.
  ///
  /// Mirror to [Hero.tag].
  ///
  /// It has to be the same in both screens, and different from the ones of the
  /// other heroes of each screen.
  final Object tag;

  /// Defines the way that the content takes from one screen to the other.
  ///
  /// Mirror to [Hero.createRectTween]. Leave this property undefined to use the
  /// default one.
  ///
  /// For example, this one flies in a straight line when its screen opens:
  ///
  /// ```dart
  /// PhotoViewHeroAttributes(
  ///   tag: 'someTag',
  ///   createRectTween: (begin, end) => RectTween(begin: begin, end: end),
  /// )
  /// ```
  final CreateRectTween? createRectTween;

  /// Builds the widget that is shown during the flight.
  ///
  /// Mirror to [Hero.flightShuttleBuilder]. Leave this property undefined to
  /// use the default one.
  final HeroFlightShuttleBuilder? flightShuttleBuilder;

  /// Builds what is shown in the place of the content during the flight.
  ///
  /// Mirror to [Hero.placeholderBuilder]. Leave this property undefined to use
  /// the default one.
  final HeroPlaceholderBuilder? placeholderBuilder;

  /// Whether the content also flies when a gesture of the user changes the
  /// screen, such as the back swipe of iOS.
  ///
  /// Mirror to [Hero.transitionOnUserGestures]. By default it is set to
  /// `false`. The [Hero] of the other screen has to set it to `true` as well.
  final bool transitionOnUserGestures;
}

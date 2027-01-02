import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:photo_view/src/controller/photo_view_geometry.dart';
import 'package:photo_view/src/view/photo_view_position.dart';

/// Shows [child] as a [PhotoViewPosition] says.
///
/// Moving the content only paints it again. No widget is built.
class PhotoViewViewport extends SingleChildRenderObjectWidget {
  /// Creates a window to look at [child] through.
  const PhotoViewViewport({
    required this.position,
    required this.clipBehavior,
    required Widget super.child,
    super.key,
  });

  /// Where the child is.
  final PhotoViewPosition position;

  /// Whether to hide the part of the child that does not fit.
  final Clip clipBehavior;

  @override
  RenderPhotoViewViewport createRenderObject(BuildContext context) {
    return RenderPhotoViewViewport(
      position: position,
      clipBehavior: clipBehavior,
    );
  }

  @override
  void updateRenderObject(
    BuildContext context,
    RenderPhotoViewViewport renderObject,
  ) {
    renderObject
      ..position = position
      ..clipBehavior = clipBehavior;
  }
}

/// The render object of a [PhotoViewViewport].
class RenderPhotoViewViewport extends RenderBox
    with RenderObjectWithChildMixin<RenderBox> {
  /// Creates a render object that shows its child as [position] says.
  RenderPhotoViewViewport({
    required PhotoViewPosition position,
    required Clip clipBehavior,
  })  : _position = position,
        _clipBehavior = clipBehavior;

  final _clipLayer = LayerHandle<ClipRectLayer>();
  final _transformLayer = LayerHandle<TransformLayer>();

  /// See [PhotoViewViewport.position].
  PhotoViewPosition get position => _position;
  PhotoViewPosition _position;
  set position(PhotoViewPosition value) {
    if (value == _position) return;
    if (attached) _position.removeListener(_handleMovement);
    _position = value;
    if (attached) _position.addListener(_handleMovement);
    markNeedsLayout();
  }

  /// See [PhotoViewViewport.clipBehavior].
  Clip get clipBehavior => _clipBehavior;
  Clip _clipBehavior;
  set clipBehavior(Clip value) {
    if (value == _clipBehavior) return;
    _clipBehavior = value;
    markNeedsPaint();
    markNeedsSemanticsUpdate();
  }

  void _handleMovement() {
    if (_position.needsLayout) return markNeedsLayout();
    markNeedsPaint();
    markNeedsSemanticsUpdate();
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _position.addListener(_handleMovement);
    if (_position.needsLayout) markNeedsLayout();
  }

  @override
  void detach() {
    _position.removeListener(_handleMovement);
    super.detach();
  }

  @override
  void dispose() {
    _clipLayer.layer = null;
    _transformLayer.layer = null;
    super.dispose();
  }

  // Dragging does not have to paint what is around.
  @override
  bool get isRepaintBoundary => true;

  // It can be as small as needed, like an image.
  @override
  double computeMinIntrinsicWidth(double height) => 0;

  @override
  double computeMinIntrinsicHeight(double width) => 0;

  @override
  double computeMaxIntrinsicWidth(double height) {
    return _position.intrinsicSize(height: height).width;
  }

  @override
  double computeMaxIntrinsicHeight(double width) {
    return _position.intrinsicSize(width: width).height;
  }

  @override
  Size computeDryLayout(BoxConstraints constraints) {
    return _position.sizeFor(constraints);
  }

  @override
  void performLayout() {
    size = _position.layout(constraints);
    child?.layout(
      BoxConstraints.tight(
        _position.metrics?.childSize ?? _position.contentSize,
      ),
    );
  }

  @override
  void applyPaintTransform(RenderBox child, Matrix4 transform) {
    if (_position.metrics case final metrics?) {
      transform.multiply(metrics.transform);
    } else {
      transform.setZero();
    }
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    final child = this.child;
    final metrics = _position.metrics;
    if (child == null || metrics == null) return false;
    // The child may be bigger than this box, but what is painted can be
    // touched.
    return result.addWithPaintTransform(
      transform: metrics.transform,
      position: position,
      hitTest: (result, position) => child.hitTest(result, position: position),
    );
  }

  @override
  Rect? describeApproximatePaintClip(RenderObject child) {
    return _clipBehavior == Clip.none ? null : Offset.zero & size;
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    if (child == null || _position.metrics == null || size.isEmpty) {
      _clipLayer.layer = null;
      _transformLayer.layer = null;
      return;
    }
    if (_clipBehavior == Clip.none) {
      _clipLayer.layer = null;
      return _paintContent(context, offset);
    }
    _clipLayer.layer = context.pushClipRect(
      needsCompositing,
      offset,
      Offset.zero & size,
      _paintContent,
      clipBehavior: _clipBehavior,
      oldLayer: _clipLayer.layer,
    );
  }

  void _paintContent(PaintingContext context, Offset offset) {
    final transform = _position.metrics!.transform;
    // At a scale of zero there is nothing to see, and no inverse transform.
    if (transform.determinant() == 0) {
      _transformLayer.layer = null;
      return;
    }
    _transformLayer.layer = context.pushTransform(
      needsCompositing,
      offset,
      transform,
      (context, offset) => context.paintChild(child!, offset),
      oldLayer: _transformLayer.layer,
    );
  }
}

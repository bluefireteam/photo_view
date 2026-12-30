import 'dart:math' as math;

import 'package:flutter/widgets.dart';

// Visible on both a black and a white background.
const _color = Color(0xFF9E9E9E);

/// What a `PhotoView` shows while its image loads, by default.
class PhotoViewLoadingIndicator extends StatefulWidget {
  /// Creates a loading indicator that is filled up to [progress].
  const PhotoViewLoadingIndicator({required this.progress, super.key});

  /// From 0 to 1, or null if nobody knows.
  final double? progress;

  @override
  State<PhotoViewLoadingIndicator> createState() =>
      _PhotoViewLoadingIndicatorState();
}

class _PhotoViewLoadingIndicatorState extends State<PhotoViewLoadingIndicator>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1200),
  );

  @override
  void initState() {
    super.initState();
    _spinIfNeeded();
  }

  @override
  void didUpdateWidget(PhotoViewLoadingIndicator oldWidget) {
    super.didUpdateWidget(oldWidget);
    _spinIfNeeded();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _spinIfNeeded() {
    if (widget.progress != null) {
      _controller.stop();
    } else if (!_controller.isAnimating) {
      _controller.repeat();
    }
  }

  @override
  Widget build(BuildContext context) {
    final progress = widget.progress;
    return Center(
      child: Semantics(
        value: progress == null ? null : '${(progress * 100).round()}%',
        child: SizedBox.square(
          dimension: 20,
          child: CustomPaint(
            painter: _ArcPainter(progress: progress, turns: _controller),
          ),
        ),
      ),
    );
  }
}

class _ArcPainter extends CustomPainter {
  _ArcPainter({required this.progress, required this.turns})
      : super(repaint: turns);

  final double? progress;
  final Animation<double> turns;

  @override
  void paint(Canvas canvas, Size size) {
    const strokeWidth = 3.0;
    final start = progress == null ? turns.value : 0.0;
    canvas.drawArc(
      (Offset.zero & size).deflate(strokeWidth / 2),
      (start - 0.25) * 2 * math.pi,
      (progress ?? 0.7) * 2 * math.pi,
      false,
      Paint()
        ..color = _color
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_ArcPainter oldDelegate) {
    return oldDelegate.progress != progress || oldDelegate.turns != turns;
  }
}

/// What a `PhotoView` shows when its image fails, by default.
class PhotoViewBrokenImage extends StatelessWidget {
  /// Creates a drawing of a broken image.
  const PhotoViewBrokenImage({super.key});

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: SizedBox.square(
        dimension: 40,
        child: CustomPaint(painter: _BrokenImagePainter()),
      ),
    );
  }
}

class _BrokenImagePainter extends CustomPainter {
  const _BrokenImagePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = _color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas
      ..scale(size.width / 40, size.height / 40)
      // A picture with a frame, and a crack from one side to the other.
      ..drawPath(
        Path()
          ..moveTo(5, 18)
          ..lineTo(5, 8)
          ..quadraticBezierTo(5, 5, 8, 5)
          ..lineTo(32, 5)
          ..quadraticBezierTo(35, 5, 35, 8)
          ..lineTo(35, 18)
          ..lineTo(28, 14)
          ..lineTo(20, 20)
          ..lineTo(12, 14)
          ..close(),
        paint,
      )
      ..drawPath(
        Path()
          ..moveTo(5, 25)
          ..lineTo(12, 21)
          ..lineTo(20, 27)
          ..lineTo(28, 21)
          ..lineTo(35, 25)
          ..lineTo(35, 32)
          ..quadraticBezierTo(35, 35, 32, 35)
          ..lineTo(8, 35)
          ..quadraticBezierTo(5, 35, 5, 32)
          ..close(),
        paint,
      );
  }

  @override
  bool shouldRepaint(_BrokenImagePainter oldDelegate) => false;
}

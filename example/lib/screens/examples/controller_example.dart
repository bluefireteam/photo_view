import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:photo_view/photo_view.dart';
import 'package:photo_view_example/screens/common/example_scaffold.dart';

class ControllerExample extends StatefulWidget {
  const ControllerExample({super.key});

  @override
  State<ControllerExample> createState() => _ControllerExampleState();
}

class _ControllerExampleState extends State<ControllerExample> {
  final _controller = PhotoViewController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ExampleScaffold(
      title: 'Controller',
      body: Column(
        children: [
          Expanded(
            child: PhotoView(
              image: const AssetImage('assets/large-image.jpg'),
              controller: _controller,
              rotateEnabled: true,
              minScale: const PhotoViewScale.contained(0.5),
              maxScale: const PhotoViewScale.covered(2),
            ),
          ),
          ValueListenableBuilder(
            valueListenable: _controller,
            builder: (context, metrics, child) {
              if (metrics == null) return const SizedBox.shrink();
              return _Controls(controller: _controller, metrics: metrics);
            },
          ),
        ],
      ),
    );
  }
}

class _Controls extends StatelessWidget {
  const _Controls({required this.controller, required this.metrics});

  final PhotoViewController controller;
  final PhotoViewMetrics metrics;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Column(
        children: [
          _ValueSlider(
            label: 'Rotation',
            value: metrics.rotation,
            min: -2 * math.pi,
            max: 2 * math.pi,
            onChanged: (value) => controller.jumpTo(rotation: value),
          ),
          _ValueSlider(
            label: 'Scale',
            value: metrics.scale,
            min: metrics.minScale,
            max: metrics.maxScale,
            onChanged: (value) => controller.jumpTo(scale: value),
          ),
          _ValueSlider(
            label: 'Position',
            value: metrics.position.dx,
            min: -1000,
            max: 1000,
            onChanged: (value) => controller.jumpTo(
              position: Offset(value, metrics.position.dy),
            ),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('State: ${metrics.scaleState.name}'),
              TextButton(
                onPressed: () => controller.animateToScaleState(
                  PhotoViewScaleState.covering,
                ),
                child: const Text('Cover'),
              ),
              TextButton(
                onPressed: () => controller.animateToScaleState(
                  PhotoViewScaleState.initial,
                ),
                child: const Text('Reset'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ValueSlider extends StatelessWidget {
  const _ValueSlider({
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
  });

  final String label;
  final double value;
  final double min;
  final double max;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        SizedBox(
          width: 130,
          child: Text('$label: ${value.toStringAsFixed(2)}'),
        ),
        Expanded(
          child: Slider(
            // A gesture can go further than the slider does.
            value: value.clamp(min, max),
            min: min,
            max: max,
            onChanged: onChanged,
          ),
        ),
      ],
    );
  }
}

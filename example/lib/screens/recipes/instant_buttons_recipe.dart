import 'package:flutter/material.dart';
import 'package:photo_view/photo_view.dart';
import 'package:photo_view_example/screens/common/example_scaffold.dart';

/// Buttons in a custom child that do not wait for a second tap.
class InstantButtonsRecipe extends StatefulWidget {
  const InstantButtonsRecipe({super.key});

  @override
  State<InstantButtonsRecipe> createState() => _InstantButtonsRecipeState();
}

class _InstantButtonsRecipeState extends State<InstantButtonsRecipe> {
  final List<bool> _lights = List.filled(9, false);
  bool _doubleTapEnabled = false;

  @override
  Widget build(BuildContext context) {
    return RecipeScaffold(
      title: 'Buttons that answer at once',
      description: 'If a double tap zooms, the lights wait for a second tap.',
      control: SwitchListTile(
        title: const Text('Zoom with a double tap'),
        value: _doubleTapEnabled,
        onChanged: (value) => setState(() => _doubleTapEnabled = value),
      ),
      child: PhotoView.customChild(
        childSize: const Size(300, 300),
        doubleTapEnabled: _doubleTapEnabled,
        minScale: const PhotoViewScale.contained(),
        maxScale: const PhotoViewScale.covered(4),
        child: GridView.count(
          crossAxisCount: 3,
          physics: const NeverScrollableScrollPhysics(),
          children: [
            for (final (index, isOn) in _lights.indexed)
              IconButton(
                iconSize: 60,
                color: isOn ? Colors.amber : Colors.white38,
                tooltip: 'Light ${index + 1}',
                onPressed: () => setState(() => _lights[index] = !isOn),
                icon: Icon(isOn ? Icons.lightbulb : Icons.lightbulb_outline),
              ),
          ],
        ),
      ),
    );
  }
}

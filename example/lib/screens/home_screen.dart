import 'package:flutter/material.dart';
import 'package:photo_view_example/screens/common/example_scaffold.dart';
import 'package:photo_view_example/screens/examples/callbacks_example.dart';
import 'package:photo_view_example/screens/examples/common_use_cases_examples.dart';
import 'package:photo_view_example/screens/examples/controller_example.dart';
import 'package:photo_view_example/screens/examples/custom_child_example.dart';
import 'package:photo_view_example/screens/examples/dialog_example.dart';
import 'package:photo_view_example/screens/examples/gallery/gallery_example.dart';
import 'package:photo_view_example/screens/examples/hero_example.dart';
import 'package:photo_view_example/screens/examples/inline_example.dart';
import 'package:photo_view_example/screens/examples/network_examples.dart';
import 'package:photo_view_example/screens/examples/rotation_examples.dart';
import 'package:photo_view_example/screens/recipes/double_tap_recipe.dart';
import 'package:photo_view_example/screens/recipes/endless_recipe.dart';
import 'package:photo_view_example/screens/recipes/fling_recipe.dart';
import 'package:photo_view_example/screens/recipes/gap_recipe.dart';
import 'package:photo_view_example/screens/recipes/instant_buttons_recipe.dart';
import 'package:photo_view_example/screens/recipes/long_press_recipe.dart';
import 'package:photo_view_example/screens/recipes/mouse_wheel_recipe.dart';
import 'package:photo_view_example/screens/recipes/scale_down_recipe.dart';
import 'package:photo_view_example/screens/recipes/spring_back_recipe.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  static const _examples = <String, Widget>{
    'Common use cases': CommonUseCasesExamples(),
    'Gallery': GalleryExample(),
    'Callbacks': CallbacksExample(),
    'Controller': ControllerExample(),
    'Hero animation': HeroExample(),
    'Network images': NetworkExamples(),
    'Part of the screen': InlineExample(),
    'Custom child': CustomChildExample(),
    'Integrated to dialogs': DialogExample(),
    'Rotation gesture': GestureRotationExample(),
    'Rotation from code': ProgrammaticRotationExample(),
  };

  static const _recipes = <String, Widget>{
    'Double tap at the finger': DoubleTapRecipe(),
    'A menu on a long press': LongPressRecipe(),
    'Back when the fingers leave': SpringBackRecipe(),
    'Longer flings': FlingRecipe(),
    'Zoom with the mouse wheel': MouseWheelRecipe(),
    'A gap between the photos': GapRecipe(),
    'A gallery that never ends': EndlessRecipe(),
    'Never stretch a small photo': ScaleDownRecipe(),
    'Buttons that answer at once': InstantButtonsRecipe(),
  };

  @override
  Widget build(BuildContext context) {
    return ExampleScaffold(
      title: 'Photo View',
      body: ListView(
        children: [
          const _SectionHeader(
            title: 'Examples',
            description: 'What Photo View does',
          ),
          for (final MapEntry(key: title, value: screen) in _examples.entries)
            _ScreenTile(title: title, screen: screen),
          const _SectionHeader(
            title: 'Recipes',
            description: 'What it does with a few lines of your own',
          ),
          for (final MapEntry(key: title, value: screen) in _recipes.entries)
            _ScreenTile(title: title, screen: screen),
        ],
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title, required this.description});

  final String title;
  final String description;

  @override
  Widget build(BuildContext context) {
    final TextTheme(:headlineSmall, :bodyLarge) = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 28, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            header: true,
            child: Text(
              title,
              style: headlineSmall?.copyWith(fontWeight: FontWeight.w700),
            ),
          ),
          Text(description, style: bodyLarge),
        ],
      ),
    );
  }
}

class _ScreenTile extends StatelessWidget {
  const _ScreenTile({required this.title, required this.screen});

  final String title;
  final Widget screen;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      title: Text(title),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => openScreen(context, screen),
    );
  }
}

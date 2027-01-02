import 'package:flutter/material.dart';

/// Shows [screen] on top of the current one.
Future<void> openScreen(BuildContext context, Widget screen) {
  return Navigator.push<void>(
    context,
    MaterialPageRoute(builder: (context) => screen),
  );
}

class ExampleScaffold extends StatelessWidget {
  const ExampleScaffold({
    required this.title,
    required this.body,
    this.floatingActionButton,
    super.key,
  });

  final String title;
  final Widget body;
  final Widget? floatingActionButton;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: SafeArea(child: body),
      floatingActionButton: floatingActionButton,
    );
  }
}

/// The screen of a recipe: what to do, and the photo to do it with.
class RecipeScaffold extends StatelessWidget {
  const RecipeScaffold({
    required this.title,
    required this.description,
    required this.child,
    this.control,
    super.key,
  });

  final String title;
  final String description;

  /// Changes something in the [child], to compare.
  final Widget? control;

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ExampleScaffold(
      title: title,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ExampleDescription(description),
          if (control case final control?) control,
          Expanded(child: child),
        ],
      ),
    );
  }
}

class ExampleDescription extends StatelessWidget {
  const ExampleDescription(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Text(text, style: const TextStyle(fontSize: 18)),
    );
  }
}

/// A button that opens a photo on the whole screen.
class ExampleButton extends StatelessWidget {
  const ExampleButton({
    required this.title,
    required this.builder,
    super.key,
  });

  final String title;
  final WidgetBuilder builder;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 20),
      child: Column(
        spacing: 10,
        children: [
          Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w600),
          ),
          FilledButton(
            onPressed: () => openScreen(
              context,
              Scaffold(body: Builder(builder: builder)),
            ),
            child: const Text('Open example'),
          ),
        ],
      ),
    );
  }
}

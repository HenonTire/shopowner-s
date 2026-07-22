import 'package:flutter/material.dart';
import 'package:shop_manager/pages/add_product_page.dart';

/// Simple onboarding wrapper that shows a sequence of instruction dialogs
/// before exposing the existing AddProductPage. This is intentionally
/// lightweight: it shows four short modal dialogs the first time a user
/// enters the page in the onboarding flow. Each dialog can be skipped.
class OnboardingAddProductPage extends StatefulWidget {
  const OnboardingAddProductPage({super.key});

  @override
  State<OnboardingAddProductPage> createState() => _OnboardingAddProductPageState();
}

class _OnboardingAddProductPageState extends State<OnboardingAddProductPage> {
  bool _tutorialShown = false;

  final List<String> _steps = <String>[
    'Name: Give your product a clear, searchable name so customers find it quickly.',
    'Price: Set the ETB price customers will pay. Make sure it covers cost + margin.',
    'Stock: Enter how many units you have available right now.',
    'Media & Variants: Add at least one photo. Variants are optional (size, color).',
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _maybeShowTutorial());
  }

  Future<void> _maybeShowTutorial() async {
    if (_tutorialShown) return;
    _tutorialShown = true;

    for (final String step in _steps) {
      final bool? cont = await showDialog<bool>(
        context: context,
        builder: (BuildContext ctx) => AlertDialog(
          title: const Text('Product tutorial'),
          content: Text(step),
          actions: <Widget>[
            TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Skip tutorial')),
            TextButton(onPressed: () => Navigator.of(ctx).pop(true), child: const Text('Next')),
          ],
        ),
      );

      if (cont != true) break; // user skipped or dismissed
    }
  }

  @override
  Widget build(BuildContext context) {
    return const AddProductPage();
  }
}

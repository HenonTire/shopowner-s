import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shop_manager/pages/add_product_page.dart';
import 'package:shop_manager/pages/onboarding/onboarding_tutorial_kit.dart';
import 'package:shop_manager/navigation/seller_navigation.dart';
import 'package:shop_manager/services/auth_service.dart';

/// Onboarding wrapper that shows a swipeable tutorial the first time a user
/// lands on the "add product" flow, then reveals the existing AddProductPage.
class OnboardingAddProductPage extends StatefulWidget {
  const OnboardingAddProductPage({super.key});

  @override
  State<OnboardingAddProductPage> createState() => _OnboardingAddProductPageState();
}

const List<TutorialSlideData> _addProductSlides = <TutorialSlideData>[
  TutorialSlideData(
    icon: Icons.drive_file_rename_outline_rounded,
    eyebrow: 'Name it',
    title: 'Give it a name',
    body: 'Use a clear, searchable name so customers find your product quickly.',
  ),
  TutorialSlideData(
    icon: Icons.sell_rounded,
    eyebrow: 'Price it',
    title: 'Set your price',
    body: 'Set the ETB price customers will pay — make sure it covers cost + margin.',
  ),
  TutorialSlideData(
    icon: Icons.inventory_2_rounded,
    eyebrow: 'Stock it',
    title: 'Track your stock',
    body: 'Enter how many units you have available right now.',
  ),
  TutorialSlideData(
    icon: Icons.photo_library_rounded,
    eyebrow: 'Show it',
    title: 'Media & variants',
    body: 'Add at least one photo. Variants like size or color are optional.',
  ),
];

class _OnboardingAddProductPageState extends State<OnboardingAddProductPage> {
  bool _tutorialShown = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _maybeShowTutorial());
  }

  Future<void> _maybeShowTutorial() async {
    if (_tutorialShown) return;
    _tutorialShown = true;
    final String userId = AuthSessionStore.user?.id ?? 'unknown';
    final String tutorialKey = 'product_tutorial_seen_$userId';
    final SharedPreferences preferences = await SharedPreferences.getInstance();
    if (!mounted || preferences.getBool(tutorialKey) == true) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const _TutorialSheet(),
    );
    await preferences.setBool(tutorialKey, true);
  }

  @override
  Widget build(BuildContext context) {
    return AddProductPage(
      onProductSaved: () {
        if (!mounted) return;
        replaceWithSellerHome(context);
      },
    );
  }
}

class _TutorialSheet extends StatelessWidget {
  const _TutorialSheet();

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final MediaQueryData mq = MediaQuery.of(context);

    return Padding(
      padding: EdgeInsets.only(bottom: mq.viewInsets.bottom),
      child: Container(
        decoration: BoxDecoration(
          color: scheme.surface,
          borderRadius: const BorderRadius.only(topLeft: Radius.circular(28), topRight: Radius.circular(28)),
        ),
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Center(
              child: Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 12),
                decoration: BoxDecoration(color: scheme.outlineVariant, borderRadius: BorderRadius.circular(4)),
              ),
            ),
            TutorialCarousel(
              slides: _addProductSlides,
              onFinish: () => Navigator.of(context).pop(),
              finishLabel: 'Get started',
            ),
          ],
        ),
      ),
    );
  }
}

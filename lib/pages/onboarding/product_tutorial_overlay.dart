import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shop_manager/pages/onboarding/onboarding_tutorial_kit.dart';

class ImportTutorialOverlay {
  static const String _key = 'import_tutorial_seen';

  /// Checks shared preferences and shows the import tutorial once if needed.
  static Future<void> showIfNeeded(BuildContext context) async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    if (!context.mounted) return;
    final bool seen = prefs.getBool(_key) ?? false;
    if (seen) return;

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext ctx) {
        return _ImportTutorialDialog(
          onFinish: () async {
            await prefs.setBool(_key, true);
            if (!ctx.mounted) return;
            Navigator.of(ctx).pop();
          },
        );
      },
    );
  }
}

const List<TutorialSlideData> _importSlides = <TutorialSlideData>[
  TutorialSlideData(
    icon: Icons.travel_explore_rounded,
    eyebrow: 'Discover',
    title: 'Browse suppliers',
    body: 'Find products from verified suppliers to add to your shop.',
  ),
  TutorialSlideData(
    icon: Icons.storefront_rounded,
    eyebrow: 'Explore',
    title: 'See supplier catalog',
    body: 'Tap a supplier to view and select products to import.',
  ),
  TutorialSlideData(
    icon: Icons.download_rounded,
    eyebrow: 'Import',
    title: 'Import & price',
    body:
        'Import a product and set your selling price — it must be higher than the supplier price.',
  ),
  TutorialSlideData(
    icon: Icons.sync_rounded,
    eyebrow: 'Automatic',
    title: 'Stock sync',
    body: 'Imported products automatically track the supplier\'s stock levels.',
  ),
];

class _ImportTutorialDialog extends StatelessWidget {
  const _ImportTutorialDialog({required this.onFinish});
  final VoidCallback onFinish;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 24),
      child: Container(
        padding: const EdgeInsets.fromLTRB(22, 20, 22, 22),
        decoration: BoxDecoration(
          color: scheme.surface,
          borderRadius: BorderRadius.circular(28),
          boxShadow: <BoxShadow>[
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.18),
              blurRadius: 34,
              offset: const Offset(0, 14),
            ),
          ],
        ),
        child: TutorialCarousel(
          slides: _importSlides,
          onFinish: onFinish,
          finishLabel: 'Got it',
        ),
      ),
    );
  }
}

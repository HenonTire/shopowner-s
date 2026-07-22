import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

class ImportTutorialOverlay {
  static const String _key = 'import_tutorial_seen';

  /// Checks shared preferences and shows the import tutorial once if needed.
  static Future<void> showIfNeeded(BuildContext context) async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final bool seen = prefs.getBool(_key) ?? false;
    if (seen) return;

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext ctx) {
        return _ImportTutorialDialog(onFinish: () async {
          await prefs.setBool(_key, true);
          Navigator.of(ctx).pop();
        });
      },
    );
  }
}

class _ImportTutorialDialog extends StatefulWidget {
  const _ImportTutorialDialog({required this.onFinish});
  final VoidCallback onFinish;

  @override
  State<_ImportTutorialDialog> createState() => _ImportTutorialDialogState();
}

class _ImportTutorialDialogState extends State<_ImportTutorialDialog> {
  int _page = 0;
  final List<Map<String, String>> _slides = <Map<String, String>>[
    {'title': 'Browse suppliers', 'body': 'Find products from verified suppliers to add to your shop.'},
    {'title': 'See supplier catalog', 'body': 'Tap a supplier to view and select products to import.'},
    {'title': 'Import & price', 'body': 'Import a product and set your selling price (must be higher than supplier price).'},
    {'title': 'Stock sync', 'body': 'Imported products track supplier stock automatically.'},
  ];

  void _next() {
    if (_page < _slides.length - 1) setState(() => _page++);
    else widget.onFinish();
  }

  @override
  Widget build(BuildContext context) {
    final slide = _slides[_page];
    return AlertDialog(
      title: Text(slide['title']!),
      content: Text(slide['body']!),
      actions: [
        if (_page < _slides.length - 1)
          TextButton(onPressed: widget.onFinish, child: const Text('Skip')),
        TextButton(onPressed: _next, child: Text(_page < _slides.length - 1 ? 'Next' : 'Finish')),
      ],
    );
  }
}

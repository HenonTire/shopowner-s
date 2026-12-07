import 'package:flutter/material.dart';
import 'package:shop_manager/pages/main_navigation_page.dart';
import 'package:shop_manager/pages/onboarding/create_shop_page.dart';
import 'package:shop_manager/services/shop_repository.dart';
import 'package:shop_manager/core/errors/app_exception.dart';

Future<bool> _checkForShop() => BackendShopRepository().hasShop();

/// Checks shop setup before allowing a signed-in account into the main app.
/// Errors stay on this screen so a failed check cannot accidentally bypass it.
class ShopAccessGate extends StatefulWidget {
  const ShopAccessGate({
    super.key,
    this.isDarkMode = false,
    this.onThemeChanged,
    this.hasShopChecker = _checkForShop,
    this.homePageBuilder,
  });

  final bool isDarkMode;
  final ValueChanged<bool>? onThemeChanged;
  final Future<bool> Function() hasShopChecker;
  final WidgetBuilder? homePageBuilder;

  @override
  State<ShopAccessGate> createState() => _ShopAccessGateState();
}

class _ShopAccessGateState extends State<ShopAccessGate> {
  bool _checking = true;
  AppException? _error;
  bool _navigated = false;

  @override
  void initState() {
    super.initState();
    _checkShop();
  }

  Future<void> _checkShop() async {
    if (_checking == false) {
      setState(() {
        _checking = true;
        _error = null;
      });
    }
    try {
      final bool hasShop = await widget.hasShopChecker();
      if (!mounted || _navigated) return;
      _navigated = true;
      Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(
          builder: (BuildContext routeContext) => hasShop
              ? widget.homePageBuilder?.call(routeContext) ??
                    MainNavigationPage(
                      isDarkMode: widget.isDarkMode,
                      onThemeChanged: widget.onThemeChanged,
                    )
              : const CreateShopPage(),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _checking = false;
        _error = error is AppException
            ? error
            : const UnknownException(
                message:
                    'We couldn’t check your shop setup. Check your connection and try again.',
              );
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = Theme.of(context).colorScheme;
    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: _checking
              ? const Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    CircularProgressIndicator(),
                    SizedBox(height: 16),
                    Text('Checking your shop setup…'),
                  ],
                )
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Icon(
                      Icons.storefront_outlined,
                      size: 40,
                      color: colors.primary,
                    ),
                    const SizedBox(height: 16),
                    Text(
                      _error?.userMessage ?? 'Could not check your shop.',
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: _checkShop,
                      child: const Text('Try again'),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}

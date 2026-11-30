import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shop_manager/pages/welcome.dart';
import 'package:shop_manager/pages/main_navigation_page.dart';
import 'package:shop_manager/theme/app_themes.dart';
import 'package:shop_manager/services/auth_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Restore any persisted session (token & user). This loads secure storage values.
  await AuthSessionStore.restore();

  // If we have a saved session, attempt refresh if the token is expired.
  if (AuthSessionStore.current != null) {
    final bool expired = AuthSessionStore.isExpired;
    if (expired) {
      try {
        await BackendAuthService().refreshToken();
      } catch (_) {
        // Refresh failed: clear everything so app shows welcome/login
        AuthSessionStore.clear();
      }
    }
  }

  final bool goHome = AuthSessionStore.current != null && !AuthSessionStore.isExpired;

  runApp(ProviderScope(child: MainApp(goHome: goHome)));
}

class MainApp extends StatefulWidget {
  const MainApp({super.key, this.goHome = false});

  final bool goHome;

  @override
  State<MainApp> createState() => _MainAppState();
}

class _MainAppState extends State<MainApp> {
  bool _isDarkMode = false;

  void _onThemeChanged(bool value) {
    setState(() {
      _isDarkMode = value;
    });
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      home: widget.goHome
          ? MainNavigationPage(isDarkMode: _isDarkMode, onThemeChanged: _onThemeChanged)
          : WelcomePage(
              isDarkMode: _isDarkMode,
              onThemeChanged: _onThemeChanged,
            ),
      debugShowCheckedModeBanner: false,
      theme: AppThemes.lightTheme(),
      darkTheme: AppThemes.darkTheme(),
      themeMode: _isDarkMode ? ThemeMode.dark : ThemeMode.light,
    );
  }
}

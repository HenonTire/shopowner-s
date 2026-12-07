import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'dart:ui';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shop_manager/pages/welcome.dart';
import 'package:shop_manager/pages/onboarding/shop_access_gate.dart';
import 'package:shop_manager/theme/app_themes.dart';
import 'package:shop_manager/services/auth_service.dart';
import 'package:shop_manager/services/app_diagnostics.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  FlutterError.onError = (FlutterErrorDetails details) {
    AppDiagnostics.apiFailure('widget build', details.exception.runtimeType);
  };
  PlatformDispatcher.instance.onError = (Object error, StackTrace stackTrace) {
    AppDiagnostics.apiFailure('uncaught platform error', error.runtimeType);
    return true;
  };
  ErrorWidget.builder = (FlutterErrorDetails details) {
    if (kReleaseMode) {
      return const Material(
        child: Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text(
              'This section could not be displayed. Please try again.',
              textAlign: TextAlign.center,
            ),
          ),
        ),
      );
    }
    return ErrorWidget(details.exception);
  };

  // Restore any persisted session (token & user). This loads secure storage values.
  try {
    await AuthSessionStore.restore();
  } on AuthStorageFailure {
    // restore() has already kept the in-memory state unauthenticated and tried
    // to clear incomplete persisted state.
  }

  // If we have a saved session, attempt refresh if the token is expired.
  if (AuthSessionStore.current != null) {
    final bool expired = AuthSessionStore.isExpired;
    if (expired) {
      try {
        await BackendAuthService().refreshToken();
      } catch (_) {
        // Refresh failed: clear everything so app shows welcome/login
        try {
          await AuthSessionStore.clear();
        } catch (_) {
          // In-memory state is cleared before storage deletion is attempted.
        }
      }
    }
  }

  final bool goHome =
      AuthSessionStore.current != null && !AuthSessionStore.isExpired;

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
          ? ShopAccessGate(
              isDarkMode: _isDarkMode,
              onThemeChanged: _onThemeChanged,
            )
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

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'dart:ui';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shop_manager/pages/welcome.dart';
import 'package:shop_manager/pages/onboarding/shop_access_gate.dart';
import 'package:shop_manager/theme/app_themes.dart';
import 'package:shop_manager/services/auth_service.dart';
import 'package:shop_manager/services/app_diagnostics.dart';
import 'package:shop_manager/core/errors/app_exception.dart';
import 'package:shop_manager/services/shop_repository.dart';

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

  AppException? startupError;
  bool sessionExpired = false;
  // Resolve startup before exposing any authenticated screen.
  try {
    await AuthSessionStore.restore();
  } on AuthStorageFailure {
    // Incomplete or unreadable secure storage is handled by restore().
  }

  // If we have a saved session, attempt refresh if the token is expired.
  if (AuthSessionStore.current != null) {
    final bool expired = AuthSessionStore.isExpired;
    if (expired) {
      try {
        await BackendAuthService().refreshToken();
      } on UnauthorizedException {
        sessionExpired = true;
      } on AppException catch (error) {
        startupError = error;
      } catch (error) {
        startupError = safeStartupException(error);
      }
    }
  }

  final bool goHome =
      AuthSessionStore.current != null && !AuthSessionStore.isExpired;

  runApp(
    ProviderScope(
      child: MainApp(
        goHome: goHome,
        startupError: startupError,
        sessionExpired: sessionExpired,
      ),
    ),
  );
}

AppException safeStartupException(Object error) =>
    error is AppException ? error : const UnknownException();

class MainApp extends StatefulWidget {
  const MainApp({
    super.key,
    this.goHome = false,
    this.startupError,
    this.sessionExpired = false,
    this.hasShopChecker,
    this.authenticatedHomeBuilder,
    @visibleForTesting this.startupRetryOverride,
  });

  final bool goHome;
  final AppException? startupError;
  final bool sessionExpired;
  final Future<bool> Function()? hasShopChecker;
  final WidgetBuilder? authenticatedHomeBuilder;
  final Future<bool> Function()? startupRetryOverride;

  @override
  State<MainApp> createState() => _MainAppState();
}

class _MainAppState extends State<MainApp> {
  bool _isDarkMode = false;
  late bool _goHome = widget.goHome;
  late bool _sessionExpired = widget.sessionExpired;
  late AppException? _startupError = widget.startupError;
  bool _retryingStartup = false;

  Future<void> _retryStartup() async {
    setState(() {
      _retryingStartup = true;
      _startupError = null;
    });
    try {
      final Future<bool> Function()? retryOverride =
          widget.startupRetryOverride;
      if (retryOverride != null) {
        final bool signedIn = await retryOverride();
        if (!mounted) return;
        setState(() {
          _goHome = signedIn;
          _sessionExpired = false;
          _retryingStartup = false;
        });
        return;
      }
      try {
        await AuthSessionStore.restore();
      } on AuthStorageFailure {
        // The store has already discarded unreadable or incomplete data.
      }
      if (AuthSessionStore.current != null && AuthSessionStore.isExpired) {
        await BackendAuthService().refreshToken();
      }
      if (!mounted) return;
      setState(() {
        _goHome =
            AuthSessionStore.current != null && !AuthSessionStore.isExpired;
        _sessionExpired = false;
        _retryingStartup = false;
      });
    } on UnauthorizedException {
      if (!mounted) return;
      setState(() {
        _goHome = false;
        _sessionExpired = true;
        _retryingStartup = false;
      });
    } on AppException catch (error) {
      if (!mounted) return;
      setState(() {
        _startupError = error;
        _retryingStartup = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _startupError = safeStartupException(error);
        _retryingStartup = false;
      });
    }
  }

  void _onThemeChanged(bool value) {
    setState(() {
      _isDarkMode = value;
    });
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      home: _startupError != null
          ? _StartupRetryPage(
              retrying: _retryingStartup,
              onRetry: _retryStartup,
            )
          : _goHome && widget.authenticatedHomeBuilder != null
          ? Builder(builder: widget.authenticatedHomeBuilder!)
          : _goHome
          ? ShopAccessGate(
              isDarkMode: _isDarkMode,
              onThemeChanged: _onThemeChanged,
              hasShopChecker:
                  widget.hasShopChecker ??
                  () => BackendShopRepository().hasShop(),
              homePageBuilder: widget.authenticatedHomeBuilder,
            )
          : WelcomePage(
              isDarkMode: _isDarkMode,
              onThemeChanged: _onThemeChanged,
              message: _sessionExpired
                  ? 'Your session expired. Please log in again.'
                  : null,
            ),
      debugShowCheckedModeBanner: false,
      theme: AppThemes.lightTheme(),
      darkTheme: AppThemes.darkTheme(),
      themeMode: _isDarkMode ? ThemeMode.dark : ThemeMode.light,
    );
  }
}

class _StartupRetryPage extends StatelessWidget {
  const _StartupRetryPage({required this.retrying, required this.onRetry});

  final bool retrying;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              const Icon(Icons.cloud_off_outlined, size: 44),
              const SizedBox(height: 16),
              Text(
                'Can’t reach Shikela',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 8),
              const Text(
                'Check your connection and retry. Your saved session is safe.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 20),
              FilledButton.icon(
                onPressed: retrying ? null : onRetry,
                icon: retrying
                    ? const SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.refresh_rounded),
                label: Text(retrying ? 'Retrying…' : 'Retry'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

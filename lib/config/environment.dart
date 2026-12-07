import 'package:flutter/foundation.dart';

/// API configuration supplied at build time with `--dart-define`.
///
/// Debug builds default to localhost for existing local development workflows.
/// Release builds require an explicit HTTPS `API_BASE_URL`.
class Environment {
  Environment._();

  static const String devBackendUrl = 'http://localhost:8000';
  static const String _apiBaseUrl = String.fromEnvironment('API_BASE_URL');
  static const String _apiEnvironment = String.fromEnvironment(
    'APP_ENV',
    defaultValue: kReleaseMode ? 'production' : 'development',
  );

  static String get appEnvironment => _apiEnvironment;
  static bool get isProduction =>
      kReleaseMode || _apiEnvironment == 'production';

  static String getBackendUrl() =>
      resolveBackendUrl(configuredUrl: _apiBaseUrl, releaseBuild: kReleaseMode);

  @visibleForTesting
  static String resolveBackendUrl({
    required String configuredUrl,
    required bool releaseBuild,
  }) {
    final String configured = configuredUrl.trim();
    if (configured.isNotEmpty) return configured;
    if (releaseBuild) {
      throw const ApiConfigurationException(
        'API_BASE_URL must be set to the production HTTPS API URL.',
      );
    }
    return devBackendUrl;
  }

  static bool get useMockEarnings => shouldUseMockEarnings(
    requested: const bool.fromEnvironment(
      'USE_MOCK_EARNINGS',
      defaultValue: false,
    ),
    releaseBuild: kReleaseMode,
  );

  @visibleForTesting
  static bool shouldUseMockEarnings({
    required bool requested,
    required bool releaseBuild,
  }) => requested && !releaseBuild;
}

class ApiConfigurationException implements Exception {
  const ApiConfigurationException(this.message);
  final String message;

  @override
  String toString() => message;
}

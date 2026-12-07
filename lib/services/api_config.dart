import 'package:flutter/foundation.dart';
import 'package:shop_manager/config/environment.dart';

class ApiConfig {
  const ApiConfig._();

  static String get baseUrl => validateBaseUrl(Environment.getBackendUrl());

  /// Validates app and repository supplied URLs before any request can use them.
  static String validateBaseUrl(
    String value, {
    bool? releaseBuild,
    String? appEnvironment,
  }) {
    final String normalized = value.trim();
    final Uri? uri = Uri.tryParse(normalized);
    if (uri == null ||
        !uri.hasAuthority ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment) {
      throw const ApiConfigurationException(
        'API_BASE_URL is not a valid base URL.',
      );
    }

    final bool isRelease = releaseBuild ?? kReleaseMode;
    final String environment = appEnvironment ?? Environment.appEnvironment;
    if (uri.scheme == 'https') {
      return normalized.replaceFirst(RegExp(r'/+$'), '');
    }
    if (uri.scheme == 'http' &&
        !isRelease &&
        environment == 'development' &&
        _isPermittedDevelopmentHost(uri.host)) {
      return normalized.replaceFirst(RegExp(r'/+$'), '');
    }

    throw const ApiConfigurationException(
      'Insecure API URL rejected. Use HTTPS, or use HTTP only in a development build.',
    );
  }

  static bool _isPermittedDevelopmentHost(String host) {
    final String normalizedHost = host.toLowerCase();
    return normalizedHost == 'localhost' ||
        normalizedHost.endsWith('.localhost') ||
        normalizedHost == '127.0.0.1' ||
        normalizedHost == '::1' ||
        normalizedHost == '10.0.2.2' ||
        normalizedHost == '10.0.3.2' ||
        normalizedHost.endsWith('.ngrok-free.app') ||
        normalizedHost.endsWith('.ngrok.io') ||
        normalizedHost.endsWith('.trycloudflare.com') ||
        normalizedHost.endsWith('.loca.lt');
  }

  static Uri endpoint(String baseUrl, String path) {
    final String validated = validateBaseUrl(baseUrl);
    final String normalizedPath = path.startsWith('/') ? path : '/$path';
    return Uri.parse('$validated$normalizedPath');
  }
}

import 'dart:async' as async;
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:shop_manager/core/errors/app_exception.dart' as app;
import 'package:shop_manager/services/app_diagnostics.dart';

class ErrorMapper {
  const ErrorMapper._();

  static app.AppException fromObject(Object error, {StackTrace? stackTrace}) {
    if (error is app.AppException) return error;
    if (error is AuthCancelledMarker) return const app.CancelledException();
    if (error is http.ClientException ||
        error is SocketException ||
        error is HandshakeException ||
        error is HttpException) {
      return const app.NoConnectionException();
    }
    if (error is async.TimeoutException) return const app.TimeoutException();
    if (error is FormatException || error is JsonUnsupportedObjectError) {
      return const app.UnexpectedResponseException();
    }

    AppDiagnostics.apiFailure('unexpected request', error.runtimeType);
    return const app.UnknownException();
  }

  static app.AppException fromHttpResponse(http.Response response) {
    final int status = response.statusCode;
    final Map<String, dynamic>? body = _decodeBody(response.body);
    final Map<String, String> fields = body == null
        ? const <String, String>{}
        : _fieldErrors(body);
    final String? detail = body == null ? null : _detail(body);
    final String lowerDetail = detail?.toLowerCase() ?? '';
    if ((status == 400 || status == 409 || status == 422) &&
        lowerDetail.contains('email') &&
        (lowerDetail.contains('already exists') ||
            lowerDetail.contains('already registered') ||
            lowerDetail.contains('already in use') ||
            lowerDetail.contains('taken'))) {
      return app.ValidationException(
        message: 'Please correct the highlighted information.',
        fieldErrors: <String, String>{
          ...fields,
          'email': 'An account with this email already exists.',
        },
        statusCode: status,
      );
    }

    if (status == 401) return const app.UnauthorizedException();
    if (status == 403) {
      final String lowerDetail = detail?.toLowerCase() ?? '';
      if (lowerDetail.contains('verif') &&
          (lowerDetail.contains('email') || lowerDetail.contains('account'))) {
        return const app.ValidationException(
          message: 'Verify your email before logging in. Check your inbox.',
          fieldErrors: <String, String>{
            'identifier': 'This account’s email needs verification.',
          },
          statusCode: 403,
        );
      }
      return const app.ForbiddenException();
    }
    if (status == 404) return const app.NotFoundException();
    if (status == 409) {
      if (fields.isNotEmpty) {
        return app.ValidationException(
          message: 'Please correct the highlighted information.',
          fieldErrors: fields,
          statusCode: status,
        );
      }
      if (lowerDetail.contains('email')) {
        return const app.ValidationException(
          message: 'Please correct the highlighted information.',
          fieldErrors: <String, String>{
            'email': 'An account with this email already exists.',
          },
          statusCode: 409,
        );
      }
      return const app.ConflictException();
    }
    if (status == 429) {
      return app.RateLimitException(retryAfter: _retryAfter(response.headers));
    }
    if (status >= 500) {
      return app.ServerException(
        statusCode: status,
        retryAfter: _retryAfter(response.headers),
      );
    }

    if (body != null) {
      if (status == 400 || status == 422 || fields.isNotEmpty) {
        return app.ValidationException(
          message: fields.isNotEmpty
              ? 'Please correct the highlighted information.'
              : 'Some information needs to be corrected. Review the form and try again.',
          fieldErrors: fields,
          statusCode: status,
        );
      }
    }

    if (status >= 400) {
      return const app.UnknownException(
        message: 'The request could not be completed. Please try again.',
      );
    }
    return const app.UnexpectedResponseException();
  }

  static dynamic decodeJson(String source) {
    try {
      return jsonDecode(source);
    } on FormatException {
      throw const app.UnexpectedResponseException();
    }
  }

  static Map<String, dynamic>? _decodeBody(String body) {
    final String trimmed = body.trim();
    if (trimmed.isEmpty || trimmed.startsWith('<')) return null;
    try {
      final Object? decoded = jsonDecode(trimmed);
      return decoded is Map<String, dynamic> ? decoded : null;
    } on FormatException {
      return null;
    }
  }

  static String? _detail(Map<String, dynamic> body) {
    for (final String key in const <String>['detail', 'message', 'error']) {
      final Object? value = body[key];
      if (value is String) {
        final String clean = _sanitize(value);
        if (clean.isNotEmpty) return clean;
      }
    }
    final Object? nonField = body['non_field_errors'];
    if (nonField is List) {
      for (final Object? item in nonField) {
        if (item is String) {
          final String clean = _sanitize(item);
          if (clean.isNotEmpty) return clean;
        }
      }
    }
    return null;
  }

  static Map<String, String> _fieldErrors(Map<String, dynamic> body) {
    final Map<String, String> result = <String, String>{};
    for (final MapEntry<String, dynamic> entry in body.entries) {
      if (entry.key == 'detail' ||
          entry.key == 'message' ||
          entry.key == 'error' ||
          entry.key == 'non_field_errors') {
        continue;
      }
      String? candidate;
      if (entry.value is String) {
        candidate = entry.value as String;
      } else if (entry.value is List) {
        for (final Object? item in entry.value as List) {
          if (item is String) {
            candidate = item;
            break;
          }
        }
      }
      if (candidate != null) {
        final String clean = _sanitize(
          _rewriteFieldMessage(entry.key, candidate),
        );
        if (clean.isNotEmpty) result[_fieldKey(entry.key)] = clean;
      }
    }
    return result;
  }

  static String _sanitize(String value) {
    String clean = value
        .replaceAll(RegExp(r'<[^>]*>'), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    clean = clean.replaceAll(
      RegExp(
        r'\b(authorization|cookie|access[_-]?token|refresh[_-]?token|password|verification[_ -]?code|account[_ -]?number)\s*[:=]\s*[^,\s;]+',
        caseSensitive: false,
      ),
      r'$1=[redacted]',
    );
    clean = clean.replaceAll(RegExp(r'\b\d[\d -]{6,}\d\b'), '[redacted]');
    if (clean.length > 160) clean = '${clean.substring(0, 157)}...';
    return clean;
  }

  static String _rewriteFieldMessage(String field, String message) {
    final String label = _fieldLabels[field] ?? 'this information';
    final String lower = message.toLowerCase();
    if (lower.contains('may not be blank') ||
        lower.contains('this field is required')) {
      return 'Enter $label.';
    }
    if (lower.contains('valid email') ||
        lower.contains('enter a valid email')) {
      return 'Enter an email like name@example.com.';
    }
    if (lower.contains('already exists') ||
        lower.contains('already in use') ||
        lower.contains('already registered') ||
        lower.contains('taken')) {
      if (field == 'email') {
        return 'An account with this email already exists.';
      }
      if (field == 'name' || field == 'shop_name') {
        return 'That shop name is already in use. Choose another name.';
      }
      if (field == 'domain' || field == 'custom_domain') {
        return 'That domain is already in use. Choose another domain.';
      }
      return 'That $label is already in use.';
    }
    if (field == 'password' || field == 'new_password') {
      if (lower.contains('common') ||
          lower.contains('too short') ||
          lower.contains('too weak') ||
          lower.contains('at least')) {
        return 'Choose a longer password that is harder to guess.';
      }
    }
    if (field == 'phone' || field == 'phone_number' || field == 'mobile') {
      if (lower.contains('valid') ||
          lower.contains('invalid') ||
          lower.contains('format')) {
        return 'Enter a valid phone number.';
      }
    }
    if (field == 'name' || field == 'shop_name') {
      if (lower.contains('already') ||
          lower.contains('taken') ||
          lower.contains('exists')) {
        return 'That shop name is already in use. Choose another name.';
      }
      if (lower.contains('too short') || lower.contains('at least')) {
        return 'Enter a shop name with at least 2 characters.';
      }
    }
    if (field == 'domain' || field == 'custom_domain') {
      if (lower.contains('already') ||
          lower.contains('taken') ||
          lower.contains('exists')) {
        return 'That domain is already in use. Choose another domain.';
      }
      if (lower.contains('valid') ||
          lower.contains('invalid') ||
          lower.contains('format')) {
        return 'Enter a valid domain name.';
      }
    }
    // Backend validation text is not user-facing copy. It can contain
    // implementation details or echoed input, so use a safe prompt instead.
    return 'Check this information.';
  }

  static String _fieldKey(String key) => key.replaceAll('-', '_');

  static const Map<String, String> _fieldLabels = <String, String>{
    'email': 'an email address',
    'password': 'a password',
    'current_password': 'your current password',
    'new_password': 'a new password',
    'first_name': 'your first name',
    'last_name': 'your last name',
    'phone_number': 'a phone number',
    'full_address': 'an address',
    'name': 'a shop name',
    'shop_name': 'a shop name',
    'domain': 'a domain name',
    'custom_domain': 'a domain name',
    'phone': 'a phone number',
    'mobile': 'a phone number',
    'regions': 'delivery regions',
    'fee': 'a delivery fee',
  };

  static Duration? _retryAfter(Map<String, String> headers) {
    final String? value = headers['retry-after'];
    if (value == null) return null;
    final int? seconds = int.tryParse(value);
    if (seconds != null) return Duration(seconds: seconds);
    try {
      final DateTime date = HttpDate.parse(value);
      final Duration wait = date.difference(DateTime.now().toUtc());
      return wait.isNegative ? Duration.zero : wait;
    } on FormatException {
      return null;
    }
  }
}

class AuthCancelledMarker implements Exception {
  const AuthCancelledMarker();
}

import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:jwt_decoder/jwt_decoder.dart';
import 'package:http/http.dart' as http;
import 'package:shop_manager/core/errors/api_retry.dart'; // ← add this line
import 'package:shop_manager/services/api_config.dart';
import 'package:shop_manager/services/app_diagnostics.dart';
import 'package:shop_manager/core/errors/app_exception.dart';
import 'package:shop_manager/core/errors/error_mapper.dart';

abstract interface class AuthSecureStorage {
  Future<void> write({required String key, required String value});
  Future<String?> read({required String key});
  Future<void> delete({required String key});
}

class FlutterSecureAuthStorage implements AuthSecureStorage {
  FlutterSecureAuthStorage([FlutterSecureStorage? storage])
    : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;

  @override
  Future<void> write({required String key, required String value}) =>
      _storage.write(key: key, value: value);

  @override
  Future<String?> read({required String key}) => _storage.read(key: key);

  @override
  Future<void> delete({required String key}) => _storage.delete(key: key);
}

class AuthStorageFailure implements Exception {
  const AuthStorageFailure(this.message);
  final String message;

  @override
  String toString() => message;
}

class LoginRequest {
  const LoginRequest({required this.identifier, required this.password});

  final String identifier;
  final String password;

  Map<String, dynamic> toJson() {
    return <String, dynamic>{'email': identifier, 'password': password};
  }
}

/// Request DTO for registering a shop owner. Fields kept minimal to match
/// the backend's /auth/register-shop-owner/ expectation: name, email,
/// password and phone_number. Adjust if the backend expects different keys.
class RegisterRequest {
  const RegisterRequest({
    required this.firstName,
    required this.lastName,
    required this.email,
    required this.password,
    this.phoneNumber,
  });

  final String firstName;
  final String lastName;
  final String email;
  final String password;
  final String? phoneNumber;

  Map<String, dynamic> toJson() {
    final Map<String, dynamic> data = <String, dynamic>{
      'first_name': firstName,
      'last_name': lastName,
      'email': email,
      'password': password,
    };
    if (phoneNumber != null && phoneNumber!.isNotEmpty) {
      data['phone_number'] = phoneNumber;
    }
    return data;
  }
}

class AuthUser {
  const AuthUser({
    required this.id,
    required this.email,
    required this.name,
    required this.shopName,
    required this.role,
    required this.phone,
    this.isVerified = false,
  });

  final String id;
  final String email;
  final String name;
  final String shopName;
  final String role;
  final String? phone;
  final bool isVerified;

  factory AuthUser.fromJson(Map<String, dynamic> json) {
    final String firstName = json['first_name']?.toString() ?? '';
    final String lastName = json['last_name']?.toString() ?? '';
    final String combinedName = '$firstName $lastName'.trim();

    return AuthUser(
      id: json['id']?.toString() ?? '',
      email: json['email']?.toString() ?? '',
      name: json['name']?.toString().isNotEmpty == true
          ? json['name'].toString()
          : combinedName,
      shopName:
          json['shopName']?.toString() ?? json['shop_name']?.toString() ?? '',
      role: json['role']?.toString() ?? '',
      phone:
          json['phone_number']?.toString() ?? json['phone']?.toString() ?? '',
      isVerified: json['email_verified'] == true,
    );
  }

  AuthUser copyWith({
    String? id,
    String? email,
    String? name,
    String? shopName,
    String? role,
    String? phone,
    bool? isVerified,
  }) {
    return AuthUser(
      id: id ?? this.id,
      email: email ?? this.email,
      name: name ?? this.name,
      shopName: shopName ?? this.shopName,
      role: role ?? this.role,
      phone: phone ?? this.phone,
      isVerified: isVerified ?? this.isVerified,
    );
  }
}

class AuthSession {
  const AuthSession({required this.token, required this.user});

  final String token;
  final AuthUser user;
}

class AuthSessionStore {
  AuthSessionStore._();

  static AuthSession? _current;

  static AuthSession? get current => _current;
  static String? get token => _current?.token;

  static AuthUser? get user => _current?.user;

  // --- Persistence helpers ---
  static const String _kToken = 'auth_token';
  static const String _kUser = 'auth_user';
  static const String _kCookie = 'auth_cookie';
  static AuthSecureStorage _secure = FlutterSecureAuthStorage();
  static Future<void> _operationQueue = Future<void>.value();
  static Future<void>? _clearInFlight;

  @visibleForTesting
  static void useStorageForTesting(AuthSecureStorage storage) {
    _secure = storage;
    _operationQueue = Future<void>.value();
    _clearInFlight = null;
    _current = null;
  }

  @visibleForTesting
  static void resetStorageForTesting() {
    _secure = FlutterSecureAuthStorage();
    _operationQueue = Future<void>.value();
    _clearInFlight = null;
    _current = null;
  }

  static Future<T> _serialized<T>(Future<T> Function() operation) {
    final Future<T> result = _operationQueue.then((_) => operation());
    _operationQueue = result.then<void>(
      (_) {},
      onError: (Object _, StackTrace __) {},
    );
    return result;
  }

  /// Persists all session values before exposing the authenticated session.
  static Future<void> save(AuthSession session) => _serialized(() async {
    _current = null;
    try {
      await _secure.write(key: _kToken, value: session.token);
      await _secure.write(
        key: _kUser,
        value: jsonEncode(<String, dynamic>{
          'id': session.user.id,
          'email': session.user.email,
          'name': session.user.name,
          'shop_name': session.user.shopName,
          'role': session.user.role,
          'phone_number': session.user.phone,
          'email_verified': session.user.isVerified,
        }),
      );

      // write expiry (optional)
      try {
        final DateTime exp = JwtDecoder.getExpirationDate(session.token);
        await _secure.write(
          key: '${_kToken}_expires',
          value: exp.toIso8601String(),
        );
      } catch (_) {
        // Some backends use opaque access tokens without a JWT expiry claim.
      }
      _current = session;
    } catch (_) {
      _current = null;
      await _deletePersistedBestEffort();
      throw const AuthStorageFailure('Could not securely save your session.');
    }
  });

  /// Update user in-memory and in persistent storage.
  static Future<void> updateUser(AuthUser user) => _serialized(() async {
    final AuthSession? session = _current;
    if (session == null) return;
    try {
      await _secure.write(
        key: _kUser,
        value: jsonEncode(<String, dynamic>{
          'id': user.id,
          'email': user.email,
          'name': user.name,
          'shop_name': user.shopName,
          'role': user.role,
          'phone_number': user.phone,
          'email_verified': user.isVerified,
        }),
      );
      _current = AuthSession(token: session.token, user: user);
    } catch (_) {
      throw const AuthStorageFailure('Could not securely update your session.');
    }
  });

  /// Clears in-memory session and wipes persisted values.
  static Future<void> clear() {
    final Future<void>? existing = _clearInFlight;
    if (existing != null) return existing;
    _current = null;
    final Future<void> operation = _serialized(() async {
      Object? firstError;
      for (final String key in <String>[
        _kToken,
        _kUser,
        '${_kToken}_expires',
        _kCookie,
      ]) {
        try {
          await _secure.delete(key: key);
        } catch (error) {
          firstError ??= error;
        }
      }
      if (firstError != null) {
        throw const AuthStorageFailure(
          'Could not clear all saved session data.',
        );
      }
    }).whenComplete(() => _clearInFlight = null);
    _clearInFlight = operation;
    return operation;
  }

  static Future<void> _deletePersistedBestEffort() async {
    for (final String key in <String>[
      _kToken,
      _kUser,
      '${_kToken}_expires',
      _kCookie,
    ]) {
      try {
        await _secure.delete(key: key);
      } catch (_) {
        // Preserve the original save failure while attempting every deletion.
      }
    }
  }

  /// Restores persisted session into memory. Call this during app startup.
  static Future<void> restore() => _serialized(() async {
    _current = null;
    try {
      final String? token = await _secure.read(key: _kToken);
      final String? userJson = await _secure.read(key: _kUser);
      if (token != null &&
          token.isNotEmpty &&
          userJson != null &&
          userJson.isNotEmpty) {
        final Map<String, dynamic> userMap =
            ErrorMapper.decodeJson(userJson) as Map<String, dynamic>;
        final AuthUser user = AuthUser.fromJson(userMap);
        if (user.id.trim().isEmpty ||
            (user.email.trim().isEmpty && user.name.trim().isEmpty)) {
          throw const FormatException('Incomplete stored user record.');
        }
        _current = AuthSession(token: token, user: user);
      } else {
        await _deletePersistedBestEffort();
      }
    } catch (_) {
      await _deletePersistedBestEffort();
      throw const AuthStorageFailure('Could not restore the saved session.');
    }
  });

  /// Returns whether the currently-loaded access token is expired.
  /// If no session exists, this returns true.
  static bool get isExpired {
    if (_current == null) return true;
    try {
      return JwtDecoder.isExpired(_current!.token);
    } catch (_) {
      return true;
    }
  }

  /// Persist raw Set-Cookie header value (server may set refresh cookie here).
  static Future<void> persistCookieHeader(String? header) async {
    try {
      await _serialized(() async {
        if (header == null || header.isEmpty) {
          await _secure.delete(key: _kCookie);
        } else {
          await _secure.write(key: _kCookie, value: header);
        }
      });
    } catch (_) {
      throw const AuthStorageFailure(
        'Could not securely save the refresh credential.',
      );
    }
  }

  /// Returns the stored cookie header (if any) to be sent on subsequent requests.
  static Future<String?> getStoredCookie() async {
    try {
      final String? raw = await _serialized(() => _secure.read(key: _kCookie));
      if (raw == null || raw.isEmpty) return null;
      // raw Set-Cookie header may contain attributes like Path, HttpOnly, etc.
      // Return only the cookie name=value pair suitable for the Cookie header.
      // If multiple cookies were concatenated, take the first pair.
      final String first = raw.split(',').first;
      final String pair = first.split(';').first.trim();
      return pair;
    } catch (_) {
      throw const AuthStorageFailure(
        'Could not read the saved refresh credential.',
      );
    }
  }
}

class AuthFailure extends AppException {
  const AuthFailure(String message)
    : super(
        userMessage: message,
        recovery: RecoveryAction.retry,
        code: 'AUTH_FAILURE',
      );

  String get message => userMessage;
}

abstract class AuthService {
  Future<void> login(LoginRequest request);
}

class MockAuthService implements AuthService {
  const MockAuthService();

  @override
  Future<void> login(LoginRequest request) async {
    await Future<void>.delayed(const Duration(milliseconds: 900));

    if (request.identifier.toLowerCase() == 'henon' &&
        request.password == 'Henon@12') {
      return;
    }

    throw const AuthFailure('Invalid credentials. Try demo@shikela.com');
  }
}

class BackendAuthService implements AuthService {
  BackendAuthService({String? baseUrl, this.client})
    : baseUrl = ApiConfig.validateBaseUrl(baseUrl ?? ApiConfig.baseUrl);

  final String baseUrl;
  final http.Client? client;
  static Future<void>? _refreshInFlight;
  static Future<void>? _logoutAllInFlight;

  /// Registers a new shop-owner account via POST /auth/register-shop-owner/.
  /// Registration does NOT log the user in — email verification is required
  /// before login, so this just returns the created user's basic info.
  /// Callers should show a "check your email" screen, not navigate into
  /// the authenticated app shell.
  Future<AuthUser> register(RegisterRequest request) async {
    final http.Client activeClient = ApiHttpClient(client ?? http.Client());
    final Uri endpoint = _endpoint('/auth/register-shop-owner/');

    try {
      final http.Response response = await activeClient.post(
        endpoint,
        headers: const <String, String>{
          'Accept': 'application/json',
          'Content-Type': 'application/json',
        },
        body: jsonEncode(request.toJson()),
      );
      AppDiagnostics.apiResponse('registration', response.statusCode);

      final Map<String, dynamic> body = _decodeBody(response.body);

      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw ErrorMapper.fromHttpResponse(response);
      }

      // Registration response is just the plain user object — no token.
      final AuthUser createdUser = AuthUser.fromJson(body);

      return createdUser;
    } on AppException {
      rethrow;
    } on FormatException {
      throw const AuthFailure(
        'Registration failed because the server returned invalid data.',
      );
    } catch (error) {
      AppDiagnostics.apiFailure('registration', error.runtimeType);
      throw ErrorMapper.fromObject(error);
    } finally {
      if (client == null) {
        activeClient.close();
      }
    }
  }

  bool _isInvalidRefreshCredential(http.Response response) {
    if (response.statusCode != 400) return false;
    try {
      final Object? decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic>) return false;
      final String detail = <Object?>[
        decoded['detail'],
        decoded['code'],
      ].whereType<String>().join(' ').toLowerCase();
      return detail.contains('token_not_valid') ||
          detail.contains('invalid token') ||
          detail.contains('token is invalid') ||
          detail.contains('refresh token expired');
    } catch (_) {
      return false;
    }
  }

  @override
  Future<void> login(LoginRequest request) async {
    final http.Client activeClient = ApiHttpClient(client ?? http.Client());
    final Uri endpoint = _endpoint('/auth/login/');

    try {
      final http.Response response = await activeClient.post(
        endpoint,
        headers: const <String, String>{
          'Accept': 'application/json',
          'Content-Type': 'application/json',
        },
        body: jsonEncode(request.toJson()),
      );
      AppDiagnostics.apiResponse('login', response.statusCode);

      final Map<String, dynamic> body = _decodeBody(response.body);

      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw ErrorMapper.fromHttpResponse(response);
      }

      final String token =
          body['access']?.toString() ??
          body['token']?.toString() ??
          body['access_token']?.toString() ??
          '';
      final Object? userBody = body['user'];

      if (token.isEmpty || userBody is! Map<String, dynamic>) {
        throw const AuthFailure(
          'Login response was missing token or user data.',
        );
      }

      final AuthUser user = AuthUser.fromJson(userBody);
      if (user.id.trim().isEmpty ||
          (user.email.trim().isEmpty && user.name.trim().isEmpty)) {
        throw const AuthFailure(
          'Login response was missing required user information.',
        );
      }

      // Persist any refresh cookie sent as Set-Cookie so it can be reused after app restart.
      final String? setCookie = response.headers['set-cookie'];
      await AuthSessionStore.persistCookieHeader(setCookie);

      await AuthSessionStore.save(AuthSession(token: token, user: user));
    } on AuthStorageFailure {
      await AuthSessionStore.clear();
      throw const AuthFailure(
        'Could not securely save your session. Try again.',
      );
    } on AppException {
      rethrow;
    } on FormatException {
      throw const UnexpectedResponseException();
    } catch (error) {
      AppDiagnostics.apiFailure('login', error.runtimeType);
      throw ErrorMapper.fromObject(error);
    } finally {
      if (client == null) {
        activeClient.close();
      }
    }
  }

  /// Attempts to refresh the access token by POSTing to the backend refresh endpoint.
  /// It relies on the refresh token being sent as an httpOnly cookie by the server during login.
  /// The stored cookie header (if any) will be attached to the request.
  Future<void> refreshToken() {
    return _refreshInFlight ??= _refreshTokenOnce().whenComplete(() {
      _refreshInFlight = null;
    });
  }

  Future<void> _refreshTokenOnce() async {
    final http.Client activeClient = ApiHttpClient(client ?? http.Client());
    final Uri endpoint = _endpoint('/auth/refresh/');

    try {
      final String? cookie = await AuthSessionStore.getStoredCookie();
      final Map<String, String> headers = <String, String>{
        'Accept': 'application/json',
      };
      if (cookie != null && cookie.isNotEmpty) {
        headers['Cookie'] = cookie;
      }

      final http.Response response = await activeClient.post(
        endpoint,
        headers: headers,
      );
      AppDiagnostics.apiResponse('token refresh', response.statusCode);

      final Map<String, dynamic> body = _decodeBody(response.body);

      if (response.statusCode < 200 || response.statusCode >= 300) {
        if (_isInvalidRefreshCredential(response)) {
          throw const UnauthorizedException();
        }
        throw ErrorMapper.fromHttpResponse(response);
      }

      final String token =
          body['access']?.toString() ??
          body['token']?.toString() ??
          body['access_token']?.toString() ??
          '';

      if (token.isEmpty) {
        throw const AuthFailure(
          'Refresh response did not include a new access token.',
        );
      }

      final AuthUser? currentUser = AuthSessionStore.user;
      if (currentUser == null) {
        throw const AuthFailure(
          'No current user to attach refreshed token to.',
        );
      }

      final String? refreshedCookie = response.headers['set-cookie'];
      if (refreshedCookie != null && refreshedCookie.isNotEmpty) {
        await AuthSessionStore.persistCookieHeader(refreshedCookie);
      }
      await AuthSessionStore.save(AuthSession(token: token, user: currentUser));
    } on UnauthorizedException {
      await AuthSessionStore.clear();
      rethrow;
    } on AppException {
      // A network, timeout, rate-limit, or server failure does not prove the
      // saved refresh credential is invalid. Keep the session for a retry.
      rethrow;
    } catch (error) {
      AppDiagnostics.apiFailure('token refresh', error.runtimeType);
      throw ErrorMapper.fromObject(error);
    } finally {
      if (client == null) {
        activeClient.close();
      }
    }
  }

  /// Fetches the full profile (phone_number, location, badge, score, etc.)
  /// via GET /auth/user/me/ and merges it into AuthSessionStore.
  Future<AuthUser> fetchMyProfile() async {
    final AuthUser? currentUser = AuthSessionStore.user;
    final String? currentToken = AuthSessionStore.token;
    if (currentUser == null || currentToken == null) {
      throw const AuthFailure('Not logged in.');
    }

    final http.Client activeClient = ApiHttpClient(client ?? http.Client());
    final Uri endpoint = _endpoint('/auth/user/me/');

    try {
      final http.Response response = await activeClient.get(
        endpoint,
        headers: <String, String>{
          'Accept': 'application/json',
          'Authorization': 'Bearer $currentToken',
        },
      );
      AppDiagnostics.apiResponse('profile fetch', response.statusCode);

      final Map<String, dynamic> body = _decodeBody(response.body);

      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw ErrorMapper.fromHttpResponse(response);
      }

      final AuthUser fetched = AuthUser.fromJson(body);
      final AuthUser merged = currentUser.copyWith(
        name: fetched.name.isNotEmpty ? fetched.name : null,
        email: fetched.email.isNotEmpty ? fetched.email : null,
        phone: fetched.phone,
        isVerified: fetched.isVerified,
        // role / shopName intentionally NOT overwritten — this endpoint doesn't return them.
      );
      await AuthSessionStore.updateUser(merged);
      return merged;
    } on AppException {
      rethrow;
    } catch (error) {
      AppDiagnostics.apiFailure('profile fetch', error.runtimeType);
      throw ErrorMapper.fromObject(error);
    } finally {
      if (client == null) {
        activeClient.close();
      }
    }
  }

  /// Partially updates the current user's profile via PATCH /auth/user/me/
  /// and merges the result into AuthSessionStore.
  Future<AuthUser> updateMyProfile(Map<String, dynamic> updates) async {
    final String? currentToken = AuthSessionStore.token;
    if (currentToken == null) {
      throw const AuthFailure('Not logged in.');
    }

    final http.Client activeClient = ApiHttpClient(client ?? http.Client());
    final Uri endpoint = _endpoint('/auth/user/me/');

    try {
      final http.Response response = await activeClient.patch(
        endpoint,
        headers: <String, String>{
          'Accept': 'application/json',
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $currentToken',
        },
        body: jsonEncode(updates),
      );
      AppDiagnostics.apiResponse('profile update', response.statusCode);

      final Map<String, dynamic> body = _decodeBody(response.body);

      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw ErrorMapper.fromHttpResponse(response);
      }

      final AuthUser? currentUser = AuthSessionStore.user;
      final AuthUser fetched = AuthUser.fromJson(body);
      final AuthUser merged = (currentUser ?? fetched).copyWith(
        name: fetched.name.isNotEmpty ? fetched.name : null,
        email: fetched.email.isNotEmpty ? fetched.email : null,
        phone: fetched.phone,
      );
      await AuthSessionStore.updateUser(merged);
      return merged;
    } on AppException {
      rethrow;
    } catch (error) {
      AppDiagnostics.apiFailure('profile update', error.runtimeType);
      throw ErrorMapper.fromObject(error);
    } finally {
      if (client == null) {
        activeClient.close();
      }
    }
  }

  /// Changes the current user's password via POST /auth/change-password/.
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    final String? currentToken = AuthSessionStore.token;
    if (currentToken == null) {
      throw const AuthFailure('Not logged in.');
    }

    final http.Client activeClient = ApiHttpClient(client ?? http.Client());
    final Uri endpoint = _endpoint('/auth/change-password/');

    try {
      final http.Response response = await activeClient.post(
        endpoint,
        headers: <String, String>{
          'Accept': 'application/json',
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $currentToken',
        },
        body: jsonEncode(<String, dynamic>{
          'current_password': currentPassword,
          'new_password': newPassword,
        }),
      );
      AppDiagnostics.apiResponse('password change', response.statusCode);

      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw ErrorMapper.fromHttpResponse(response);
      }
    } on AppException {
      rethrow;
    } catch (error) {
      AppDiagnostics.apiFailure('password change', error.runtimeType);
      throw ErrorMapper.fromObject(error);
    } finally {
      if (client == null) {
        activeClient.close();
      }
    }
  }

  /// Logs out from all devices via POST /auth/logout-all/ and clears
  /// the local session — caller is responsible for navigating to login.
  Future<void> logoutAllDevices() {
    return _logoutAllInFlight ??= _logoutAllDevicesOnce().whenComplete(() {
      _logoutAllInFlight = null;
    });
  }

  Future<void> _logoutAllDevicesOnce() async {
    final String? currentToken = AuthSessionStore.token;
    if (currentToken == null) {
      await AuthSessionStore.clear();
      throw const AuthFailure('Not logged in.');
    }

    final http.Client activeClient = ApiHttpClient(client ?? http.Client());
    final Uri endpoint = _endpoint('/auth/logout-all/');

    try {
      final http.Response response = await activeClient.post(
        endpoint,
        headers: <String, String>{
          'Accept': 'application/json',
          'Authorization': 'Bearer $currentToken',
        },
      );
      AppDiagnostics.apiResponse('logout all devices', response.statusCode);

      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw ErrorMapper.fromHttpResponse(response);
      }
    } on AppException {
      rethrow;
    } catch (error) {
      AppDiagnostics.apiFailure('logout all devices', error.runtimeType);
      throw ErrorMapper.fromObject(error);
    } finally {
      try {
        await AuthSessionStore.clear();
      } finally {
        if (client == null) {
          activeClient.close();
        }
      }
    }
  }

  /// Requests a new verification email via POST /auth/resend-verification/.
  Future<void> resendVerificationEmail(String email) async {
    final http.Client activeClient = ApiHttpClient(client ?? http.Client());
    final Uri endpoint = _endpoint('/auth/resend-verification/');

    try {
      final http.Response response = await activeClient.post(
        endpoint,
        headers: const <String, String>{
          'Accept': 'application/json',
          'Content-Type': 'application/json',
        },
        body: jsonEncode(<String, dynamic>{'email': email}),
      );

      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw ErrorMapper.fromHttpResponse(response);
      }
    } on AppException {
      rethrow;
    } catch (error) {
      AppDiagnostics.apiFailure('verification email', error.runtimeType);
      throw ErrorMapper.fromObject(error);
    } finally {
      if (client == null) {
        activeClient.close();
      }
    }
  }

  /// Deletes the current user's account via POST /auth/delete-account/
  /// (password-confirmed) and clears the local session on success.
  Future<void> deleteAccount({required String password}) async {
    final String? currentToken = AuthSessionStore.token;
    if (currentToken == null) {
      throw const AuthFailure('Not logged in.');
    }

    final http.Client activeClient = ApiHttpClient(client ?? http.Client());
    final Uri endpoint = _endpoint('/auth/delete-account/');

    try {
      final http.Response response = await activeClient.post(
        endpoint,
        headers: <String, String>{
          'Accept': 'application/json',
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $currentToken',
        },
        body: jsonEncode(<String, dynamic>{'password': password}),
      );

      // 204 No Content has no body to decode.
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw ErrorMapper.fromHttpResponse(response);
      }

      await AuthSessionStore.clear();
    } on AppException {
      rethrow;
    } catch (error) {
      AppDiagnostics.apiFailure('account deletion', error.runtimeType);
      throw ErrorMapper.fromObject(error);
    } finally {
      if (client == null) {
        activeClient.close();
      }
    }
  }

  Uri _endpoint(String path) {
    final String normalizedBaseUrl = baseUrl.endsWith('/')
        ? baseUrl.substring(0, baseUrl.length - 1)
        : baseUrl;
    return Uri.parse('$normalizedBaseUrl$path');
  }

  Map<String, dynamic> _decodeBody(String body) {
    if (body.trim().isEmpty) {
      return <String, dynamic>{};
    }

    final Object? decoded = ErrorMapper.decodeJson(body);
    if (decoded is Map<String, dynamic>) {
      return decoded;
    }

    throw const FormatException('Expected a JSON object.');
  }
}

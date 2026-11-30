import 'dart:convert';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:jwt_decoder/jwt_decoder.dart';
import 'package:http/http.dart' as http; // ← add this line
import 'package:shop_manager/services/api_config.dart';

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
  static final FlutterSecureStorage _secure = const FlutterSecureStorage();

  /// Save the in-memory session and persist it to secure storage.
  /// This method intentionally returns void so existing callers don't need to await it.
  static void save(AuthSession session) {
    print("SESSION SAVED");
    _current = session;
    _persistSession(session);
  }

  static Future<void> _persistSession(AuthSession session) async {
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
        // ignore
      }
    } catch (e) {
      print('Failed to persist session: $e');
    }
  }

  /// Update user in-memory and in persistent storage.
  static void updateUser(AuthUser user) {
    if (_current == null) return;
    print("SESSION USER UPDATED: phone=${user.phone}");
    _current = AuthSession(token: _current!.token, user: user);
    _persistUser(user);
  }

  static Future<void> _persistUser(AuthUser user) async {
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
    } catch (e) {
      print('Failed to persist user: $e');
    }
  }

  /// Clears in-memory session and wipes persisted values.
  static void clear() {
    _current = null;
    _clearPersisted();
  }

  static Future<void> _clearPersisted() async {
    try {
      await _secure.delete(key: _kToken);
      await _secure.delete(key: _kUser);
      await _secure.delete(key: '${_kToken}_expires');
      await _secure.delete(key: _kCookie);
    } catch (e) {
      print('Failed to clear persisted session: $e');
    }
  }

  /// Restores persisted session into memory. Call this during app startup.
  static Future<void> restore() async {
    try {
      final String? token = await _secure.read(key: _kToken);
      final String? userJson = await _secure.read(key: _kUser);
      if (token != null && userJson != null) {
        final Map<String, dynamic> userMap =
            jsonDecode(userJson) as Map<String, dynamic>;
        final AuthUser user = AuthUser.fromJson(userMap);
        _current = AuthSession(token: token, user: user);
      }
    } catch (e) {
      print('Failed to restore session: $e');
      await _clearPersisted();
    }
  }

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
    if (header == null) return;
    try {
      await _secure.write(key: _kCookie, value: header);
    } catch (e) {
      print('Failed to persist cookie header: $e');
    }
  }

  /// Returns the stored cookie header (if any) to be sent on subsequent requests.
  static Future<String?> getStoredCookie() async {
    try {
      final String? raw = await _secure.read(key: _kCookie);
      if (raw == null || raw.isEmpty) return null;
      // raw Set-Cookie header may contain attributes like Path, HttpOnly, etc.
      // Return only the cookie name=value pair suitable for the Cookie header.
      // If multiple cookies were concatenated, take the first pair.
      final String first = raw.split(',').first;
      final String pair = first.split(';').first.trim();
      return pair;
    } catch (_) {
      return null;
    }
  }
}

class AuthFailure implements Exception {
  const AuthFailure(this.message);

  final String message;

  @override
  String toString() => message;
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
    : baseUrl = baseUrl ?? ApiConfig.baseUrl;

  final String baseUrl;
  final http.Client? client;

  /// Registers a new shop-owner account via POST /auth/register-shop-owner/.
  /// Registration does NOT log the user in — email verification is required
  /// before login, so this just returns the created user's basic info.
  /// Callers should show a "check your email" screen, not navigate into
  /// the authenticated app shell.
  Future<AuthUser> register(RegisterRequest request) async {
    final http.Client activeClient = client ?? http.Client();
    final Uri endpoint = _endpoint('/auth/register-shop-owner/');

    print('═══════════════════════════════════════════════════════');
    print('🔵 FLUTTER REGISTER (shop-owner)');
    print('═══════════════════════════════════════════════════════');
    print('📍 Backend URL: $baseUrl');
    print('📍 Full Endpoint: $endpoint');

    try {
      final http.Response response = await activeClient
          .post(
            endpoint,
            headers: const <String, String>{
              'Accept': 'application/json',
              'Content-Type': 'application/json',
            },
            body: jsonEncode(request.toJson()),
          )
          .timeout(const Duration(seconds: 20));

      print('✅ Response received from backend');
      print('   Status: ${response.statusCode}');
      print('   Body: ${response.body}');

      final Map<String, dynamic> body = _decodeBody(response.body);

      if (response.statusCode < 200 || response.statusCode >= 300) {
        final errorMsg = _messageFromErrorBody(body);
        print('❌ ERROR: Status ${response.statusCode}: $errorMsg');
        throw AuthFailure(errorMsg);
      }

      // Registration response is just the plain user object — no token.
      final AuthUser createdUser = AuthUser.fromJson(body);
      print('✅ Registration successful! Verification email sent.');
      print('   User: ${createdUser.email}');

      return createdUser;
    } on AuthFailure catch (e) {
      print('❌ Registration failed: ${e.message}');
      rethrow;
    } on FormatException catch (e) {
      print('❌ JSON Format Error: ${e.message}');
      throw const AuthFailure(
        'Registration failed because the server returned invalid data.',
      );
    } catch (e, stackTrace) {
      print('❌ Network/Connection Error during registration:');
      print('   Error: $e');
      print('   Type: ${e.runtimeType}');
      print('   Stack: $stackTrace');
      throw const AuthFailure(
        'Could not reach the backend. Check the API URL and try again.',
      );
    } finally {
      if (client == null) {
        activeClient.close();
      }
      print('═══════════════════════════════════════════════════════');
    }
  }

  @override
  Future<void> login(LoginRequest request) async {
    final http.Client activeClient = client ?? http.Client();
    final Uri endpoint = _endpoint('/auth/login/');

    print('═══════════════════════════════════════════════════════');
    print('🔵 FLUTTER LOGIN ATTEMPT');
    print('═══════════════════════════════════════════════════════');
    print('📍 Backend URL: $baseUrl');
    print('📍 Full Endpoint: $endpoint');
    print('👤 Username: ${request.identifier}');
    print('═══════════════════════════════════════════════════════');

    try {
      final http.Response response = await activeClient
          .post(
            endpoint,
            headers: const <String, String>{
              'Accept': 'application/json',
              'Content-Type': 'application/json',
            },
            body: jsonEncode(request.toJson()),
          )
          .timeout(const Duration(seconds: 20));

      print('✅ Response received from backend');
      print('   Status: ${response.statusCode}');
      print('   Body length: ${response.body.length} bytes');

      if (response.body.length < 500) {
        print('   Body: ${response.body}');
      } else {
        print('   Body: ${response.body.substring(0, 200)}...');
      }

      final Map<String, dynamic> body = _decodeBody(response.body);

      if (response.statusCode < 200 || response.statusCode >= 300) {
        final errorMsg = _messageFromErrorBody(body);
        print('❌ ERROR: Status ${response.statusCode}: $errorMsg');
        throw AuthFailure(errorMsg);
      }

      final String token =
          body['access']?.toString() ??
          body['token']?.toString() ??
          body['access_token']?.toString() ??
          '';
      final Object? userBody = body['user'];

      if (token.isEmpty || userBody is! Map<String, dynamic>) {
        print('❌ ERROR: Missing token or user data in response');
        throw const AuthFailure(
          'Login response was missing token or user data.',
        );
      }

      print('✅ Login successful!');
      print('   Token: ${token.substring(0, 30)}...');
      print('   User: ${userBody['email'] ?? userBody['name']}');
      print('DEBUG raw login user body: $userBody');

      // Persist any refresh cookie sent as Set-Cookie so it can be reused after app restart.
      try {
        final String? setCookie = response.headers['set-cookie'];
        if (setCookie != null && setCookie.isNotEmpty) {
          AuthSessionStore.persistCookieHeader(setCookie);
        }
      } catch (e) {
        print('Could not persist set-cookie header: $e');
      }

      AuthSessionStore.save(
        AuthSession(token: token, user: AuthUser.fromJson(userBody)),
      );
    } on AuthFailure catch (e) {
      print('❌ Authentication failed: ${e.message}');
      rethrow;
    } on FormatException catch (e) {
      print('❌ JSON Format Error: ${e.message}');
      throw const AuthFailure(
        'Login failed because the server returned invalid data.',
      );
    } catch (e, stackTrace) {
      print('❌ Network/Connection Error:');
      print('   Error: $e');
      print('   Type: ${e.runtimeType}');
      print('   Stack: $stackTrace');
      throw const AuthFailure(
        'Could not reach the backend. Check the API URL and try again.',
      );
    } finally {
      if (client == null) {
        activeClient.close();
      }
      print('═══════════════════════════════════════════════════════');
    }
  }

  /// Attempts to refresh the access token by POSTing to the backend refresh endpoint.
  /// It relies on the refresh token being sent as an httpOnly cookie by the server during login.
  /// The stored cookie header (if any) will be attached to the request.
  Future<void> refreshToken() async {
    final http.Client activeClient = client ?? http.Client();
    final Uri endpoint = _endpoint('/auth/refresh/');

    print('═══════════════════════════════════════════════════════');
    print('🔵 REFRESHING ACCESS TOKEN');
    print('📍 Full Endpoint: $endpoint');
    print('═══════════════════════════════════════════════════════');

    try {
      final String? cookie = await AuthSessionStore.getStoredCookie();
      final Map<String, String> headers = <String, String>{
        'Accept': 'application/json',
      };
      if (cookie != null && cookie.isNotEmpty) {
        headers['Cookie'] = cookie;
      }

      final http.Response response = await activeClient
          .post(endpoint, headers: headers)
          .timeout(const Duration(seconds: 20));

      final Map<String, dynamic> body = _decodeBody(response.body);

      if (response.statusCode < 200 || response.statusCode >= 300) {
        final errorMsg = _messageFromErrorBody(body);
        print('❌ REFRESH ERROR: Status ${response.statusCode}: $errorMsg');
        throw AuthFailure(errorMsg);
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

      AuthSessionStore.save(AuthSession(token: token, user: currentUser));
      print('🔁 Token refreshed and persisted');
    } on AuthFailure {
      rethrow;
    } catch (e, stackTrace) {
      print('❌ Refresh token error: $e');
      print('   Stack: $stackTrace');
      throw const AuthFailure('Could not refresh access token.');
    } finally {
      if (client == null) {
        activeClient.close();
      }
      print('═══════════════════════════════════════════════════════');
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

    final http.Client activeClient = client ?? http.Client();
    final Uri endpoint = _endpoint('/auth/user/me/');

    print('═══════════════════════════════════════════════════════');
    print('🔵 FETCH MY PROFILE');
    print('📍 Full Endpoint: $endpoint');
    print('═══════════════════════════════════════════════════════');

    try {
      final http.Response response = await activeClient
          .get(
            endpoint,
            headers: <String, String>{
              'Accept': 'application/json',
              'Authorization': 'Bearer $currentToken',
            },
          )
          .timeout(const Duration(seconds: 20));

      print('✅ Response received from backend');
      print('   Status: ${response.statusCode}');
      print('   Body: ${response.body}');

      final Map<String, dynamic> body = _decodeBody(response.body);

      if (response.statusCode < 200 || response.statusCode >= 300) {
        final errorMsg = _messageFromErrorBody(body);
        print('❌ ERROR: Status ${response.statusCode}: $errorMsg');
        throw AuthFailure(errorMsg);
      }

      final AuthUser fetched = AuthUser.fromJson(body);
      final AuthUser merged = currentUser.copyWith(
        name: fetched.name.isNotEmpty ? fetched.name : null,
        email: fetched.email.isNotEmpty ? fetched.email : null,
        phone: fetched.phone,
        isVerified: fetched.isVerified,
        // role / shopName intentionally NOT overwritten — this endpoint doesn't return them.
      );
      AuthSessionStore.updateUser(merged);
      return merged;
    } on AuthFailure {
      rethrow;
    } catch (e, stackTrace) {
      print('❌ Fetch profile error: $e');
      print('   Stack: $stackTrace');
      throw const AuthFailure('Could not load profile details.');
    } finally {
      if (client == null) {
        activeClient.close();
      }
      print('═══════════════════════════════════════════════════════');
    }
  }

  /// Partially updates the current user's profile via PATCH /auth/user/me/
  /// and merges the result into AuthSessionStore.
  Future<AuthUser> updateMyProfile(Map<String, dynamic> updates) async {
    final String? currentToken = AuthSessionStore.token;
    if (currentToken == null) {
      throw const AuthFailure('Not logged in.');
    }

    final http.Client activeClient = client ?? http.Client();
    final Uri endpoint = _endpoint('/auth/user/me/');

    print('═══════════════════════════════════════════════════════');
    print('🔵 UPDATE MY PROFILE');
    print('📍 Full Endpoint: $endpoint');
    print('📦 Payload: $updates');
    print('═══════════════════════════════════════════════════════');

    try {
      final http.Response response = await activeClient
          .patch(
            endpoint,
            headers: <String, String>{
              'Accept': 'application/json',
              'Content-Type': 'application/json',
              'Authorization': 'Bearer $currentToken',
            },
            body: jsonEncode(updates),
          )
          .timeout(const Duration(seconds: 20));

      print('✅ Response received from backend');
      print('   Status: ${response.statusCode}');
      print('   Body: ${response.body}');

      final Map<String, dynamic> body = _decodeBody(response.body);

      if (response.statusCode < 200 || response.statusCode >= 300) {
        final errorMsg = _messageFromErrorBody(body);
        print('❌ ERROR: Status ${response.statusCode}: $errorMsg');
        throw AuthFailure(errorMsg);
      }

      final AuthUser? currentUser = AuthSessionStore.user;
      final AuthUser fetched = AuthUser.fromJson(body);
      final AuthUser merged = (currentUser ?? fetched).copyWith(
        name: fetched.name.isNotEmpty ? fetched.name : null,
        email: fetched.email.isNotEmpty ? fetched.email : null,
        phone: fetched.phone,
      );
      AuthSessionStore.updateUser(merged);
      return merged;
    } on AuthFailure {
      rethrow;
    } catch (e, stackTrace) {
      print('❌ Update profile error: $e');
      print('   Stack: $stackTrace');
      throw const AuthFailure('Could not update profile.');
    } finally {
      if (client == null) {
        activeClient.close();
      }
      print('═══════════════════════════════════════════════════════');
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

    final http.Client activeClient = client ?? http.Client();
    final Uri endpoint = _endpoint('/auth/change-password/');

    print('═══════════════════════════════════════════════════════');
    print('🔵 CHANGE PASSWORD');
    print('📍 Full Endpoint: $endpoint');
    print('═══════════════════════════════════════════════════════');

    try {
      final http.Response response = await activeClient
          .post(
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
          )
          .timeout(const Duration(seconds: 20));

      print('✅ Response received from backend');
      print('   Status: ${response.statusCode}');
      print('   Body: ${response.body}');

      final Map<String, dynamic> body = _decodeBody(response.body);

      if (response.statusCode < 200 || response.statusCode >= 300) {
        final errorMsg = _messageFromErrorBody(body);
        print('❌ ERROR: Status ${response.statusCode}: $errorMsg');
        throw AuthFailure(errorMsg);
      }
    } on AuthFailure {
      rethrow;
    } catch (e, stackTrace) {
      print('❌ Change password error: $e');
      print('   Stack: $stackTrace');
      throw const AuthFailure('Could not change password.');
    } finally {
      if (client == null) {
        activeClient.close();
      }
      print('═══════════════════════════════════════════════════════');
    }
  }

  /// Logs out from all devices via POST /auth/logout-all/ and clears
  /// the local session — caller is responsible for navigating to login.
  Future<void> logoutAllDevices() async {
    final String? currentToken = AuthSessionStore.token;
    if (currentToken == null) {
      throw const AuthFailure('Not logged in.');
    }

    final http.Client activeClient = client ?? http.Client();
    final Uri endpoint = _endpoint('/auth/logout-all/');

    print('═══════════════════════════════════════════════════════');
    print('🔵 LOGOUT ALL DEVICES');
    print('📍 Full Endpoint: $endpoint');
    print('═══════════════════════════════════════════════════════');

    try {
      final http.Response response = await activeClient
          .post(
            endpoint,
            headers: <String, String>{
              'Accept': 'application/json',
              'Authorization': 'Bearer $currentToken',
            },
          )
          .timeout(const Duration(seconds: 20));

      print('✅ Response received from backend');
      print('   Status: ${response.statusCode}');
      print('   Body: ${response.body}');

      final Map<String, dynamic> body = _decodeBody(response.body);

      if (response.statusCode < 200 || response.statusCode >= 300) {
        final errorMsg = _messageFromErrorBody(body);
        print('❌ ERROR: Status ${response.statusCode}: $errorMsg');
        throw AuthFailure(errorMsg);
      }

      AuthSessionStore.clear();
    } on AuthFailure {
      rethrow;
    } catch (e, stackTrace) {
      print('❌ Logout all error: $e');
      print('   Stack: $stackTrace');
      throw const AuthFailure('Could not log out of all devices.');
    } finally {
      if (client == null) {
        activeClient.close();
      }
      print('═══════════════════════════════════════════════════════');
    }
  }

  /// Requests a new verification email via POST /auth/resend-verification/.
  Future<void> resendVerificationEmail(String email) async {
    final http.Client activeClient = client ?? http.Client();
    final Uri endpoint = _endpoint('/auth/resend-verification/');

    print('═══════════════════════════════════════════════════════');
    print('🔵 RESEND VERIFICATION EMAIL');
    print('📍 Full Endpoint: $endpoint');
    print('═══════════════════════════════════════════════════════');

    try {
      final http.Response response = await activeClient
          .post(
            endpoint,
            headers: const <String, String>{
              'Accept': 'application/json',
              'Content-Type': 'application/json',
            },
            body: jsonEncode(<String, dynamic>{'email': email}),
          )
          .timeout(const Duration(seconds: 20));

      print('✅ Response received from backend');
      print('   Status: ${response.statusCode}');
      print('   Body: ${response.body}');

      final Map<String, dynamic> body = _decodeBody(response.body);

      if (response.statusCode < 200 || response.statusCode >= 300) {
        final errorMsg = _messageFromErrorBody(body);
        print('❌ ERROR: Status ${response.statusCode}: $errorMsg');
        throw AuthFailure(errorMsg);
      }
    } on AuthFailure {
      rethrow;
    } catch (e, stackTrace) {
      print('❌ Resend verification error: $e');
      print('   Stack: $stackTrace');
      throw const AuthFailure('Could not send verification email.');
    } finally {
      if (client == null) {
        activeClient.close();
      }
      print('═══════════════════════════════════════════════════════');
    }
  }

  /// Deletes the current user's account via POST /auth/delete-account/
  /// (password-confirmed) and clears the local session on success.
  Future<void> deleteAccount({required String password}) async {
    final String? currentToken = AuthSessionStore.token;
    if (currentToken == null) {
      throw const AuthFailure('Not logged in.');
    }

    final http.Client activeClient = client ?? http.Client();
    final Uri endpoint = _endpoint('/auth/delete-account/');

    print('═══════════════════════════════════════════════════════');
    print('🔵 DELETE ACCOUNT');
    print('📍 Full Endpoint: $endpoint');
    print('═══════════════════════════════════════════════════════');

    try {
      final http.Response response = await activeClient
          .post(
            endpoint,
            headers: <String, String>{
              'Accept': 'application/json',
              'Content-Type': 'application/json',
              'Authorization': 'Bearer $currentToken',
            },
            body: jsonEncode(<String, dynamic>{'password': password}),
          )
          .timeout(const Duration(seconds: 20));

      print('✅ Response received from backend');
      print('   Status: ${response.statusCode}');
      print('   Body: ${response.body}');

      // 204 No Content has no body to decode.
      if (response.statusCode < 200 || response.statusCode >= 300) {
        final Map<String, dynamic> body = _decodeBody(response.body);
        final errorMsg = _messageFromErrorBody(body);
        print('❌ ERROR: Status ${response.statusCode}: $errorMsg');
        throw AuthFailure(errorMsg);
      }

      AuthSessionStore.clear();
    } on AuthFailure {
      rethrow;
    } catch (e, stackTrace) {
      print('❌ Delete account error: $e');
      print('   Stack: $stackTrace');
      throw const AuthFailure('Could not delete account.');
    } finally {
      if (client == null) {
        activeClient.close();
      }
      print('═══════════════════════════════════════════════════════');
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

    final Object? decoded = jsonDecode(body);
    if (decoded is Map<String, dynamic>) {
      return decoded;
    }

    throw const FormatException('Expected a JSON object.');
  }

  String _messageFromErrorBody(Map<String, dynamic> body) {
    final String? direct =
        body['message']?.toString() ??
        body['error']?.toString() ??
        body['detail']?.toString();
    if (direct != null) return direct;

    // DRF validation errors look like {"field_name": ["error message"]}
    for (final MapEntry<String, dynamic> entry in body.entries) {
      final Object? value = entry.value;
      if (value is List && value.isNotEmpty) {
        return '${entry.key}: ${value.first}';
      }
    }
    return 'Request failed. Please check your input.';
  }
}

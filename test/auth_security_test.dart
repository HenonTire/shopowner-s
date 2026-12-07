import 'dart:async';
import 'dart:async' as async;
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shop_manager/pages/add_product_page.dart';
import 'package:shop_manager/pages/login.dart';
import 'package:shop_manager/pages/onboarding/create_shop_page.dart';
import 'package:shop_manager/config/environment.dart';
import 'package:shop_manager/services/api_config.dart';
import 'package:shop_manager/services/address_repository.dart';
import 'package:shop_manager/services/app_diagnostics.dart';
import 'package:shop_manager/services/auth_service.dart';
import 'package:shop_manager/core/errors/app_exception.dart';
import 'package:shop_manager/core/errors/error_mapper.dart';
import 'package:shop_manager/core/errors/api_retry.dart';
import 'package:shop_manager/main.dart' as app;

class _MemoryAuthStorage implements AuthSecureStorage {
  final Map<String, String> values = <String, String>{};
  bool failWrites = false;
  Duration writeDelay = Duration.zero;
  Duration deleteDelay = Duration.zero;

  @override
  Future<void> write({required String key, required String value}) async {
    if (writeDelay > Duration.zero) await Future<void>.delayed(writeDelay);
    if (failWrites) throw StateError('fake storage error');
    values[key] = value;
  }

  @override
  Future<String?> read({required String key}) async => values[key];

  @override
  Future<void> delete({required String key}) async {
    if (deleteDelay > Duration.zero) {
      await Future<void>.delayed(deleteDelay);
    }
    values.remove(key);
  }
}

const AuthUser _user = AuthUser(
  id: 'user-1',
  email: 'seller@example.test',
  name: 'Shop Owner',
  shopName: 'Shop',
  role: 'SHOP_OWNER',
  phone: '555-0100',
);

String _expiredJwt() {
  String encode(Map<String, dynamic> value) =>
      base64Url.encode(utf8.encode(jsonEncode(value))).replaceAll('=', '');
  return '${encode(<String, dynamic>{'alg': 'none', 'typ': 'JWT'})}.'
      '${encode(<String, dynamic>{'exp': 1})}.signature';
}

void main() {
  late _MemoryAuthStorage storage;

  setUp(() {
    storage = _MemoryAuthStorage();
    AuthSessionStore.useStorageForTesting(storage);
    AppDiagnostics.testSink = null;
  });

  tearDown(() {
    AppDiagnostics.testSink = null;
    AuthSessionStore.resetStorageForTesting();
  });

  testWidgets('product form draft restores user input without secrets', (
    WidgetTester tester,
  ) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    Widget productForm() =>
        const ProviderScope(child: MaterialApp(home: AddProductPage()));

    await tester.pumpWidget(productForm());
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).first, 'Desk lamp');
    await tester.pump(const Duration(milliseconds: 450));
    await tester.pumpAndSettle();

    SharedPreferences preferences = await SharedPreferences.getInstance();
    final String? saved = preferences.getString('product_form_draft_new');
    expect(saved, contains('Desk lamp'));
    expect(saved, isNot(contains('password')));
    expect(saved, isNot(contains('token')));

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    await tester.pumpWidget(productForm());
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<TextFormField>(find.byType(TextFormField).first)
          .controller!
          .text,
      'Desk lamp',
    );

    await tester.ensureVisible(find.text('Discard saved draft'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Discard saved draft'));
    await tester.pumpAndSettle();
    preferences = await SharedPreferences.getInstance();
    expect(preferences.getString('product_form_draft_new'), isNull);
  });

  testWidgets('shop creation draft survives rebuild and is discardable', (
    WidgetTester tester,
  ) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    const Widget shopForm = MaterialApp(home: CreateShopPage());

    await tester.pumpWidget(shopForm);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).first, 'Blue Market');
    await tester.pump(const Duration(milliseconds: 450));
    await tester.pumpAndSettle();

    SharedPreferences preferences = await SharedPreferences.getInstance();
    final String? saved = preferences.getString('shop_create_form_draft_v1');
    expect(saved, contains('Blue Market'));
    expect(saved, isNot(contains('password')));
    expect(saved, isNot(contains('token')));

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    await tester.pumpWidget(shopForm);
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<TextFormField>(find.byType(TextFormField).first)
          .controller!
          .text,
      'Blue Market',
    );

    await tester.ensureVisible(find.text('Discard saved draft'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Discard saved draft'));
    await tester.pumpAndSettle();
    preferences = await SharedPreferences.getInstance();
    expect(preferences.getString('shop_create_form_draft_v1'), isNull);
  });

  test(
    'API URL validation allows development HTTP and requires release HTTPS',
    () {
      expect(
        ApiConfig.validateBaseUrl(
          'http://localhost:8000',
          releaseBuild: false,
          appEnvironment: 'development',
        ),
        'http://localhost:8000',
      );
      expect(
        ApiConfig.validateBaseUrl(
          'http://shop-tunnel.ngrok-free.app',
          releaseBuild: false,
          appEnvironment: 'development',
        ),
        'http://shop-tunnel.ngrok-free.app',
      );
      expect(
        () => ApiConfig.validateBaseUrl(
          'http://api.example.test',
          releaseBuild: false,
          appEnvironment: 'development',
        ),
        throwsA(isA<ApiConfigurationException>()),
      );
      expect(
        () => ApiConfig.validateBaseUrl(
          'http://example.test',
          releaseBuild: true,
          appEnvironment: 'production',
        ),
        throwsA(isA<ApiConfigurationException>()),
      );
      expect(
        ApiConfig.validateBaseUrl(
          'https://api.example.test',
          releaseBuild: true,
          appEnvironment: 'production',
        ),
        'https://api.example.test',
      );
      expect(
        ApiConfig.validateBaseUrl(
          'https://api.example.test/v1/',
          releaseBuild: true,
          appEnvironment: 'production',
        ),
        'https://api.example.test/v1',
      );
      expect(
        () => ApiConfig.validateBaseUrl(
          'http://localhost:8000',
          releaseBuild: false,
          appEnvironment: 'production',
        ),
        throwsA(isA<ApiConfigurationException>()),
      );
    },
  );

  test(
    'missing release API URL fails, while development defaults to localhost',
    () {
      expect(
        () => Environment.resolveBackendUrl(
          configuredUrl: '',
          releaseBuild: true,
        ),
        throwsA(isA<ApiConfigurationException>()),
      );
      expect(
        Environment.resolveBackendUrl(configuredUrl: '', releaseBuild: false),
        Environment.devBackendUrl,
      );
    },
  );

  test('error mapper exposes safe status and field messages', () {
    final AppException unauthorized = ErrorMapper.fromHttpResponse(
      http.Response('{"detail":"token leaked"}', 401),
    );
    expect(unauthorized, isA<UnauthorizedException>());
    expect(unauthorized.recovery, RecoveryAction.signInAgain);
    expect(unauthorized.userMessage, isNot(contains('token')));

    final AppException forbidden = ErrorMapper.fromHttpResponse(
      http.Response('{"detail":"admin only"}', 403),
    );
    expect(forbidden, isA<ForbiddenException>());
    expect(forbidden.recovery, RecoveryAction.none);

    final AppException validation = ErrorMapper.fromHttpResponse(
      http.Response(
        '{"email":["This field may not be blank."],'
        '"password":["too nested ${'x' * 300}"]}',
        422,
        headers: const <String, String>{'content-type': 'application/json'},
      ),
    );
    expect(validation, isA<ValidationException>());
    expect(validation.fieldErrors['email'], 'Enter an email address.');
    expect(validation.recovery, RecoveryAction.editInput);

    for (final int status in const <int>[500, 502, 503, 504]) {
      final AppException server = ErrorMapper.fromHttpResponse(
        http.Response('{"detail":"database password=secret"}', status),
      );
      expect(server, isA<ServerException>());
      expect(server.userMessage, isNot(contains('database')));
      expect(server.userMessage, isNot(contains('secret')));
    }

    final AppException rateLimit = ErrorMapper.fromHttpResponse(
      http.Response(
        '{}',
        429,
        headers: const <String, String>{'retry-after': '12'},
      ),
    );
    expect(rateLimit, isA<RateLimitException>());
    expect(rateLimit.retryAfter, const Duration(seconds: 12));
  });

  test('duplicate email is mapped to a field error', () {
    for (final http.Response response in <http.Response>[
      http.Response(
        '{"email":["A user with this email already exists."]}',
        400,
      ),
      http.Response(
        '{"detail":"An account with this email already exists."}',
        409,
      ),
    ]) {
      final AppException error = ErrorMapper.fromHttpResponse(response);
      expect(error, isA<ValidationException>());
      expect(
        error.fieldErrors['email'],
        'An account with this email already exists.',
      );
    }
  });

  test('mapped errors redact account numbers and verification codes', () {
    final AppException error = ErrorMapper.fromHttpResponse(
      http.Response(
        '{"account_number":["Account number 123456789012 is invalid."],'
        '"verification_code":["Invalid verification_code=482913."]}',
        400,
      ),
    );

    expect(
      error.fieldErrors['account_number'],
      isNot(contains('123456789012')),
    );
    expect(error.fieldErrors['verification_code'], isNot(contains('482913')));
  });

  test('validation messages never expose backend text', () {
    final AppException error = ErrorMapper.fromHttpResponse(
      http.Response(
        '{"detail":"Internal serializer at https://host.test/path?token=abc",'
        '"custom_field":["Unexpected database failure: password=hunter2"]}',
        422,
      ),
    );
    expect(error.userMessage, isNot(contains('serializer')));
    expect(error.userMessage, isNot(contains('https://')));
    expect(error.fieldErrors.values.join(' '), isNot(contains('database')));
    expect(error.fieldErrors.values.join(' '), isNot(contains('hunter2')));
  });

  test('common DRF validation responses retain useful safe field copy', () {
    final List<({String body, String key, String message})> cases =
        <({String body, String key, String message})>[
          (
            body: '{"email":["A user with this email already exists."]}',
            key: 'email',
            message: 'An account with this email already exists.',
          ),
          (
            body: '{"password":["This password is too common."]}',
            key: 'password',
            message: 'Choose a longer password that is harder to guess.',
          ),
          (
            body: '{"password":["This password is too short."]}',
            key: 'password',
            message: 'Choose a longer password that is harder to guess.',
          ),
          (
            body: '{"phone_number":["Enter a valid phone number."]}',
            key: 'phone_number',
            message: 'Enter a valid phone number.',
          ),
          (
            body: '{"full_address":["This field may not be blank."]}',
            key: 'full_address',
            message: 'Enter an address.',
          ),
          (
            body: '{"name":["A shop with this name already exists."]}',
            key: 'name',
            message: 'That shop name is already in use. Choose another name.',
          ),
          (
            body: '{"domain":["This domain is already taken."]}',
            key: 'domain',
            message: 'That domain is already in use. Choose another domain.',
          ),
          (
            body: '{"domain":["Enter a valid domain."]}',
            key: 'domain',
            message: 'Enter a valid domain name.',
          ),
        ];
    for (final testCase in cases) {
      final AppException mapped = ErrorMapper.fromHttpResponse(
        http.Response(testCase.body, 422),
      );
      expect(mapped.fieldErrors[testCase.key], testCase.message);
    }
  });

  test(
    'unknown mutation outcome is limited to connection and timeout errors',
    () {
      expect(isUnknownMutationOutcome(const NoConnectionException()), isTrue);
      expect(isUnknownMutationOutcome(const TimeoutException()), isTrue);
      expect(isUnknownMutationOutcome(const ServerException()), isFalse);
      expect(isUnknownMutationOutcome(const ValidationException()), isFalse);
    },
  );

  testWidgets('login can open with a duplicate email prefilled', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: LoginPage(
          authService: MockAuthService(),
          initialIdentifier: 'taken@example.com',
        ),
      ),
    );

    final TextFormField field = tester.widget<TextFormField>(
      find.byType(TextFormField).first,
    );
    expect(field.controller?.text, 'taken@example.com');
  });

  test(
    'shared HTTP client retries transient GETs but never mutations',
    () async {
      int getAttempts = 0;
      final ApiHttpClient getClient = ApiHttpClient(
        MockClient((http.Request request) async {
          getAttempts++;
          if (getAttempts < 3) return http.Response('retry', 503);
          return http.Response('ok', 200);
        }),
      );
      final http.Response getResponse = await getClient.get(
        Uri.parse('https://api.example.test/items/'),
      );
      expect(getResponse.statusCode, 200);
      expect(getAttempts, 3);
      getClient.close();

      int postAttempts = 0;
      final ApiHttpClient postClient = ApiHttpClient(
        MockClient((http.Request request) async {
          postAttempts++;
          return http.Response('unavailable', 503);
        }),
      );
      final http.Response postResponse = await postClient.post(
        Uri.parse('https://api.example.test/items/'),
      );
      expect(postResponse.statusCode, 503);
      expect(postAttempts, 1);
      postClient.close();
    },
  );

  test(
    'GET retries stop at the bound and bad repository responses are typed',
    () async {
      int attempts = 0;
      final ApiHttpClient retryClient = ApiHttpClient(
        MockClient((http.Request request) async {
          attempts++;
          return http.Response('unavailable', 503);
        }),
      );
      final http.Response response = await retryClient.get(
        Uri.parse('https://api.example.test/items/'),
      );
      expect(response.statusCode, 503);
      expect(attempts, 3);
      retryClient.close();

      final AddressRepository validationRepository = AddressRepository(
        baseUrl: 'https://api.example.test',
        client: MockClient(
          (_) async => http.Response(
            '{"full_address":["This field may not be blank."]}',
            422,
          ),
        ),
      );
      await expectLater(
        validationRepository.fetchMyAddresses(),
        throwsA(
          isA<ValidationException>().having(
            (ValidationException error) => error.fieldErrors['full_address'],
            'full_address field message',
            'Enter an address.',
          ),
        ),
      );

      final AddressRepository malformedRepository = AddressRepository(
        baseUrl: 'https://api.example.test',
        client: MockClient((_) async => http.Response('{', 200)),
      );
      await expectLater(
        malformedRepository.fetchMyAddresses(),
        throwsA(isA<UnexpectedResponseException>()),
      );
    },
  );

  test('GET retries transient connection failures', () async {
    int attempts = 0;
    final ApiHttpClient client = ApiHttpClient(
      MockClient((http.Request request) async {
        attempts++;
        if (attempts < 3) {
          throw http.ClientException('connection dropped');
        }
        return http.Response('ok', 200);
      }),
    );

    final http.Response response = await client.get(
      Uri.parse('https://api.example.test/items/'),
    );
    expect(response.statusCode, 200);
    expect(attempts, 3);
    client.close();
  });

  test('GET honors a zero Retry-After for 429', () async {
    int attempts = 0;
    final ApiHttpClient client = ApiHttpClient(
      MockClient((_) async {
        attempts++;
        return attempts == 1
            ? http.Response('busy', 429, headers: const {'retry-after': '0'})
            : http.Response('ok', 200);
      }),
    );
    final http.Response response = await client.get(
      Uri.parse('https://api.example.test/items/'),
    );
    expect(response.statusCode, 200);
    expect(attempts, 2);
    client.close();
  });

  test('request timeout is mapped without waiting 20 seconds', () async {
    final ApiHttpClient client = ApiHttpClient(
      MockClient((_) => Completer<http.Response>().future),
      requestTimeout: const Duration(milliseconds: 1),
    );
    await expectLater(
      client.post(Uri.parse('https://api.example.test/items/')),
      throwsA(
        isA<AppException>().having(
          (AppException error) => error.code,
          'error code',
          'TIMEOUT',
        ),
      ),
    );
    client.close();
  });

  test('mock earnings can be opted into only outside release builds', () {
    expect(
      Environment.shouldUseMockEarnings(requested: true, releaseBuild: true),
      isFalse,
    );
    expect(
      Environment.shouldUseMockEarnings(requested: true, releaseBuild: false),
      isTrue,
    );
    expect(
      Environment.shouldUseMockEarnings(requested: false, releaseBuild: false),
      isFalse,
    );
  });

  test(
    'Flutter source has no print calls or direct sensitive logging',
    () async {
      final Directory libDirectory = Directory('lib');
      final List<File> dartFiles = await libDirectory
          .list(recursive: true)
          .where((FileSystemEntity entity) => entity.path.endsWith('.dart'))
          .cast<File>()
          .toList();
      final RegExp sensitiveLog = RegExp(
        r'(?:debugPrint|developer\.log|(?<!\.)\blog)\s*\([^)]*'
        r'\b(?:token|authorization|password|response\.body|cookie)\b',
        caseSensitive: false,
      );

      for (final File file in dartFiles) {
        final String source = await file.readAsString();
        expect(source, isNot(contains('print(')), reason: file.path);
        expect(sensitiveLog.hasMatch(source), isFalse, reason: file.path);
      }
    },
  );

  test(
    'successful login persists credentials before completing and logs no secrets',
    () async {
      const String token = 'sensitive-access-token';
      const String password = 'sensitive-password';
      const String email = 'seller@example.test';
      final List<String> diagnostics = <String>[];
      AppDiagnostics.testSink = diagnostics.add;
      final BackendAuthService service = BackendAuthService(
        baseUrl: 'https://api.example.test',
        client: MockClient((http.Request request) async {
          expect(request.url.path, '/auth/login/');
          expect(jsonDecode(request.body)['password'], password);
          return http.Response(
            jsonEncode(<String, dynamic>{
              'access': token,
              'user': <String, dynamic>{
                'id': 'user-1',
                'email': email,
                'name': 'Shop Owner',
                'role': 'SHOP_OWNER',
              },
            }),
            200,
            headers: <String, String>{
              'content-type': 'application/json',
              'set-cookie': 'refresh=secret-refresh; HttpOnly; Path=/',
            },
          );
        }),
      );

      await service.login(
        const LoginRequest(identifier: email, password: password),
      );

      expect(AuthSessionStore.token, token);
      expect(storage.values['auth_token'], token);
      expect(storage.values['auth_user'], contains(email));
      expect(storage.values['auth_cookie'], contains('secret-refresh'));
      expect(diagnostics, hasLength(1));
      expect(diagnostics.single, contains('HTTP 200'));
      expect(diagnostics.join(' '), isNot(contains(token)));
      expect(diagnostics.join(' '), isNot(contains(password)));
      expect(diagnostics.join(' '), isNot(contains(email)));
    },
  );

  test('failed login does not create an authenticated session', () async {
    final BackendAuthService service = BackendAuthService(
      baseUrl: 'https://api.example.test',
      client: MockClient(
        (_) async => http.Response('{"detail":"Invalid"}', 401),
      ),
    );

    await expectLater(
      service.login(const LoginRequest(identifier: 'bad', password: 'bad')),
      throwsA(isA<AppException>()),
    );
    expect(AuthSessionStore.current, isNull);
    expect(storage.values, isEmpty);
  });

  test(
    'server error content is not exposed as an authentication message',
    () async {
      final BackendAuthService service = BackendAuthService(
        baseUrl: 'https://api.example.test',
        client: MockClient(
          (_) async =>
              http.Response('{"detail":"password leaked: secret-value"}', 401),
        ),
      );

      try {
        await service.login(
          const LoginRequest(identifier: 'bad', password: 'secret-value'),
        );
        fail('Expected login to fail.');
      } on AppException catch (error) {
        expect(error.userMessage, isNot(contains('secret-value')));
        expect(error.userMessage, isNot(contains('password leaked')));
      }
      expect(AuthSessionStore.current, isNull);
    },
  );

  test(
    'session persistence failure prevents login and clears partial data',
    () async {
      storage.failWrites = true;
      final BackendAuthService service = BackendAuthService(
        baseUrl: 'https://api.example.test',
        client: MockClient(
          (_) async => http.Response(
            jsonEncode(<String, dynamic>{
              'access': 'token',
              'user': <String, dynamic>{'id': '1'},
            }),
            200,
            headers: <String, String>{'set-cookie': 'refresh=secret; Path=/'},
          ),
        ),
      );

      await expectLater(
        service.login(const LoginRequest(identifier: 'a', password: 'b')),
        throwsA(isA<AppException>()),
      );
      expect(AuthSessionStore.current, isNull);
      expect(storage.values, isEmpty);
    },
  );

  test(
    'restores a complete saved session and rejects incomplete storage',
    () async {
      storage.values['auth_token'] = 'restored-token';
      storage.values['auth_user'] = jsonEncode(<String, dynamic>{
        'id': _user.id,
        'email': _user.email,
        'name': _user.name,
        'shop_name': _user.shopName,
        'role': _user.role,
        'phone_number': _user.phone,
      });
      await AuthSessionStore.restore();
      expect(AuthSessionStore.token, 'restored-token');
      expect(AuthSessionStore.user?.email, _user.email);

      AuthSessionStore.useStorageForTesting(storage);
      storage.values.remove('auth_user');
      await AuthSessionStore.restore();
      expect(AuthSessionStore.current, isNull);
      expect(storage.values, isEmpty);
    },
  );

  test('updateUser waits for secure storage before updating memory', () async {
    await AuthSessionStore.save(
      const AuthSession(token: 'old-token', user: _user),
    );
    storage.writeDelay = const Duration(milliseconds: 20);
    const AuthUser updated = AuthUser(
      id: 'user-1',
      email: 'new@example.test',
      name: 'Updated',
      shopName: 'Shop',
      role: 'SHOP_OWNER',
      phone: null,
    );

    final Future<void> update = AuthSessionStore.updateUser(updated);
    expect(AuthSessionStore.user?.email, _user.email);
    await update;
    expect(AuthSessionStore.user?.email, updated.email);
    expect(storage.values['auth_user'], contains(updated.email));
  });

  test(
    'save does not expose a session until every secure write finishes',
    () async {
      storage.writeDelay = const Duration(milliseconds: 20);
      final Future<void> saving = AuthSessionStore.save(
        const AuthSession(token: 'opaque-token', user: _user),
      );

      expect(AuthSessionStore.current, isNull);
      await saving;
      expect(AuthSessionStore.current?.token, 'opaque-token');
      expect(storage.values['auth_user'], contains(_user.email));
    },
  );

  test('clear removes memory and all persisted session values', () async {
    await AuthSessionStore.save(const AuthSession(token: 'token', user: _user));
    await AuthSessionStore.persistCookieHeader('refresh=secret; Path=/');
    storage.deleteDelay = const Duration(milliseconds: 20);
    final Future<void> clearing = AuthSessionStore.clear();
    expect(AuthSessionStore.current, isNull);
    await AuthSessionStore.clear();
    await clearing;
    expect(AuthSessionStore.current, isNull);
    expect(storage.values, isEmpty);
  });

  test(
    'refresh cookie is captured from Set-Cookie and sent on refresh',
    () async {
      final BackendAuthService service = BackendAuthService(
        baseUrl: 'https://api.example.test',
        client: MockClient((http.Request request) async {
          if (request.url.path == '/auth/login/') {
            return http.Response(
              jsonEncode(<String, dynamic>{
                'access': 'login-access',
                'user': <String, dynamic>{
                  'id': _user.id,
                  'email': _user.email,
                  'name': _user.name,
                },
              }),
              200,
              headers: <String, String>{
                'set-cookie': 'refresh=header-credential; HttpOnly; Path=/',
              },
            );
          }

          expect(request.url.path, '/auth/refresh/');
          expect(request.headers['cookie'], 'refresh=header-credential');
          return http.Response('{"access":"refreshed-access"}', 200);
        }),
      );

      await service.login(
        const LoginRequest(identifier: 'seller@example.test', password: 'pass'),
      );
      expect(storage.values['auth_cookie'], contains('header-credential'));
      await service.refreshToken();
      expect(AuthSessionStore.token, 'refreshed-access');
    },
  );

  test(
    'invalid refresh clears the expired session and refresh cookie',
    () async {
      await AuthSessionStore.save(
        AuthSession(token: _expiredJwt(), user: _user),
      );
      expect(AuthSessionStore.isExpired, isTrue);
      await AuthSessionStore.persistCookieHeader('refresh=secret; Path=/');
      final BackendAuthService service = BackendAuthService(
        baseUrl: 'https://api.example.test',
        client: MockClient(
          (_) async => http.Response('{"detail":"expired"}', 401),
        ),
      );

      await expectLater(service.refreshToken(), throwsA(isA<AppException>()));
      expect(AuthSessionStore.current, isNull);
      expect(storage.values, isEmpty);
    },
  );

  test(
    'recognized invalid-token refresh response clears the saved session',
    () async {
      await AuthSessionStore.save(
        AuthSession(token: _expiredJwt(), user: _user),
      );
      await AuthSessionStore.persistCookieHeader('refresh=private; Path=/');
      final BackendAuthService service = BackendAuthService(
        baseUrl: 'https://api.example.test',
        client: MockClient(
          (_) async => http.Response(
            '{"detail":"Token is invalid or expired","code":"token_not_valid"}',
            400,
          ),
        ),
      );
      await expectLater(
        service.refreshToken(),
        throwsA(isA<UnauthorizedException>()),
      );
      expect(AuthSessionStore.current, isNull);
      expect(storage.values, isEmpty);
    },
  );

  test('temporary refresh failures preserve every saved credential', () async {
    final List<http.Client Function()> clients = <http.Client Function()>[
      () => MockClient((_) async => throw http.ClientException('offline')),
      () => MockClient((_) async => throw async.TimeoutException('timeout')),
      () => MockClient((_) async => http.Response('{}', 503)),
      () => MockClient((_) async => http.Response('{}', 429)),
    ];

    for (final http.Client Function() createClient in clients) {
      await AuthSessionStore.save(
        AuthSession(token: _expiredJwt(), user: _user),
      );
      await AuthSessionStore.persistCookieHeader('refresh=private; Path=/');
      final Map<String, String> before = Map<String, String>.of(storage.values);
      final BackendAuthService service = BackendAuthService(
        baseUrl: 'https://api.example.test',
        client: createClient(),
      );
      await expectLater(service.refreshToken(), throwsA(isA<AppException>()));
      expect(AuthSessionStore.current, isNotNull);
      expect(storage.values, before);
    }
  });

  test(
    'a retry after temporary startup failure refreshes the saved session',
    () async {
      await AuthSessionStore.save(
        AuthSession(token: _expiredJwt(), user: _user),
      );
      await AuthSessionStore.persistCookieHeader('refresh=private; Path=/');
      int attempts = 0;
      final BackendAuthService service = BackendAuthService(
        baseUrl: 'https://api.example.test',
        client: MockClient((_) async {
          attempts++;
          if (attempts == 1) throw http.ClientException('offline');
          return http.Response('{"access":"fresh-access"}', 200);
        }),
      );
      await expectLater(service.refreshToken(), throwsA(isA<AppException>()));
      expect(storage.values['auth_cookie'], contains('refresh=private'));
      await service.refreshToken();
      expect(AuthSessionStore.token, 'fresh-access');
      expect(storage.values['auth_cookie'], contains('refresh=private'));
    },
  );

  testWidgets('temporary startup failure shows retry without exposing app', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      app.MainApp(
        startupError: const NoConnectionException(),
        hasShopChecker: () async => true,
        authenticatedHomeBuilder: (_) => const Text('Authenticated home'),
      ),
    );
    expect(find.text('Can’t reach Shikela'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
    expect(find.text('Authenticated home'), findsNothing);
  });

  testWidgets(
    'Retry restores a saved session and continues to signed-in home',
    (WidgetTester tester) async {
      await tester.pumpWidget(
        app.MainApp(
          startupError: const NoConnectionException(),
          startupRetryOverride: () async => true,
          hasShopChecker: () async => true,
          authenticatedHomeBuilder: (_) => const Text('Authenticated home'),
        ),
      );
      await tester.tap(find.text('Retry'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Authenticated home'), findsOneWidget);
    },
  );

  testWidgets('successful startup routes through the shop access gate', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      app.MainApp(
        goHome: true,
        hasShopChecker: () async => true,
        authenticatedHomeBuilder: (_) => const Text('Authenticated home'),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Authenticated home'), findsOneWidget);
  });

  testWidgets('expired startup state asks the user to log in again', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(app.MainApp(sessionExpired: true));
    expect(
      find.text('Your session expired. Please log in again.'),
      findsOneWidget,
    );
  });

  test('simultaneous refresh calls share one backend request', () async {
    await AuthSessionStore.save(
      const AuthSession(token: 'old-token', user: _user),
    );
    int requestCount = 0;
    final Completer<void> responseGate = Completer<void>();
    final BackendAuthService service = BackendAuthService(
      baseUrl: 'https://api.example.test',
      client: MockClient((_) async {
        requestCount++;
        await responseGate.future;
        return http.Response('{"access":"fresh-token"}', 200);
      }),
    );

    final Future<void> first = service.refreshToken();
    final Future<void> second = service.refreshToken();
    await Future<void>.delayed(Duration.zero);
    responseGate.complete();
    await Future.wait(<Future<void>>[first, second]);

    expect(requestCount, 1);
    expect(AuthSessionStore.token, 'fresh-token');
    expect(storage.values['auth_token'], 'fresh-token');
  });

  test(
    'logout-all clears local credentials even when backend logout fails',
    () async {
      await AuthSessionStore.save(
        const AuthSession(token: 'token', user: _user),
      );
      await AuthSessionStore.persistCookieHeader('refresh=secret; Path=/');
      int requestCount = 0;
      final Completer<void> responseGate = Completer<void>();
      final BackendAuthService service = BackendAuthService(
        baseUrl: 'https://api.example.test',
        client: MockClient((_) async {
          requestCount++;
          await responseGate.future;
          return http.Response('{"detail":"failed"}', 500);
        }),
      );

      final Future<void> first = service.logoutAllDevices();
      final Future<void> second = service.logoutAllDevices();
      await Future<void>.delayed(Duration.zero);
      responseGate.complete();
      await expectLater(
        Future.wait(<Future<void>>[first, second]),
        throwsA(isA<AppException>()),
      );
      expect(requestCount, 1);
      expect(AuthSessionStore.current, isNull);
      expect(storage.values, isEmpty);
    },
  );
}

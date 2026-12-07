import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shop_manager/core/errors/app_exception.dart';
import 'package:shop_manager/pages/login.dart';
import 'package:shop_manager/services/auth_service.dart';

class _LoginFailureService implements AuthService {
  _LoginFailureService(this.failure);

  final AppException failure;

  @override
  Future<void> login(LoginRequest request) async => throw failure;
}

void main() {
  testWidgets('wrong credentials explain the password field and retain input', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: LoginPage(
          authService: const MockAuthService(),
          initialIdentifier: 'seller@example.test',
        ),
      ),
    );
    await tester.enterText(find.byType(TextFormField).last, 'wrong-password');
    await tester.tap(find.text('Log in'));
    await tester.pumpAndSettle();

    expect(find.text('Check your password and try again.'), findsOneWidget);
    expect(find.text('Invalid credentials. Try demo@shikela.com'), findsOneWidget);
    expect(
      tester.widgetList<TextFormField>(find.byType(TextFormField)).first
          .controller?.text,
      'seller@example.test',
    );
    expect(
      tester.widgetList<TextFormField>(find.byType(TextFormField)).last
          .controller?.text,
      'wrong-password',
    );
  });

  testWidgets('throttled login shows the known wait time', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: LoginPage(
          authService: _LoginFailureService(
            const RateLimitException(retryAfter: Duration(seconds: 12)),
          ),
        ),
      ),
    );
    await tester.enterText(find.byType(TextFormField).first, 'seller@example.test');
    await tester.enterText(find.byType(TextFormField).last, 'secret-not-logged');
    await tester.tap(find.text('Log in'));
    await tester.pumpAndSettle();

    expect(
      find.text('Too many requests. Wait before trying again. Try again in 12 seconds.'),
      findsOneWidget,
    );
    final Iterable<String> visibleText = tester
        .widgetList<Text>(find.byType(Text))
        .map((Text widget) => widget.data ?? '');
    expect(visibleText.join(' '), isNot(contains('secret-not-logged')));
  });

  testWidgets('unverified account error is attached to the email field', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: LoginPage(
          authService: _LoginFailureService(
            const ValidationException(
              message: 'Verify your email before logging in. Check your inbox.',
              fieldErrors: <String, String>{
                'identifier': 'This account’s email needs verification.',
              },
            ),
          ),
        ),
      ),
    );
    await tester.enterText(find.byType(TextFormField).first, 'seller@example.test');
    await tester.enterText(find.byType(TextFormField).last, 'password-value');
    await tester.tap(find.text('Log in'));
    await tester.pumpAndSettle();

    expect(
      find.text('This account’s email needs verification.'),
      findsOneWidget,
    );
    final Iterable<String> visibleText = tester
        .widgetList<Text>(find.byType(Text))
        .map((Text widget) => widget.data ?? '');
    expect(visibleText.join(' '), isNot(contains('password-value')));
  });
}

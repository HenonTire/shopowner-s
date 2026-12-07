import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shop_manager/core/errors/app_exception.dart';
import 'package:shop_manager/pages/login.dart';
import 'package:shop_manager/pages/onboarding/signup_flow_page.dart';
import 'package:shop_manager/services/auth_service.dart';

Future<AuthUser> _registerWithDuplicate(RegisterRequest request) async {
  throw const ValidationException(
    fieldErrors: <String, String>{
      'email': 'An account with this email already exists.',
    },
  );
}

void main() {
  testWidgets('registration validates email and phone next to their fields', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: SignupFlowPage()));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextFormField).at(0), 'A Seller');
    await tester.enterText(find.byType(TextFormField).at(1), 'invalid-email');
    await tester.enterText(find.byType(TextFormField).at(2), 'not-a-phone');
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();

    expect(find.text('Enter a valid email address'), findsOneWidget);
    expect(find.text('Enter a valid phone number.'), findsOneWidget);
    expect(
      tester.widgetList<TextFormField>(find.byType(TextFormField)).first
          .controller?.text,
      'A Seller',
    );
  });

  testWidgets('weak password and Back preserve entered registration values', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: SignupFlowPage()));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextFormField).at(0), 'A Seller');
    await tester.enterText(
      find.byType(TextFormField).at(1),
      'seller@example.test',
    );
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).at(0), 'weak');
    await tester.enterText(find.byType(TextFormField).at(1), 'weak');
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();

    expect(find.text('At least 8 characters'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField).at(0), 'StrongPass9');
    await tester.enterText(find.byType(TextFormField).at(1), 'StrongPass9');
    await tester.tap(find.text('Back'));
    await tester.pumpAndSettle();

    expect(
      tester.widgetList<TextFormField>(find.byType(TextFormField)).first
          .controller?.text,
      'A Seller',
    );
    expect(
      tester.widgetList<TextFormField>(find.byType(TextFormField)).toList()[1]
          .controller?.text,
      'seller@example.test',
    );
  });

  testWidgets('duplicate email actions work and editing clears its field error', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(home: SignupFlowPage(register: _registerWithDuplicate)),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextFormField).at(0), 'A Seller');
    await tester.enterText(
      find.byType(TextFormField).at(1),
      'taken@example.test',
    );
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).at(0), 'StrongPass9');
    await tester.enterText(find.byType(TextFormField).at(1), 'StrongPass9');
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Create account'));
    await tester.pumpAndSettle();

    expect(find.text('An account with this email already exists.'), findsOneWidget);
    await tester.tap(find.text('Log in'));
    await tester.pumpAndSettle();
    expect(find.byType(LoginPage), findsOneWidget);
    expect(
      tester
          .widgetList<TextFormField>(find.byType(TextFormField))
          .first
          .controller
          ?.text,
      'taken@example.test',
    );

    Navigator.of(tester.element(find.byType(LoginPage))).pop();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Use a different email'));
    await tester.pumpAndSettle();
    final TextFormField emailField = tester
        .widgetList<TextFormField>(find.byType(TextFormField))
        .toList()[1];
    expect(emailField.controller?.text, 'taken@example.test');
    expect(
      emailField.controller?.selection,
      const TextSelection(baseOffset: 0, extentOffset: 18),
    );

    await tester.enterText(
      find.byType(TextFormField).at(1),
      'new@example.test',
    );
    await tester.pumpAndSettle();
    expect(find.text('An account with this email already exists.'), findsNothing);
  });
}

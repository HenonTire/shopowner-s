import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shop_manager/core/errors/app_exception.dart';
import 'package:shop_manager/pages/profile/profile_edit_cards.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  testWidgets(
    'personal profile field errors stay beside fields and keep input',
    (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: PersonalInfoEditCard(
              initialName: 'Shop Owner',
              initialEmail: 'owner@example.test',
              initialPhone: '0911000000',
              initialUsername: '@owner',
              onSave:
                  ({
                    required name,
                    required email,
                    required phone,
                    required username,
                  }) async {
                    throw const ValidationException(
                      fieldErrors: <String, String>{
                        'email': 'This email is already in use.',
                      },
                    );
                  },
            ),
          ),
        ),
      );
      await tester.tap(find.text('Save changes'));
      await tester.pump();
      await tester.pump();
      expect(find.text('This email is already in use.'), findsOneWidget);
      final TextFormField email = tester.widget<TextFormField>(
        find.widgetWithText(TextFormField, 'Email address'),
      );
      expect(email.controller?.text, 'owner@example.test');
      final EditableText emailEditor = tester
          .widgetList<EditableText>(find.byType(EditableText))
          .firstWhere(
            (EditableText field) =>
                identical(field.controller, email.controller),
          );
      expect(emailEditor.focusNode.hasFocus, isTrue);
    },
  );

  testWidgets(
    'address draft restores, can be discarded, and stores no secrets',
    (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        'profile_address_edit_draft_v1': jsonEncode(<String, String>{
          'shipping': 'Restored shipping street',
          'billing': 'Restored billing street',
        }),
      });
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AddressEditCard(
              initialShipping: 'Saved shipping',
              initialBilling: 'Saved billing',
              onSave: ({required shipping, required billing}) async {
                throw const NoConnectionException();
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Restored shipping street'), findsOneWidget);
      expect(find.text('Restored billing street'), findsOneWidget);
      await tester.tap(find.text('Save changes'));
      await tester.pump();
      await tester.pump();
      expect(find.text('Restored shipping street'), findsOneWidget);
      expect(find.text('Restored billing street'), findsOneWidget);
      await tester.tap(find.text('Discard saved address draft'));
      await tester.pumpAndSettle();
      expect(find.text('Saved shipping'), findsOneWidget);
      expect(find.text('Saved billing'), findsOneWidget);
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      expect(prefs.containsKey('profile_address_edit_draft_v1'), isFalse);
      expect(prefs.getKeys().join(' '), isNot(contains('password')));
      expect(prefs.getKeys().join(' '), isNot(contains('account')));
    },
  );
}

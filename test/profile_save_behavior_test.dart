import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:idireksyon_frontend/core/auth/auth_service.dart';
import 'package:idireksyon_frontend/features/profile/account_details_screen.dart';
import 'package:idireksyon_frontend/features/profile/password_security_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late AuthService original;
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    original = AuthService.instance;
  });
  tearDown(() => AuthService.instance = original);

  testWidgets(
    'account save disables duplicates, shows saved, and resets on edits',
    (tester) async {
      final response = Completer<http.Response>();
      var saves = 0;
      AuthService.instance =
          AuthService(
              client: MockClient((request) async {
                if (request.url.path.endsWith('/barangays')) {
                  return http.Response('{"data":[]}', 200);
                }
                saves++;
                return response.future;
              }),
            )
            ..token = 'test'
            ..user = {'name': 'Alex', 'email': 'alex@example.com'};
      await tester.pumpWidget(const MaterialApp(home: AccountDetailsScreen()));
      await tester.pumpAndSettle();
      final save = find.widgetWithText(FilledButton, 'Save changes');
      expect(tester.widget<FilledButton>(save).onPressed, isNull);
      await tester.enterText(find.byType(TextFormField).first, 'Alex Reyes');
      await tester.pump();
      await tester.ensureVisible(save);
      await tester.tap(save);
      await tester.pump();
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(
        tester.widget<FilledButton>(find.byType(FilledButton).last).onPressed,
        isNull,
      );
      expect(saves, 1);
      response.complete(
        http.Response(
          jsonEncode({
            'user': {'name': 'Alex Reyes', 'email': 'alex@example.com'},
          }),
          200,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Saved'), findsOneWidget);
      expect(
        tester
            .widget<FilledButton>(find.widgetWithText(FilledButton, 'Saved'))
            .onPressed,
        isNull,
      );
      await tester.enterText(find.byType(TextFormField).first, 'Alex R');
      await tester.pump();
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Save changes'),
            )
            .onPressed,
        isNotNull,
      );
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'password server validation stays at the field and success clears fields',
    (tester) async {
      var attempts = 0;
      final pending = Completer<http.Response>();
      AuthService.instance = AuthService(
        client: MockClient((request) async {
          attempts++;
          if (attempts == 1) {
            return http.Response(
              '{"message":"Invalid","errors":{"current_password":["Current password is incorrect."]}}',
              422,
            );
          }
          return pending.future;
        }),
      )..token = 'test';
      await tester.pumpWidget(
        const MaterialApp(home: PasswordSecurityScreen()),
      );
      final fields = find.byType(TextFormField);
      await tester.enterText(fields.at(0), 'OldPass123');
      await tester.enterText(fields.at(1), 'NewPass123!');
      await tester.enterText(fields.at(2), 'NewPass123!');
      final update = find.widgetWithText(FilledButton, 'Update password');
      await tester.ensureVisible(update);
      await tester.tap(update);
      await tester.pumpAndSettle();
      expect(find.text('Current password is incorrect.'), findsOneWidget);
      expect(find.byType(AlertDialog), findsNothing);
      expect(
        tester.widget<TextFormField>(fields.at(0)).controller!.text,
        'OldPass123',
      );
      await tester.enterText(fields.at(0), 'FixedPass123');
      await tester.pump();
      expect(find.text('Current password is incorrect.'), findsNothing);
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      await tester.ensureVisible(update);
      await tester.pumpAndSettle();
      await tester.tap(update);
      await tester.pump();
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(attempts, 2);
      pending.complete(http.Response('{}', 200));
      await tester.pumpAndSettle();
      expect(find.text('Password updated'), findsOneWidget);
      for (var i = 0; i < 3; i++) {
        expect(
          tester.widget<TextFormField>(fields.at(i)).controller!.text,
          isEmpty,
        );
      }
      await tester.pumpWidget(const SizedBox());
    },
  );
}

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:idireksyon_frontend/core/auth/auth_service.dart';
import 'package:idireksyon_frontend/core/theme/app_theme.dart';
import 'package:idireksyon_frontend/features/profile/account_details_screen.dart';
import 'package:idireksyon_frontend/features/profile/password_security_screen.dart';
import 'package:idireksyon_frontend/features/ids/ids_screen.dart';
import 'package:idireksyon_frontend/features/shell/resident_app_shell.dart';

void main() {
  testWidgets(
    'saved account updates persistent Home and Profile without tab requests',
    (tester) async {
      final original = AuthService.instance;
      addTearDown(() => AuthService.instance = original);
      var accountRequests = 0;
      var directoryRequests = 0;
      AuthService.instance =
          AuthService(
              client: MockClient((request) async {
                if (request.url.path.endsWith('/journeys') &&
                    request.method == 'GET') {
                  return http.Response('{"data":[]}', 200);
                }
                if (request.url.path.endsWith('/inventory') &&
                    request.method == 'GET') {
                  return http.Response(
                    '{"data":{"government_ids":[],"documents":[]}}',
                    200,
                  );
                }
                if (request.url.path.endsWith('/barangays')) {
                  return http.Response('{"data":[]}', 200);
                }
                // The directory and Home load saved Inventory for readiness.
                if (request.url.path == '/api/auth/inventory') {
                  return http.Response(
                    jsonEncode({
                      'data': {'government_ids': [], 'documents': []},
                    }),
                    200,
                  );
                }
                accountRequests++;
                expect(request.url.path, '/api/auth/account');
                return http.Response(
                  jsonEncode({
                    'user': {
                      'id': 1,
                      ...jsonDecode(request.body) as Map<String, dynamic>,
                    },
                  }),
                  200,
                );
              }),
            )
            ..token = 'test'
            ..user = {'id': 1, 'name': 'Kai', 'email': 'kai@example.com'};

      await http.runWithClient(
        () async {
          await tester.pumpWidget(
            MaterialApp(
              theme: AppTheme.lightTheme,
              home: const ResidentAppShell(),
            ),
          );
          await tester.pumpAndSettle();
          await tester.tap(find.text('Not now'));
          await tester.pumpAndSettle();
          expect(find.text('Kai'), findsOneWidget);
          final startupDirectoryRequests = directoryRequests;

          for (final name in ['Kyle', 'Kai']) {
            await tester.tap(find.text('Profile').last);
            await tester.pumpAndSettle();
            if (find.text('Not now').evaluate().isNotEmpty) {
              await tester.tap(find.text('Not now'));
              await tester.pumpAndSettle();
            }
            await tester.scrollUntilVisible(
              find.text('Personal information'),
              250,
              scrollable: find.byType(Scrollable).first,
            );
            await tester.tap(find.text('Personal information'));
            await tester.pumpAndSettle();
            await tester.enterText(find.byType(TextFormField).first, name);
            await tester.pump();
            await tester.ensureVisible(find.text('Save changes'));
            await tester.tap(find.text('Save changes'));
            await tester.pumpAndSettle();
            expect(
              tester
                  .widget<TextFormField>(find.byType(TextFormField).first)
                  .controller!
                  .text,
              name,
            );
            // Both headers must update even while covered by the account route.
            expect(AuthService.instance.user?['name'], name);
            await tester.pageBack();
            await tester.pumpAndSettle();
            await tester.scrollUntilVisible(
              find.text(name),
              -250,
              scrollable: find.byType(Scrollable).first,
            );
            expect(find.text(name), findsOneWidget);
            await tester.tap(find.text('Home').last);
            await tester.pumpAndSettle();
            expect(find.text(name), findsOneWidget);
          }
          expect(accountRequests, 2);
          // Switching tabs and saving the account never reloads the catalog.
          expect(directoryRequests, startupDirectoryRequests);
          expect(tester.takeException(), isNull);
        },
        () => MockClient((request) async {
          if (request.url.path.endsWith('/documents')) {
            return http.Response('{"data":[]}', 200);
          }
          directoryRequests++;
          expect(
            request.url.path,
            anyOf('/api/government-ids', '/api/documents'),
          );
          return http.Response('{"data":[]}', 200);
        }),
      );
    },
  );

  for (final offline in [false, true]) {
    testWidgets('directory button selects directory tab: offline=$offline', (
      tester,
    ) async {
      var requests = 0;
      await http.runWithClient(
        () async {
          await tester.pumpWidget(
            MaterialApp(
              theme: AppTheme.lightTheme,
              home: const ResidentAppShell(initialIndex: 1),
            ),
          );
          await tester.ensureVisible(find.text('Open Directory'));
          await tester.pumpAndSettle();
          await tester.tap(find.text('Open Directory'));
          await tester.pumpAndSettle();
          final directory = find.byType(IdsScreen);
          expect(directory, findsOneWidget);
          expect(
            find.descendant(of: directory, matching: find.text('Directory')),
            findsOneWidget,
          );
          expect(
            find.descendant(of: directory, matching: find.byType(TextField)),
            findsOneWidget,
          );
          if (offline) {
            expect(
              find.text('Could not load the ID directory.'),
              findsOneWidget,
            );
            expect(find.text('Retry'), findsOneWidget);
          } else {
            expect(find.text('Could not load the ID directory.'), findsNothing);
            // Records are listed when browsing a category, not on the front page.
            await tester.tap(
              find.descendant(
                of: directory,
                matching: find.widgetWithText(ChoiceChip, 'IDs'),
              ),
            );
            await tester.pumpAndSettle();
            expect(find.text('Directory test credential'), findsWidgets);
          }
          // One load each for Home's recommendations and the Directory; opening
          // the tab adds none. The mock answers documents without counting them.
          expect(requests, 2);
          expect(tester.takeException(), isNull);
        },
        () => MockClient((request) async {
          if (request.url.path.endsWith('/documents')) {
            return http.Response('{"data":[]}', 200);
          }
          requests++;
          expect(request.method, 'GET');
          expect(
            request.url.path,
            anyOf('/api/government-ids', '/api/documents'),
          );
          if (offline) return http.Response('Unavailable', 503);
          return http.Response(
            jsonEncode({
              'data': [
                if (request.url.path == '/api/government-ids')
                  {'id': 34, 'name': 'Directory test credential'},
              ],
            }),
            200,
          );
        }),
      );
    });
  }

  testWidgets('account details save real data and display server errors', (
    tester,
  ) async {
    final original = AuthService.instance;
    addTearDown(() => AuthService.instance = original);
    var requests = 0;
    AuthService.instance =
        AuthService(
            client: MockClient((request) async {
              if (request.url.path.endsWith('/barangays')) {
                return http.Response('{"data":[]}', 200);
              }
              expect(request.headers['Authorization'], 'Bearer test');
              requests++;
              if (requests == 2) {
                return http.Response(
                  '{"message":"Email already in use."}',
                  422,
                );
              }
              expect(request.url.path, '/api/auth/account');
              return http.Response(
                jsonEncode({'user': jsonDecode(request.body)}),
                200,
              );
            }),
          )
          ..token = 'test'
          ..user = {'name': 'Resident', 'email': 'resident@example.com'};
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: const AccountDetailsScreen(),
      ),
    );
    expect(find.text('resident@example.com'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField).first, 'New Name');
    await tester.pump();
    await tester.ensureVisible(find.text('Save changes'));
    await tester.tap(find.text('Save changes'));
    await tester.pumpAndSettle();
    expect(AuthService.instance.user?['name'], 'New Name');
    expect(find.text('Profile updated successfully.'), findsNothing);
    expect(find.byType(SnackBar), findsNothing);
    expect(find.text('Saved'), findsOneWidget);
    expect(
      tester
          .widget<FilledButton>(find.widgetWithText(FilledButton, 'Saved'))
          .onPressed,
      isNull,
    );
    await tester.enterText(find.byType(TextFormField).first, 'Newer Name');
    await tester.pump();
    await tester.tap(find.text('Save changes'));
    await tester.pumpAndSettle();
    expect(find.text('Email already in use.'), findsOneWidget);
    expect(find.byType(AlertDialog), findsOneWidget);
    expect(find.byType(SnackBar), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('keyboard Next reaches each change-password field', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: PasswordSecurityScreen()));
    final inputs = find.byType(EditableText);

    await tester.enterText(inputs.at(0), 'current password');
    await tester.testTextInput.receiveAction(TextInputAction.next);
    await tester.pumpAndSettle();
    expect(
      tester.widget<EditableText>(inputs.at(1)).focusNode.hasFocus,
      isTrue,
    );
    tester.testTextInput.enterText('updated password');
    await tester.testTextInput.receiveAction(TextInputAction.next);
    await tester.pumpAndSettle();
    expect(
      tester.widget<EditableText>(inputs.at(2)).focusNode.hasFocus,
      isTrue,
    );
    expect(
      tester.widget<EditableText>(inputs.at(1)).controller.text,
      'updated password',
    );
  });

  testWidgets('account form scrolls with large text and validates password', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: const TextScaler.linear(2)),
          child: child!,
        ),
        home: const PasswordSecurityScreen(),
      ),
    );
    await tester.ensureVisible(
      find.widgetWithText(FilledButton, 'Update password'),
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Update password'));
    await tester.pumpAndSettle();
    expect(find.text('Enter your current password.'), findsOneWidget);
    expect(find.text('Enter a new password.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

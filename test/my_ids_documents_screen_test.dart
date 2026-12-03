import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:idireksyon_frontend/core/auth/auth_service.dart';
import 'package:idireksyon_frontend/features/profile/my_ids_documents_screen.dart';

void main() {
  testWidgets('empty list offers an add action and back returns', (
    tester,
  ) async {
    final previous = AuthService.instance;
    addTearDown(() => AuthService.instance = previous);
    AuthService.instance = AuthService(
      client: MockClient(
        (request) async => http.Response(
          jsonEncode({
            'data': {'government_ids': [], 'documents': []},
          }),
          200,
        ),
      ),
    )..token = 'resident';
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const MyIdsDocumentsScreen()),
              ),
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    expect(
      find.text('You haven’t added any IDs or documents yet.'),
      findsOneWidget,
    );
    expect(find.text('Add IDs & Documents'), findsOneWidget);
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    expect(find.text('Open'), findsOneWidget);
  });

  testWidgets('shows owned items first and summarizes saved edits', (
    tester,
  ) async {
    final previous = AuthService.instance;
    addTearDown(() => AuthService.instance = previous);
    var ownedIds = <int>{1};
    AuthService.instance = AuthService(
      client: MockClient((request) async {
        if (request.method == 'PUT') {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          ownedIds = (body['government_id_ids'] as List).cast<int>().toSet();
        }
        return http.Response(
          jsonEncode({
            'data': {
              'government_ids': [
                {'id': 1, 'name': 'Postal ID', 'owned': ownedIds.contains(1)},
                {'id': 2, 'name': 'Passport', 'owned': ownedIds.contains(2)},
              ],
              'documents': <dynamic>[],
            },
          }),
          200,
        );
      }),
    )..token = 'resident';

    await tester.pumpWidget(const MaterialApp(home: MyIdsDocumentsScreen()));
    await tester.pumpAndSettle();
    expect(find.text('Postal ID'), findsOneWidget);
    expect(find.text('Passport'), findsNothing);
    expect(find.text('Save'), findsNothing);
    await tester.tap(find.text('Edit IDs & Documents'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Passport'));
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('Passport'), findsOneWidget);
    expect(find.text('Changes saved: 1 added, 0 removed.'), findsOneWidget);
  });

  testWidgets('changed My IDs & Docs offers to open journeys for review', (
    tester,
  ) async {
    final previous = AuthService.instance;
    addTearDown(() => AuthService.instance = previous);
    var owned = false;
    var opened = false;
    AuthService.instance = AuthService(
      client: MockClient((request) async {
        if (request.method == 'PUT') owned = true;
        return http.Response(
          jsonEncode({
            'data': {
              'government_ids': [
                {'id': 1, 'name': 'Passport', 'owned': owned},
              ],
              'documents': [],
            },
          }),
          200,
        );
      }),
    )..token = 'resident';
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) =>
                      MyIdsDocumentsScreen(onOpenJourneys: () => opened = true),
                ),
              ),
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add IDs & Documents'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Passport'));
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Your saved ID journeys may need review.'),
      findsOneWidget,
    );
    await tester.tap(find.text('Open ID Journey'));
    await tester.pumpAndSettle();
    expect(opened, isTrue);
    expect(find.text('Open'), findsOneWidget);
  });
}

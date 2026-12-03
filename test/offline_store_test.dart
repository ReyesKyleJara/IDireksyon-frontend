import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:idireksyon_frontend/services/api_service.dart';
import 'package:idireksyon_frontend/services/offline_store.dart';
import 'package:idireksyon_frontend/core/auth/auth_service.dart';
import 'package:idireksyon_frontend/features/shell/resident_app_shell.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fixtures/roadmap_auth.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });

  test(
    'downloaded directory and details are available on connection failure',
    () async {
      final online = MockClient((request) async {
        final path = request.url.path;
        if (path.endsWith('/government-ids')) {
          return http.Response(
            jsonEncode({
              'data': [
                {'id': 1, 'name': 'ID'},
              ],
            }),
            200,
          );
        }
        if (path.endsWith('/documents')) {
          return http.Response(
            jsonEncode({
              'data': [
                {'id': 2, 'name': 'Document'},
              ],
            }),
            200,
          );
        }
        if (path.endsWith('/government-ids/1')) {
          return http.Response(
            jsonEncode({
              'data': {'id': 1, 'name': 'ID'},
            }),
            200,
          );
        }
        return http.Response(
          jsonEncode({
            'data': {'id': 2, 'name': 'Document'},
          }),
          200,
        );
      });
      await ApiService.refreshOfflineDirectory(client: online);
      final offline = MockClient(
        (_) async => throw http.ClientException('offline'),
      );
      expect(
        (await ApiService.getGovernmentIds(client: offline)).single.name,
        'ID',
      );
      expect(
        (await ApiService.getDocument(2, client: offline)).name,
        'Document',
      );
      expect(ApiService.usingOfflineCatalog.value, isTrue);
    },
  );

  test('a failed update preserves the previous complete directory', () async {
    await OfflineStore.saveCatalog({
      'records': {'documents': []},
      'updated': 'old',
    });
    final failed = MockClient(
      (_) async => throw http.ClientException('offline'),
    );
    await expectLater(
      ApiService.downloadDirectory(client: failed),
      throwsA(isA<http.ClientException>()),
    );
    expect((await OfflineStore.catalog())?['updated'], 'old');
  });

  test(
    'saved journeys are only returned for the downloading account',
    () async {
      await OfflineStore.saveJourneys('server|1', [
        {'id': 42},
      ]);
      expect((await OfflineStore.journeys('server|1'))?['rows'], [
        {'id': 42},
      ]);
      expect(await OfflineStore.journeys('server|2'), isNull);
      await OfflineStore.clearJourneys('server|1');
      expect(await OfflineStore.journeys('server|1'), isNull);
    },
  );

  test('a changed session cannot write a queued personal snapshot', () async {
    await OfflineStore.saveJourneys('server|1', [
      {'id': 42},
    ], isCurrent: () => false);
    expect(await OfflineStore.journeys('server|1'), isNull);
  });

  testWidgets('online journey loading saves an offline copy automatically', (
    tester,
  ) async {
    final previous = AuthService.instance;
    final rows = [
      {
        'id': 12,
        'plan': planData([1], [planStep(1, 'Saved ID')]),
        'completed_step_identities': <String>[],
      },
    ];
    final auth =
        AuthService(
            baseUrl: 'http://localhost:8000/api',
            client: MockClient((request) async {
              if (request.url.path.endsWith('/journeys')) {
                return http.Response(jsonEncode({'data': rows}), 200);
              }
              if (request.url.path.endsWith('/journeys/12/refresh')) {
                return http.Response(jsonEncode({'data': rows.single}), 200);
              }
              return http.Response(
                jsonEncode({
                  'data': {'government_ids': [], 'documents': []},
                }),
                200,
              );
            }),
          )
          ..token = 'resident'
          ..user = {'id': 1};
    AuthService.instance = auth;
    addTearDown(() {
      AuthService.instance = previous;
      auth.dispose();
    });
    await tester.pumpWidget(
      const MaterialApp(home: ResidentAppShell(initialIndex: 1)),
    );
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pumpAndSettle();
    final cached = await OfflineStore.journeys(auth.offlineAccount!);
    expect(cached?['rows'], rows);
  });

  testWidgets('offline saved Journey is readable and cannot be edited', (
    tester,
  ) async {
    final previous = AuthService.instance;
    final auth =
        AuthService(
            baseUrl: 'http://localhost:8000/api',
            client: MockClient(
              (_) async => throw http.ClientException('offline'),
            ),
          )
          ..token = 'resident'
          ..user = {'id': 1};
    AuthService.instance = auth;
    addTearDown(() {
      AuthService.instance = previous;
      auth.dispose();
    });
    await OfflineStore.saveJourneys(auth.offlineAccount!, [
      {
        'id': 12,
        'plan': planData([1], [planStep(1, 'Saved ID')]),
        'completed_step_identities': <String>[],
      },
    ]);
    await tester.pumpWidget(
      const MaterialApp(home: ResidentAppShell(initialIndex: 1)),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Offline copy'), findsNothing);
    expect(find.text('Saved ID'), findsWidgets);
    expect(find.text('Add another ID journey'), findsNothing);
    expect(find.text('Mark as Completed'), findsNothing);
  });
}

import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:idireksyon_frontend/core/auth/auth_service.dart';
import 'package:idireksyon_frontend/services/offline_store.dart';
import 'package:idireksyon_frontend/features/roadmap/active_journey_screen.dart';
import 'package:idireksyon_frontend/features/roadmap/id_journey.dart';
import 'package:idireksyon_frontend/features/shell/resident_app_shell.dart';

import 'fixtures/roadmap_auth.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  Map<String, dynamic> journey() => {
    'id': 12,
    'plan': {
      ...planData([1], [planStep(1, 'ID')]),
      'journey_version': 2,
    },
    'completed_step_identities': <String>[],
    'completed_steps': 0,
    'total_steps': 1,
  };

  testWidgets('resident can complete a saved journey while offline', (
    tester,
  ) async {
    final previous = AuthService.instance;
    final auth =
        AuthService(
            client: MockClient(
              (_) async => throw http.ClientException('offline'),
            ),
          )
          ..token = 'session'
          ..user = {'id': 7};
    AuthService.instance = auth;
    addTearDown(() {
      AuthService.instance = previous;
      auth.dispose();
    });
    final row = journey();
    await OfflineStore.saveJourneys(auth.offlineAccount!, [row]);
    final saved = IdJourney.fromJson(row);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ActiveJourneyScreen(
            journeys: [saved],
            initialJourney: saved,
            offlineUpdated: DateTime(2026),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Confirm you received ID'));
    await tester.tap(find.text('Confirm you received ID'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mark as Completed'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Not now'));
    await tester.pumpAndSettle();
    expect(saved.completedStepIdentities, contains('government_id:1'));
    expect(saved.pendingSync, isTrue);
    expect(find.text('Saved on this phone · Waiting to sync'), findsNothing);
  });

  testWidgets('sync issue can be reviewed and unsynced changes discarded', (
    tester,
  ) async {
    final previous = AuthService.instance;
    final row = journey();
    final auth =
        AuthService(
            client: MockClient((request) async {
              if (request.url.path.endsWith('/completion')) {
                return http.Response('{"message":"changed"}', 422);
              }
              if (request.url.path.endsWith('/journeys')) {
                return http.Response(
                  jsonEncode({
                    'data': [row],
                  }),
                  200,
                );
              }
              if (request.url.path.endsWith('/refresh')) {
                return http.Response(jsonEncode({'data': row}), 200);
              }
              return http.Response(
                jsonEncode({
                  'data': {'government_ids': [], 'documents': []},
                }),
                200,
              );
            }),
          )
          ..token = 'session'
          ..user = {'id': 7};
    AuthService.instance = auth;
    addTearDown(() {
      AuthService.instance = previous;
      auth.dispose();
    });
    final account = auth.offlineAccount!;
    await OfflineStore.saveJourneys(account, [row]);
    await auth.completeJourneyLocally(12, 'government_id:1', completed: true);
    await tester.pumpWidget(
      const MaterialApp(home: ResidentAppShell(initialIndex: 1)),
    );
    await tester.pumpAndSettle();
    expect(find.text('Review sync issue'), findsOneWidget);
    await tester.tap(find.text('Review sync issue'));
    await tester.pumpAndSettle();
    expect(find.text('Current server progress'), findsOneWidget);
    expect(find.text('Complete · ID'), findsOneWidget);
    await tester.tap(find.text('Discard unsynced changes'));
    await tester.pumpAndSettle();
    expect(
      (await OfflineStore.journeys(account))!['pending_preparations'],
      isEmpty,
    );
    expect(find.text('Review sync issue'), findsNothing);
  });

  test(
    'offline completion, undo, and logout preserve ordered account actions',
    () async {
      final auth =
          AuthService(client: MockClient((_) async => http.Response('{}', 200)))
            ..token = 'session'
            ..user = {'id': 7};
      addTearDown(auth.dispose);
      final account = auth.offlineAccount!;
      await OfflineStore.saveJourneys(account, [journey()]);
      final marked = await auth.completeJourneyLocally(
        12,
        'government_id:1',
        completed: true,
        addToInventory: true,
      );
      expect(marked['completed_step_identities'], contains('government_id:1'));
      expect(marked['pending_sync'], true);
      final undone = await auth.completeJourneyLocally(
        12,
        'government_id:1',
        completed: false,
      );
      expect(undone['completed_step_identities'], isEmpty);
      await auth.logout();
      final cached = (await OfflineStore.journeys(account))!;
      final actions = cached['pending_preparations'] as List;
      expect(actions, hasLength(2));
      expect(actions.first['completion']['add_to_inventory'], true);
      expect(actions.last['completion']['completed'], false);
      expect(await OfflineStore.journeys('another-account'), isNull);
    },
  );

  test(
    'pending completion syncs after signing in again to the same account',
    () async {
      final sent = <Map<String, dynamic>>[];
      final auth =
          AuthService(
              client: MockClient((request) async {
                if (request.url.path.endsWith('/login')) {
                  return http.Response(
                    '{"token":"new-session","user":{"id":7}}',
                    200,
                  );
                }
                if (request.url.path.endsWith('/completion')) {
                  sent.add(jsonDecode(request.body) as Map<String, dynamic>);
                  return http.Response(
                    jsonEncode({'data': journey(), 'inventory_updated': true}),
                    200,
                  );
                }
                return http.Response('{}', 200);
              }),
            )
            ..token = 'old-session'
            ..user = {'id': 7};
      addTearDown(auth.dispose);
      final account = auth.offlineAccount!;
      await OfflineStore.saveJourneys(account, [journey()]);
      await auth.completeJourneyLocally(
        12,
        'government_id:1',
        completed: true,
        addToInventory: true,
      );
      await auth.logout();
      await auth.login('resident@example.com', 'password');
      await auth.syncPreparedItems();
      expect(sent.single['add_to_inventory'], isTrue);
      expect(
        (await OfflineStore.journeys(account))!['pending_preparations'],
        isEmpty,
      );
    },
  );

  test('sync sends queued completion and undo in order', () async {
    final requests = <Map<String, dynamic>>[];
    final auth =
        AuthService(
            client: MockClient((request) async {
              requests.add(jsonDecode(request.body) as Map<String, dynamic>);
              return http.Response(
                jsonEncode({'data': journey(), 'inventory_updated': false}),
                200,
              );
            }),
          )
          ..token = 'session'
          ..user = {'id': 7};
    addTearDown(auth.dispose);
    final account = auth.offlineAccount!;
    await OfflineStore.saveJourneys(account, [journey()]);
    await auth.completeJourneyLocally(
      12,
      'government_id:1',
      completed: true,
      addToInventory: false,
    );
    await auth.completeJourneyLocally(12, 'government_id:1', completed: false);
    await auth.syncPreparedItems();
    expect(requests.map((row) => row['completed']), [true, false]);
    expect(
      (await OfflineStore.journeys(account))!['pending_preparations'],
      isEmpty,
    );
  });

  test('preparation and completion sync in the order saved offline', () async {
    final sent = <String>[];
    final row = journey();
    final plan = Map<String, dynamic>.from(row['plan'] as Map);
    plan['steps'] = [
      ...(plan['steps'] as List),
      {
        'type': 'unresolved_requirement',
        'id': 5,
        'resolution_key': 'group:5',
        'owner_key': 'government_id:1',
        'selected_way_id': 10,
        'required_count': 1,
        'prepared_count': 0,
        'accepted_ways': [
          {
            'way_id': 10,
            'items': [
              {
                'item_id': 21,
                'type': 'custom',
                'can_confirm': true,
                'confirmed': false,
              },
            ],
          },
        ],
      },
    ];
    row['plan'] = plan;
    row['total_steps'] = 2;
    final auth =
        AuthService(
            client: MockClient((request) async {
              sent.add(request.url.pathSegments.last);
              return http.Response(jsonEncode({'data': row}), 200);
            }),
          )
          ..token = 'session'
          ..user = {'id': 7};
    addTearDown(auth.dispose);
    final account = auth.offlineAccount!;
    await OfflineStore.saveJourneys(account, [row]);
    await auth.prepareJourneyLocally(12, {
      'key': 'group:5',
      'way_id': 10,
      'item_id': 21,
    });
    await auth.completeJourneyLocally(
      12,
      'government_id:1',
      completed: true,
      addToInventory: false,
    );
    await auth.syncPreparedItems();
    expect(sent, ['resolution', 'completion']);
  });

  test('server rejection retains the queued completion for review', () async {
    final auth =
        AuthService(
            client: MockClient(
              (_) async => http.Response('{"message":"changed"}', 422),
            ),
          )
          ..token = 'session'
          ..user = {'id': 7};
    addTearDown(auth.dispose);
    final account = auth.offlineAccount!;
    await OfflineStore.saveJourneys(account, [journey()]);
    await auth.completeJourneyLocally(12, 'government_id:1', completed: true);
    await expectLater(
      auth.syncPreparedItems(),
      throwsA(
        isA<AuthException>().having(
          (e) => e.pendingSyncConflict,
          'conflict',
          true,
        ),
      ),
    );
    expect(
      (await OfflineStore.journeys(account))!['pending_preparations'],
      hasLength(1),
    );
  });

  test(
    'inventory choice stays pending if the server did not save it',
    () async {
      final auth =
          AuthService(
              client: MockClient((request) async {
                if (request.url.path.endsWith('/inventory')) {
                  return http.Response(
                    jsonEncode({
                      'data': {
                        'government_ids': [
                          {'id': 1, 'owned': false},
                        ],
                        'documents': [],
                      },
                    }),
                    200,
                  );
                }
                return http.Response(
                  jsonEncode({'data': journey(), 'inventory_updated': false}),
                  200,
                );
              }),
            )
            ..token = 'session'
            ..user = {'id': 7};
      addTearDown(auth.dispose);
      final account = auth.offlineAccount!;
      await OfflineStore.saveJourneys(account, [journey()]);
      await auth.completeJourneyLocally(
        12,
        'government_id:1',
        completed: true,
        addToInventory: true,
      );
      await expectLater(
        auth.syncPreparedItems(),
        throwsA(
          isA<AuthException>().having(
            (error) => error.pendingSyncConflict,
            'conflict',
            true,
          ),
        ),
      );
      expect(
        (await OfflineStore.journeys(account))!['pending_preparations'],
        hasLength(1),
      );
    },
  );

  test(
    'retry accepts inventory already saved before a lost response',
    () async {
      final auth =
          AuthService(
              client: MockClient((request) async {
                if (request.url.path.endsWith('/inventory')) {
                  return http.Response(
                    jsonEncode({
                      'data': {
                        'government_ids': [
                          {'id': 1, 'owned': true},
                        ],
                        'documents': [],
                      },
                    }),
                    200,
                  );
                }
                return http.Response(
                  jsonEncode({'data': journey(), 'inventory_updated': false}),
                  200,
                );
              }),
            )
            ..token = 'session'
            ..user = {'id': 7};
      addTearDown(auth.dispose);
      final account = auth.offlineAccount!;
      await OfflineStore.saveJourneys(account, [journey()]);
      await auth.completeJourneyLocally(
        12,
        'government_id:1',
        completed: true,
        addToInventory: true,
      );
      await auth.syncPreparedItems();
      expect(
        (await OfflineStore.journeys(account))!['pending_preparations'],
        isEmpty,
      );
    },
  );

  test(
    'discard after review refuses a queue that changed during review',
    () async {
      const account = 'server|7';
      await OfflineStore.saveJourneys(account, [journey()]);
      await OfflineStore.queueCompletion(account, 12, {
        'step_identity': 'government_id:1',
        'completed': true,
      });
      final expected = jsonEncode(
        (await OfflineStore.journeys(account))!['pending_preparations'],
      );
      await OfflineStore.queueCompletion(account, 12, {
        'step_identity': 'government_id:1',
        'completed': false,
      });
      await expectLater(
        OfflineStore.discardPendingAfterReview(
          account,
          [journey()],
          expected,
          isCurrent: () => true,
        ),
        throwsStateError,
      );
      expect(
        (await OfflineStore.journeys(account))!['pending_preparations'],
        hasLength(2),
      );
    },
  );
}

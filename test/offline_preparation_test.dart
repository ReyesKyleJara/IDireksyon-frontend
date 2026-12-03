import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:idireksyon_frontend/core/auth/auth_service.dart';
import 'package:idireksyon_frontend/services/offline_store.dart';
import 'package:flutter/material.dart';
import 'package:idireksyon_frontend/features/roadmap/active_journey_screen.dart';
import 'package:idireksyon_frontend/features/roadmap/id_journey.dart';

import 'fixtures/roadmap_auth.dart';

Map<String, dynamic> snapshot({bool qualified = false}) => {
  'id': 12,
  'total_steps': 4,
  'completed_steps': 0,
  'completed_step_identities': <String>[],
  'plan': {
    'steps': [
      {
        'type': 'government_id',
        'id': 1,
        'preparation_readiness': {'total': 2, 'prepared': 0},
      },
      {
        'type': 'unresolved_requirement',
        'id': 5,
        'resolution_key': 'group:5',
        'owner_key': 'government_id:1',
        'selected_way_id': 10,
        'required_count': 2,
        'prepared_count': 0,
        'accepted_ways': [
          {
            'way_id': 10,
            'qualification_label': qualified ? 'Valid photo ID' : null,
            'items': [
              for (final id in [21, 22])
                {
                  'item_id': id,
                  'type': 'custom',
                  'can_confirm': true,
                  'confirmed': false,
                },
            ],
          },
        ],
      },
    ],
  },
};
Map<String, dynamic> choice(int id, {bool undo = false}) => {
  'key': 'group:5',
  'way_id': 10,
  'item_id': id,
  if (undo) 'unconfirm': true,
};
Map group(Map row) => (row['plan']['steps'] as List).last as Map;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  testWidgets(
    'saved journey checkbox prepares evidence without a network request',
    (tester) async {
      final previous = AuthService.instance;
      var requests = 0;
      final auth = AuthService(
        baseUrl: 'https://example.test/api',
        client: MockClient((_) async {
          requests++;
          throw http.ClientException('no connection');
        }),
      )..token = 'resident';
      auth.user = {'id': 1};
      AuthService.instance = auth;
      addTearDown(() {
        AuthService.instance = previous;
        auth.dispose();
      });
      final row = snapshot();
      final pending = Map<String, dynamic>.from(group(row));
      final items = (pending['accepted_ways'] as List).single['items'] as List;
      for (final item in items) {
        item['name'] = 'Form ${item['item_id']}';
        item['required_in_combination'] = true;
      }
      pending.addAll({
        ...planStep(5, 'Required forms'),
        'type': 'unresolved_requirement',
        'kind': 'requirement',
        'message': 'Prepare the required forms.',
        'preparation_status': 'pending',
        'preparation_items': items,
        'remaining_count': 2,
      });
      row['plan'] = {
        ...planData(
          [1],
          [
            {...planStep(1, 'Target'), 'journey_version': 2},
            Map<String, dynamic>.from(pending),
          ],
        ),
        'journey_version': 2,
      };
      await OfflineStore.saveJourneys(auth.offlineAccount!, [row]);
      final journey = IdJourney.fromJson(row);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ActiveJourneyScreen(
              journeys: [journey],
              initialJourney: journey,
              offlineUpdated: DateTime(2026),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final checkbox = find.bySemanticsLabel('Check Form 21');
      await tester.ensureVisible(checkbox);
      await tester.tap(checkbox);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Mark as prepared'));
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Undo Form 21'), findsOneWidget);
      expect(requests, 0);
      final stored = (await OfflineStore.journeys(auth.offlineAccount!))!;
      expect(stored['pending_preparations'], hasLength(1));
      expect(group((stored['rows'] as List).single)['prepared_count'], 1);
    },
  );

  test(
    'local checks persist, coexist, undo, and do not acquire the target',
    () async {
      await OfflineStore.saveJourneys('server|1', [snapshot()]);
      await OfflineStore.queuePreparation('server|1', 12, choice(21));
      var row = await OfflineStore.queuePreparation('server|1', 12, choice(22));
      expect(group(row)['prepared_count'], 2);
      expect(row['completed_step_identities'], isEmpty);
      expect(row['progress_percentage'], lessThan(100));
      expect(
        group(
          ((await OfflineStore.journeys('server|1'))!['rows'] as List).single,
        )['prepared_count'],
        2,
      );
      expect(await OfflineStore.journeys('server|2'), isNull);
      row = await OfflineStore.queuePreparation(
        'server|1',
        12,
        choice(21, undo: true),
      );
      expect(group(row)['prepared_count'], 1);
      // A stale server response must not overwrite queued changes.
      await OfflineStore.saveJourneys('server|1', [snapshot()]);
      expect(
        group(
          ((await OfflineStore.journeys('server|1'))!['rows'] as List).single,
        )['prepared_count'],
        1,
      );
    },
  );

  test(
    'qualifications and unselected alternatives cannot be bypassed locally',
    () async {
      await OfflineStore.saveJourneys('server|1', [snapshot(qualified: true)]);
      await expectLater(
        OfflineStore.queuePreparation('server|1', 12, choice(21)),
        throwsFormatException,
      );
      expect(
        (await OfflineStore.journeys('server|1'))!['pending_preparations'],
        isEmpty,
      );
      await OfflineStore.saveJourneys('server|1', [snapshot()]);
      await expectLater(
        OfflineStore.queuePreparation('server|1', 12, {
          ...choice(21),
          'way_id': 99,
        }),
        throwsFormatException,
      );
    },
  );

  test('connection failures retain changes and successful retry replays them in order', () async {
    var connected = false;
    final sent = <Map>[];
    final auth = AuthService(
      baseUrl: 'https://example.test/api',
      client: MockClient((request) async {
        if (!connected) throw http.ClientException('no connection');
        sent.add((jsonDecode(request.body) as Map)['resolution'] as Map);
        return http.Response(jsonEncode({'data': snapshot()}), 200);
      }),
    )..token = 'resident';
    auth.user = {'id': 1};
    addTearDown(auth.dispose);
    final account = auth.offlineAccount!;
    await OfflineStore.saveJourneys(account, [snapshot()]);
    await auth.prepareJourneyLocally(12, choice(21));
    await auth.prepareJourneyLocally(12, choice(21, undo: true));
    await expectLater(auth.syncPreparedItems(), throwsA(isA<AuthException>()));
    expect(
      (await OfflineStore.journeys(account))!['pending_preparations'],
      hasLength(2),
    );
    connected = true;
    await auth.syncPreparedItems();
    expect(sent, [choice(21), choice(21, undo: true)]);
    expect(
      (await OfflineStore.journeys(account))!['pending_preparations'],
      isEmpty,
    );
  });

  test('server errors keep pending changes for retry', () async {
    final auth = AuthService(
      baseUrl: 'https://example.test/api',
      client: MockClient((_) async => http.Response('{}', 500)),
    )..token = 'resident';
    auth.user = {'id': 1};
    addTearDown(auth.dispose);
    await OfflineStore.saveJourneys(auth.offlineAccount!, [snapshot()]);
    await auth.prepareJourneyLocally(12, choice(21));
    await expectLater(auth.syncPreparedItems(), throwsA(isA<AuthException>()));
    expect(
      (await OfflineStore.journeys(
        auth.offlineAccount!,
      ))!['pending_preparations'],
      hasLength(1),
    );
  });
}

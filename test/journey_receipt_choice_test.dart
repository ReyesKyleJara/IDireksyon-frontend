import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:idireksyon_frontend/core/auth/auth_service.dart';
import 'package:idireksyon_frontend/features/roadmap/active_journey_screen.dart';
import 'package:idireksyon_frontend/features/roadmap/id_journey.dart';
import 'package:idireksyon_frontend/features/roadmap/roadmap_widgets.dart';

import 'fixtures/roadmap_auth.dart';

void main() {
  for (final add in [true, false]) {
    testWidgets(
      'receipt asks before saving to My IDs & Docs and returns to Completed add=$add',
      (tester) async {
        final plan = {
          ...planData(
            [1],
            [
              {
                ...planStep(1, 'Test credential'),
                'journey_version': 3,
                'application_steps': [
                  {'id': 7, 'title': 'Submit application'},
                ],
              },
            ],
          ),
          'journey_version': 3,
        };
        final completed = <String>['government_id:1:guide:7'];
        final writes = <Map<String, dynamic>>[];
        Map<String, dynamic> snapshot() => {
          'id': 4,
          'plan': plan,
          'completed_step_identities': completed.toList(),
          'total_steps': 2,
          'completed_steps': completed.length,
          'progress_percentage': completed.length == 2 ? 100 : 50,
          if (completed.length == 2) 'completed_at': '2026-12-03T00:00:00Z',
        };
        final previous = AuthService.instance;
        final auth = AuthService(
          baseUrl: 'https://example.test/api',
          client: MockClient((request) async {
            expect(request.url.path, '/api/auth/journeys/4/completion');
            final body = jsonDecode(request.body) as Map<String, dynamic>;
            writes.add(body);
            expect(body['step_identity'], 'government_id:1');
            expect(body['add_to_inventory'], add);
            completed.add('government_id:1');
            return http.Response(
              jsonEncode({'data': snapshot(), 'inventory_updated': add}),
              200,
            );
          }),
        )..token = 'session';
        AuthService.instance = auth;
        addTearDown(() {
          AuthService.instance = previous;
          auth.dispose();
        });
        final journey = IdJourney.fromJson(snapshot());
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: ActiveJourneyScreen(
                journeys: [journey],
                initialJourney: journey,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final receipt = find.text('Confirm you received Test credential');
        await tester.ensureVisible(receipt);
        await tester.tap(receipt);
        await tester.pumpAndSettle();
        await tester.tap(
          find.widgetWithText(FilledButton, 'Mark as Completed'),
        );
        await tester.pumpAndSettle();
        expect(find.text('Add to My IDs & Docs?'), findsOneWidget);
        expect(writes, isEmpty);
        await tester.tap(
          add
              ? find.widgetWithText(FilledButton, 'Add')
              : find.widgetWithText(TextButton, 'Not now'),
        );
        await tester.pumpAndSettle();
        expect(writes, hasLength(1));
        expect(journey.isCompleted, isTrue);
        expect(auth.inventoryRevision, add ? 1 : 0);
        expect(find.byType(JourneyStatusTabs), findsOneWidget);
        expect(
          tester
              .widget<JourneyStatusTabs>(find.byType(JourneyStatusTabs))
              .showCompleted,
          isTrue,
        );
        expect(find.text('Your Journey'), findsNothing);
        expect(find.byType(SnackBar), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );
  }
}

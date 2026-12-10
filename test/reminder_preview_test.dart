import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:idireksyon_frontend/core/auth/auth_service.dart';
import 'package:idireksyon_frontend/features/roadmap/journey_step_screen.dart';
import 'package:idireksyon_frontend/features/roadmap/reminder_preview_screen.dart';
import 'package:idireksyon_frontend/models/roadmap_plan.dart';

import 'fixtures/roadmap_auth.dart';

void main() {
  testWidgets('saving a date sends the chosen step and keeps account save distinct from phone permission', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final previous = AuthService.instance;
    Map<String, dynamic>? sent;
    final auth = AuthService(client: MockClient((request) async {
      if (request.method == 'POST') {
        sent = jsonDecode(request.body) as Map<String, dynamic>;
        return http.Response(jsonEncode({'data': {'id': 5, 'resident_journey_id': 1, ...sent!}}), 201);
      }
      return http.Response('{"data":[]}', 200);
    }))..token = 'session'..user = {'id': 1};
    AuthService.instance = auth;
    addTearDown(() { AuthService.instance = previous; auth.dispose(); });
    await tester.pumpWidget(const MaterialApp(home: ReminderPreviewScreen(journeyId: 1, stepIdentity: 'government_id:1:guide:7')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).first, 'Passport appointment');
    await tester.tap(find.text('Choose date and time'));
    await tester.pumpAndSettle();
    final future = DateTime.now().add(const Duration(days: 2));
    if (future.month != DateTime.now().month) {
      await tester.tap(find.byTooltip('Next month'));
      await tester.pumpAndSettle();
    }
    await tester.tap(find.text('${future.day}').last);
    await tester.tap(find.text('OK').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK').last);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Save date'), 200, scrollable: find.descendant(of: find.byType(ListView), matching: find.byType(Scrollable)).first);
    await tester.ensureVisible(find.text('Save date'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save date'));
    await tester.pumpAndSettle();
    expect(sent?['step_identity'], 'government_id:1:guide:7');
    expect(sent?['title'], 'Passport appointment');
    expect(find.textContaining('Date saved to your account'), findsOneWidget);
  });
  testWidgets('saved guide opens account dates and removes an existing date', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final previous = AuthService.instance;
    final rows = <Map<String, dynamic>>[
      {
        'id': 4,
        'resident_journey_id': 1,
        'step_identity': 'government_id:1:guide:7',
        'kind': 'pickup',
        'title': 'Passport appointment',
        'scheduled_at_utc': '2030-01-03 09:00:00',
        'remind_at_utc': '2030-01-02 09:00:00',
        'time_zone': 'UTC',
        'note': null,
      },
    ];
    final auth =
        AuthService(
            client: MockClient((request) async {
              if (request.method == 'DELETE') {
                rows.clear();
                return http.Response('{"message":"Removed"}', 200);
              }
              return http.Response(jsonEncode({'data': rows}), 200);
            }),
          )
          ..token = 'session'
          ..user = {'id': 1};
    AuthService.instance = auth;
    addTearDown(() {
      AuthService.instance = previous;
      auth.dispose();
    });
    final step = RoadmapPlanStep.fromJson({
      ...planStep(1, 'Passport'),
      'journey_version': 3,
      'application_steps': [
        {'id': 7, 'title': 'Schedule an appointment'},
      ],
    });
    await tester.pumpWidget(
      MaterialApp(
        home: JourneyStepScreen(
          step: step,
          guideId: 7,
          journeyId: 1,
          onSave: (_, _) async => {},
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Add a date'));
    await tester.tap(find.text('Add a date'));
    await tester.pumpAndSettle();
    expect(find.text('Passport appointment'), findsOneWidget);
    await tester.tap(find.byTooltip('Edit date'));
    await tester.pumpAndSettle();
    expect(find.text('Pickup or release'), findsOneWidget);
    expect(find.text('1 day before'), findsOneWidget);
    await tester.tap(find.byTooltip('Remove date'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remove').last);
    await tester.pumpAndSettle();
    expect(find.text('Passport appointment'), findsNothing);
    expect(rows, isEmpty);
  });
}

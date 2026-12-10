import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:idireksyon_frontend/core/auth/auth_service.dart';
import 'package:idireksyon_frontend/features/roadmap/journey_step_screen.dart';
import 'package:idireksyon_frontend/features/roadmap/reminder_preview_screen.dart';
import 'package:idireksyon_frontend/models/roadmap_plan.dart';

import 'fixtures/roadmap_auth.dart';

void main() {
  const stepIdentity = 'government_id:1:guide:7';
  const channel = MethodChannel('dexterous.com/flutter/local_notifications');
  setUpAll(AndroidFlutterLocalNotificationsPlugin.registerWith);

  void useApi(Future<http.Response> Function(http.Request) respond) {
    final previous = AuthService.instance;
    final auth = AuthService(client: MockClient(respond))
      ..token = 'session'
      ..user = {'id': 1};
    AuthService.instance = auth;
    addTearDown(() {
      AuthService.instance = previous;
      auth.dispose();
    });
  }

  Future<void> openStep(WidgetTester tester) async {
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
  }

  for (final status in [404, 500, 401, 0]) {
    testWidgets('Journey step explains saved-date loading failure $status', (
      tester,
    ) async {
      useApi((_) async {
        if (status == 0) throw http.ClientException('offline');
        return http.Response('{"message":"not available"}', status);
      });
      await openStep(tester);
      final message = switch (status) {
        0 => 'Connect to the internet to see saved dates.',
        401 => 'Your session has expired. Please sign in again.',
        _ => 'Saved dates are temporarily unavailable.',
      };
      expect(find.text(message), findsOneWidget);
      expect(
        find.text('Retry loading saved dates'),
        status == 401 ? findsNothing : findsOneWidget,
      );
    });
  }

  for (final allowed in [true, false]) {
    testWidgets(
      'saving returns to the exact step with alert permission $allowed',
      (tester) async {
        final previousPlatform = FlutterLocalNotificationsPlatform.instance;
        AndroidFlutterLocalNotificationsPlugin.registerWith();
        final messenger = tester.binding.defaultBinaryMessenger;
        final phoneAlerts = <MethodCall>[];
        messenger.setMockMethodCallHandler(channel, (call) async {
          switch (call.method) {
            case 'initialize':
              return true;
            case 'areNotificationsEnabled':
            case 'requestNotificationsPermission':
              return allowed;
            case 'canScheduleExactNotifications':
              return true;
            case 'pendingNotificationRequests':
              return <Object?>[];
            case 'zonedSchedule':
              phoneAlerts.add(call);
          }
          return null;
        });
        addTearDown(() {
          messenger.setMockMethodCallHandler(channel, null);
          FlutterLocalNotificationsPlatform.instance = previousPlatform;
        });

        Map<String, dynamic>? sent;
        useApi((request) async {
          if (request.method == 'POST') {
            sent = jsonDecode(request.body) as Map<String, dynamic>;
            return http.Response(
              jsonEncode({
                'data': {'id': 5, 'resident_journey_id': 1, ...sent!},
              }),
              201,
            );
          }
          return http.Response('{"data":[]}', 200);
        });

        await openStep(tester);
        await tester.ensureVisible(find.text('Add a date'));
        await tester.tap(find.text('Add a date'));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byType(TextFormField).first,
          'Passport appointment',
        );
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
        await tester.scrollUntilVisible(
          find.text('Save date'),
          150,
          scrollable: find
              .descendant(
                of: find.byType(ReminderPreviewScreen),
                matching: find.byType(Scrollable),
              )
              .first,
        );
        expect(find.textContaining('Reminder time ·'), findsOneWidget);
        await tester.ensureVisible(find.text('Save date'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Save date'));
        await tester.pumpAndSettle();

        expect(sent?['step_identity'], stepIdentity);
        expect(sent?['title'], 'Passport appointment');
        expect(find.byType(ReminderPreviewScreen), findsNothing);
        expect(find.text('Schedule an appointment'), findsOneWidget);
        expect(find.text('Passport appointment'), findsOneWidget);
        expect(find.byTooltip('Reminder options'), findsOneWidget);
        expect(phoneAlerts, hasLength(allowed ? 1 : 0));
        expect(
          find.textContaining('We’ll remind you on'),
          allowed ? findsOneWidget : findsNothing,
        );
        expect(
          find.text('Date saved. No phone alert scheduled.'),
          allowed ? findsNothing : findsOneWidget,
        );
      },
    );
  }

  testWidgets('three-dot menu edits and deletes dates from the Journey step', (
    tester,
  ) async {
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'areNotificationsEnabled' ||
          call.method == 'requestNotificationsPermission') {
        return false;
      }
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    final event = DateTime.now().add(const Duration(days: 4)).toUtc();
    var entry = <String, dynamic>{
      'id': 4,
      'resident_journey_id': 1,
      'step_identity': stepIdentity,
      'kind': 'pickup',
      'title': 'Passport appointment',
      'scheduled_at_utc': event.toIso8601String(),
      'remind_at_utc': event
          .subtract(const Duration(days: 1))
          .toIso8601String(),
      'time_zone': 'UTC',
      'note': null,
    };
    var deleted = false;
    useApi((request) async {
      if (request.method == 'PUT') {
        expect(request.url.path, endsWith('/journey-reminders/4'));
        entry = {...entry, ...jsonDecode(request.body) as Map<String, dynamic>};
        return http.Response(jsonEncode({'data': entry}), 200);
      }
      if (request.method == 'DELETE') {
        expect(request.url.path, endsWith('/journey-reminders/4'));
        deleted = true;
        return http.Response('{"message":"Removed"}', 200);
      }
      return http.Response(
        jsonEncode({
          'data': [entry],
        }),
        200,
      );
    });
    await openStep(tester);
    expect(find.text('Passport appointment'), findsOneWidget);

    Future<void> choose(String action) async {
      await tester.ensureVisible(find.byTooltip('Reminder options'));
      await tester.tap(find.byTooltip('Reminder options'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(action).last);
      await tester.pumpAndSettle();
    }

    await choose('Edit');
    expect(find.text('Edit saved date'), findsOneWidget);
    expect(find.text('Pickup or release'), findsOneWidget);
    expect(find.text('1 day before'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField).first, 'Updated pickup');
    await tester.scrollUntilVisible(
      find.text('Save changes'),
      150,
      scrollable: find
          .descendant(
            of: find.byType(ReminderPreviewScreen),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.ensureVisible(find.text('Save changes'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save changes'));
    await tester.pumpAndSettle();
    expect(find.byType(ReminderPreviewScreen), findsNothing);
    expect(find.text('Updated pickup'), findsOneWidget);
    expect(find.text('Passport appointment'), findsNothing);

    await choose('Delete');
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(deleted, isFalse);
    expect(find.text('Updated pickup'), findsOneWidget);

    await choose('Delete');
    await tester.tap(find.text('Delete').last);
    await tester.pumpAndSettle();
    expect(deleted, isTrue);
    expect(find.text('Updated pickup'), findsNothing);
    expect(find.text('Add a date'), findsOneWidget);
  });
}

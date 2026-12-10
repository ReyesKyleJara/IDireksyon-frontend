import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:idireksyon_frontend/core/auth/auth_service.dart';
import 'package:idireksyon_frontend/core/theme/app_theme.dart';
import 'package:idireksyon_frontend/core/widgets/journey_flag_icon.dart';
import 'package:idireksyon_frontend/features/home/home_screen.dart';
import 'package:idireksyon_frontend/features/home/notifications_screen.dart';
import 'package:idireksyon_frontend/features/roadmap/id_journey.dart';
import 'package:idireksyon_frontend/features/roadmap/journey_step_screen.dart';
import 'package:idireksyon_frontend/features/shell/resident_app_shell.dart';
import 'package:idireksyon_frontend/services/journey_notifications.dart';
import 'package:idireksyon_frontend/services/journey_reminder_service.dart';

import 'fixtures/roadmap_auth.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<void> selectNotificationAction(
    WidgetTester tester,
    String label,
  ) async {
    await tester.tap(find.byTooltip('Notification options'));
    await tester.pumpAndSettle();
    expect(find.byType(PopupMenuItem<InboxAction>), findsNWidgets(2));
    await tester.tap(find.text(label));
    await tester.pumpAndSettle();
  }

  for (final source in ['inbox', 'phone', 'upcoming']) {
    final phoneTap = source == 'phone';
    final upcoming = source == 'upcoming';
    testWidgets('reminder opens its exact saved guide step from $source', (
      tester,
    ) async {
      final original = AuthService.instance;
      final alert = JourneyReminderService.instance.openedReminder;
      final reminder = {
        'id': 41,
        'resident_journey_id': 8,
        'step_identity': 'government_id:21:guide:702',
        'title': 'Bring passport receipt',
        'scheduled_at_utc': DateTime.now()
            .add(const Duration(days: 2))
            .toUtc()
            .toIso8601String(),
        'remind_at_utc': DateTime.now()
            .add(Duration(minutes: upcoming ? 10 : -2))
            .toUtc()
            .toIso8601String(),
      };
      final journey = {
        'id': 8,
        'plan': planData(
          [21],
          [
            {
              ...planStep(21, 'Passport'),
              'application_steps': [
                {'id': 701, 'title': 'Book an appointment'},
                {'id': 702, 'title': 'Collect your passport'},
              ],
            },
          ],
        ),
        'completed_step_identities': <String>[],
      };
      final auth =
          AuthService(
              client: MockClient((request) async {
                final path = request.url.path;
                final rows = path.endsWith('/journey-reminders')
                    ? [reminder]
                    : path.endsWith('/journeys')
                    ? [journey]
                    : [];
                return http.Response(jsonEncode({'data': rows}), 200);
              }),
            )
            ..token = 'resident-test'
            ..user = {'id': 98};
      AuthService.instance = auth;
      addTearDown(() {
        alert.value = null;
        AuthService.instance = original;
        auth.dispose();
      });

      if (phoneTap) alert.value = 41;
      await tester.pumpWidget(const MaterialApp(home: ResidentAppShell()));
      await tester.pumpAndSettle();
      if (!phoneTap) {
        await tester.tap(find.byTooltip('Notifications'));
        await tester.pumpAndSettle();
        if (upcoming) {
          expect(find.text('Bring passport receipt'), findsNothing);
          await tester.tap(find.byTooltip('Upcoming reminders'));
          await tester.pumpAndSettle();
          expect(find.text('Upcoming reminders'), findsOneWidget);
          expect(find.text('Journey reminders'), findsNothing);
          expect(find.textContaining('Saved date ·'), findsOneWidget);
          expect(find.textContaining('Reminder ·'), findsOneWidget);
          expect(find.text('Mark all as read'), findsNothing);
          expect(find.byTooltip('Notification options'), findsNothing);
        }
        await tester.tap(find.text('Bring passport receipt'));
        await tester.pumpAndSettle();
      }
      final route = tester.widget<JourneyStepScreen>(
        find.byType(JourneyStepScreen),
      );
      expect(route.journeyId, 8);
      expect(route.guideId, 702);
      expect(find.text('Collect your passport'), findsOneWidget);
      expect(find.byType(NotificationsScreen), findsNothing);

      await tester.pageBack();
      await tester.pumpAndSettle();
      if (phoneTap) {
        await tester.tap(find.byTooltip('Notifications'));
        await tester.pumpAndSettle();
      }
      expect(find.text('Bring passport receipt'), findsOneWidget);
      expect(find.text('Mark all as read'), findsNothing);

      await tester.tap(find.text('Bring passport receipt'));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<JourneyStepScreen>(find.byType(JourneyStepScreen))
            .guideId,
        702,
      );
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

  for (final dark in [false, true]) {
    testWidgets('home opens notifications dark=$dark', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
          home: const Scaffold(body: HomeScreen()),
        ),
      );
      await tester.pump();
      await tester.tap(find.byTooltip('Notifications'));
      await tester.pumpAndSettle();
      expect(find.byType(NotificationsScreen), findsOneWidget);
      expect(find.text('No notifications yet.'), findsOneWidget);
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      expect(find.byType(NotificationsScreen), findsNothing);
    });
  }
  test('check-in becomes unread after seven days and read status is account-specific', () async {
    final journey = IdJourney(id: 1, targetIds: ['Postal ID']);
    final start = DateTime.utc(2026, 1, 1);
    var entries = await JourneyNotifications.update('account-a', [
      journey,
    ], now: start);
    expect(entries['1']['notified'], isFalse);
    entries = await JourneyNotifications.update('account-a', [
      journey,
    ], now: start.add(const Duration(days: 7)));
    expect(entries['1']['notified'], isTrue);
    final notifiedAt = entries['1']['notified_at'];
    expect(notifiedAt, start.add(const Duration(days: 7)).toIso8601String());
    expect(entries['1']['read'], isFalse);
    await JourneyNotifications.markRead('account-a');
    entries = await JourneyNotifications.update('account-a', [
      journey,
    ], now: start.add(const Duration(days: 8)));
    expect(entries['1']['read'], isTrue);
    expect(entries['1']['notified_at'], notifiedAt);
    final other = await JourneyNotifications.update('account-b', [
      journey,
    ], now: start.add(const Duration(days: 8)));
    expect(other['1']['notified'], isFalse);
  });

  testWidgets('due reminders and check-ins share one newest-first list', (
    tester,
  ) async {
    final reminders = ValueNotifier<Map<String, dynamic>>({
      'upcoming': {
        'title': 'Upcoming pickup',
        'remind_at': '2026-12-13T10:00:00Z',
      },
      'due': {
        'title': 'Passport pickup',
        'notified': true,
        'remind_at': '2026-12-09T10:00:00Z',
      },
    });
    addTearDown(reminders.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: NotificationsScreen(
          reminders: reminders,
          entries: const {
            '1': {
              'name': 'Postal ID',
              'notified': true,
              'notified_at': '2026-12-10T10:00:00Z',
            },
          },
        ),
      ),
    );

    expect(find.byTooltip('Upcoming reminders'), findsOneWidget);
    expect(find.text('Upcoming pickup'), findsNothing);
    expect(find.text('Journey reminders'), findsNothing);
    expect(find.text('Journey check-ins'), findsNothing);
    final checkIn = tester.getTopLeft(find.text('Continue your Journey')).dy;
    final due = tester.getTopLeft(find.text('Passport pickup')).dy;
    expect(due, greaterThan(checkIn));

    await tester.tap(find.byTooltip('Upcoming reminders'));
    await tester.pumpAndSettle();
    expect(find.text('Upcoming pickup'), findsOneWidget);
    expect(find.text('Continue your Journey'), findsNothing);
    expect(find.text('Passport pickup'), findsNothing);

    reminders.value = {
      ...reminders.value,
      'upcoming': {...reminders.value['upcoming'] as Map, 'notified': true},
    };
    await tester.pumpAndSettle();
    expect(find.text('No upcoming reminders.'), findsOneWidget);
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    expect(find.text('Upcoming pickup'), findsOneWidget);
  });
  testWidgets('mark all as read updates actual unread entries', (tester) async {
    var marked = false;
    await tester.pumpWidget(
      MaterialApp(
        home: NotificationsScreen(
          entries: const {
            '1': {'notified': true, 'read': false, 'name': 'Postal ID'},
          },
          onMarkRead: () async {
            marked = true;
          },
          onCheckInAction: (_, _) async {},
        ),
      ),
    );
    expect(find.text('Continue your Journey'), findsOneWidget);
    final journeyFlag = find.byType(JourneyFlagIcon);
    final unreadDot = find.byWidgetPredicate(
      (widget) => widget is Semantics && widget.properties.label == 'Unread',
    );
    expect(journeyFlag, findsOneWidget);
    expect(unreadDot, findsOneWidget);
    final flag = tester.getCenter(journeyFlag);
    final dot = tester.getCenter(unreadDot);
    expect(dot.dx, greaterThan(flag.dx));
    expect(dot.dy, closeTo(flag.dy, 1));
    expect(find.byTooltip('Notification options'), findsNothing);
    await tester.tap(find.text('Mark all as read'));
    await tester.pumpAndSettle();
    expect(marked, isTrue);
    expect(unreadDot, findsNothing);
    expect(find.byTooltip('Notification options'), findsOneWidget);
    expect(find.text('Mark all as read'), findsNothing);
  });

  testWidgets('sticky mark-all footer leaves room for the last notification', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 640);
    tester.view.devicePixelRatio = 1;
    tester.view.padding = const FakeViewPadding(bottom: 24);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: NotificationsScreen(
          entries: {
            for (var i = 0; i < 16; i++)
              '$i': {'notified': true, 'read': false, 'name': 'Journey $i'},
          },
          onMarkRead: () async {},
        ),
      ),
    );

    final button = find.widgetWithText(OutlinedButton, 'Mark all as read');
    final list = find.byType(ListView);
    final footer = tester
        .widget<Scaffold>(find.byType(Scaffold))
        .bottomNavigationBar!;
    final footerTop = tester.getTopLeft(find.byWidget(footer)).dy;
    final buttonPosition = tester.getTopLeft(button);
    final title = find.text('Notifications');
    final titlePosition = tester.getTopLeft(title);
    expect(
      titlePosition.dy,
      greaterThan(tester.getBottomLeft(find.byTooltip('Back')).dy),
    );
    expect(tester.getRect(list).bottom, lessThanOrEqualTo(footerTop));

    final last = find.textContaining('Any updates on Journey 15?');
    await tester.scrollUntilVisible(last, 220);
    await tester.pumpAndSettle();
    final lastCard = find
        .ancestor(of: last, matching: find.byType(Material))
        .first;
    expect(
      tester.getRect(lastCard).top,
      greaterThanOrEqualTo(tester.getTopLeft(list).dy),
    );
    expect(tester.getRect(lastCard).bottom, lessThan(footerTop));
    expect(tester.getTopLeft(button), buttonPosition);
    expect(tester.getTopLeft(title), titlePosition);
  });

  testWidgets('notification layout fits narrow dark screens with large text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(2)),
          child: child!,
        ),
        home: NotificationsScreen(
          entries: const {
            '1': {'notified': true, 'name': 'Philippine Passport'},
          },
          onMarkRead: () async {},
          onCheckInAction: (_, _) async {},
        ),
      ),
    );
    expect(find.text('Notifications'), findsOneWidget);
    expect(find.text('Continue your Journey'), findsOneWidget);
    expect(find.text('Mark all as read'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('opening the bell rechecks inactivity for an unchanged journey', (
    tester,
  ) async {
    final previous = AuthService.instance;
    final auth =
        AuthService(
            client: MockClient((_) async => http.Response('{"data":[]}', 200)),
          )
          ..token = 'test-session'
          ..user = {'id': 91};
    AuthService.instance = auth;
    addTearDown(() {
      AuthService.instance = previous;
      auth.dispose();
    });
    final journey = IdJourney(id: 42, targetIds: ['Postal ID']);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: HomeScreen(journeys: [journey])),
      ),
    );
    await tester.pumpAndSettle();
    final prefs = await SharedPreferences.getInstance();
    final key = JourneyNotifications.key(auth.offlineAccount!);
    final state = jsonDecode(prefs.getString(key)!) as Map<String, dynamic>;
    expect(state['42']['notified'], isFalse);
    state['42']['since'] = DateTime.now()
        .subtract(const Duration(days: 7, hours: 1))
        .toIso8601String();
    await prefs.setString(key, jsonEncode(state));

    await tester.tap(find.byTooltip('Notifications'));
    await tester.pumpAndSettle();
    expect(find.text('Continue your Journey'), findsOneWidget);
    expect(find.textContaining('Any updates on Postal ID?'), findsOneWidget);
    expect(find.text('Mark all as read'), findsOneWidget);
    expect(find.byTooltip('Notification options'), findsNothing);
    await tester.tap(find.text('Continue your Journey'));
    await tester.pumpAndSettle();
    expect(find.text('Mark all as read'), findsNothing);
    await selectNotificationAction(tester, 'Mark as unread');
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Notifications'));
    await tester.pumpAndSettle();
    expect(find.text('Mark all as read'), findsOneWidget);
    expect(find.byTooltip('Notification options'), findsNothing);
    await tester.tap(find.text('Continue your Journey'));
    await tester.pumpAndSettle();

    await selectNotificationAction(tester, 'Delete');
    await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
    await tester.pumpAndSettle();
    expect(find.text('Continue your Journey'), findsNothing);
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Notifications'));
    await tester.pumpAndSettle();
    expect(find.text('Continue your Journey'), findsNothing);
  });

  test('reminders become due once and retain read status by account', () async {
    final due = DateTime.utc(2030, 1, 2);
    final row = {
      'id': 4,
      'title': 'Passport pickup',
      'remind_at_utc': due.toIso8601String(),
    };
    await JourneyNotifications.syncReminders('a', [
      row,
    ], now: due.subtract(const Duration(minutes: 1)));
    final upcoming = await JourneyNotifications.reminders(
      'a',
      now: due.subtract(const Duration(seconds: 1)),
    );
    expect(upcoming.values.single['notified'], isFalse);

    final history = await JourneyNotifications.reminders('a', now: due);
    expect(history.values.single['notified'], isTrue);
    expect(history.values.single['read'], isFalse);
    await JourneyNotifications.markRemindersRead(
      'a',
      entryKey: history.keys.single,
    );
    await JourneyNotifications.syncReminders('a', [], now: due);
    final saved = await JourneyNotifications.reminders('a', now: due);
    expect(saved.values.single['read'], isTrue);
    expect(await JourneyNotifications.reminders('b', now: due), isEmpty);
  });

  testWidgets(
    'tapped Journey reminder stays in Notifications when reopened offline',
    (tester) async {
      final previous = AuthService.instance;
      var online = true;
      final now = DateTime.now();
      final auth =
          AuthService(
              client: MockClient((request) async {
                expect(request.method, isNot('DELETE'));
                if (!online) throw http.ClientException('offline');
                final rows = request.url.path.endsWith('/journey-reminders')
                    ? [
                        {
                          'id': 4,
                          'title': 'Passport pickup',
                          'note': 'Bring your receipt',
                          'remind_at_utc': now
                              .subtract(const Duration(minutes: 5))
                              .toUtc()
                              .toIso8601String(),
                        },
                        {
                          'id': 5,
                          'title': 'Future appointment',
                          'remind_at_utc': now
                              .add(const Duration(days: 1))
                              .toUtc()
                              .toIso8601String(),
                        },
                      ]
                    : [];
                return http.Response(jsonEncode({'data': rows}), 200);
              }),
            )
            ..token = 'session'
            ..user = {'id': 98};
      AuthService.instance = auth;
      addTearDown(() {
        AuthService.instance = previous;
        auth.dispose();
      });
      await tester.pumpWidget(
        const MaterialApp(home: Scaffold(body: HomeScreen())),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Notifications'));
      await tester.pumpAndSettle();
      expect(find.text('Journey reminders'), findsNothing);
      expect(find.text('Passport pickup'), findsOneWidget);
      expect(find.text('Bring your receipt'), findsOneWidget);
      expect(find.byTooltip('Upcoming reminders'), findsOneWidget);
      expect(find.text('Future appointment'), findsNothing);
      expect(find.text('Mark all as read'), findsOneWidget);

      await tester.tap(find.text('Passport pickup'));
      await tester.pumpAndSettle();
      expect(find.text('Mark all as read'), findsNothing);
      expect(find.text('Passport pickup'), findsOneWidget);
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();

      online = false;
      await tester.tap(find.byTooltip('Notifications'));
      await tester.pumpAndSettle();
      expect(find.text('Passport pickup'), findsOneWidget);
      await tester.tap(find.byTooltip('Upcoming reminders'));
      await tester.pumpAndSettle();
      expect(find.text('Future appointment'), findsOneWidget);
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      expect(find.text('Mark all as read'), findsNothing);
      await selectNotificationAction(tester, 'Mark as unread');
      expect(find.text('Mark all as read'), findsOneWidget);
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Notifications'));
      await tester.pumpAndSettle();
      expect(find.text('Mark all as read'), findsOneWidget);

      expect(find.byTooltip('Notification options'), findsNothing);
      await tester.tap(find.text('Passport pickup'));
      await tester.pumpAndSettle();
      await selectNotificationAction(tester, 'Delete');
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.text('Passport pickup'), findsOneWidget);
      await selectNotificationAction(tester, 'Delete');
      await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
      await tester.pumpAndSettle();
      expect(find.text('Passport pickup'), findsNothing);

      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      online = true;
      await tester.tap(find.byTooltip('Notifications'));
      await tester.pumpAndSettle();
      expect(find.text('Passport pickup'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:idireksyon_frontend/core/theme/app_theme.dart';
import 'package:idireksyon_frontend/features/home/home_screen.dart';
import 'package:idireksyon_frontend/features/home/notifications_screen.dart';
import 'package:idireksyon_frontend/features/roadmap/id_journey.dart';
import 'package:idireksyon_frontend/services/journey_notifications.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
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
    expect(entries['1']['read'], isFalse);
    await JourneyNotifications.markRead('account-a');
    entries = await JourneyNotifications.update('account-a', [
      journey,
    ], now: start.add(const Duration(days: 8)));
    expect(entries['1']['read'], isTrue);
    final other = await JourneyNotifications.update('account-b', [
      journey,
    ], now: start.add(const Duration(days: 8)));
    expect(other['1']['notified'], isFalse);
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
        ),
      ),
    );
    expect(find.text('Continue your Journey'), findsOneWidget);
    await tester.tap(find.text('Mark all as read'));
    await tester.pumpAndSettle();
    expect(marked, isTrue);
    expect(find.text('Mark all as read'), findsNothing);
  });
}

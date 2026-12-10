import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:idireksyon_frontend/core/auth/auth_service.dart';
import 'package:idireksyon_frontend/core/theme/app_theme.dart';
import 'package:idireksyon_frontend/features/profile/notification_settings_screen.dart';
import 'package:idireksyon_frontend/features/profile/profile_screen.dart';
import 'package:idireksyon_frontend/features/roadmap/id_journey.dart';
import 'package:idireksyon_frontend/services/journey_notifications.dart';
import 'package:idireksyon_frontend/services/notification_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('Profile opens notification settings on a narrow screen', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final previous = AuthService.instance;
    final auth = AuthService()
      ..token = 'session'
      ..user = {'id': 7, 'name': 'Resident'};
    AuthService.instance = auth;
    addTearDown(() {
      AuthService.instance = previous;
      auth.dispose();
    });
    await tester.pumpWidget(
      MaterialApp(theme: AppTheme.lightTheme, home: const ProfileScreen()),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Notification settings'),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(find.text('Notification settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Notification settings'));
    await tester.pumpAndSettle();
    expect(find.byType(NotificationSettingsScreen), findsOneWidget);
    expect(find.text('Journey check-ins'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('turning off check-ins suppresses new ones without changing another account', () async {
    final journey = IdJourney(id: 7, targetIds: ['Passport']);
    final start = DateTime.utc(2026, 1, 1);
    await JourneyNotifications.update('a', [journey], now: start);
    await NotificationPreferences.setJourneyCheckInsEnabled('a', false);
    var state = await JourneyNotifications.update('a', [
      journey,
    ], now: start.add(const Duration(days: 8)));
    expect(state['7']['notified'], false);
    expect(await NotificationPreferences.journeyCheckInsEnabled('b'), true);
    await NotificationPreferences.setJourneyCheckInsEnabled('a', true);
    state = await JourneyNotifications.update('a', [
      journey,
    ], now: start.add(const Duration(days: 8)));
    expect(state['7']['notified'], true);
  });

  for (final dark in [false, true]) {
    testWidgets('settings saves check-in preference dark=$dark', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(320, 640));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final previous = AuthService.instance;
      final auth = AuthService()
        ..token = 'session'
        ..user = {'id': 7};
      AuthService.instance = auth;
      addTearDown(() {
        AuthService.instance = previous;
        auth.dispose();
      });
      await tester.pumpWidget(
        MaterialApp(
          theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(2)),
            child: child!,
          ),
          home: const NotificationSettingsScreen(),
        ),
      );
      await tester.pumpAndSettle();
      final toggle = find.byType(SwitchListTile);
      expect(tester.widget<SwitchListTile>(toggle).value, true);
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      expect(tester.widget<SwitchListTile>(toggle).value, false);
      expect(
        await NotificationPreferences.journeyCheckInsEnabled(
          auth.offlineAccount!,
        ),
        false,
      );
      final phoneAlerts = find.text('Phone reminder alerts');
      await tester.scrollUntilVisible(phoneAlerts, 180);
      expect(phoneAlerts, findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}

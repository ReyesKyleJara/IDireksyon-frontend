import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

/// Phone scheduling is separate from the account copy saved by the API.
class JourneyReminderService {
  static final JourneyReminderService instance = JourneyReminderService();
  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  bool _initialized = false;
  static const _idsKey = 'journey_reminder_scheduled_ids';

  bool get supported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  Future<void> initialize() async {
    if (_initialized || !supported) return;
    tzdata.initializeTimeZones();
    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('ic_stat_reminder'),
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
      ),
    );
    _initialized = true;
  }

  Future<bool> requestPermission() async {
    if (!supported) return false;
    await initialize();
    if (defaultTargetPlatform == TargetPlatform.android) {
      final android = _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      final granted = await android?.requestNotificationsPermission();
      if (granted == false) return false;
      if (await android?.canScheduleExactNotifications() == false) {
        final exact = await android?.requestExactAlarmsPermission();
        if (exact != true) return false;
      }
      return true;
    }
    final ios = _plugin
        .resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin
        >();
    return await ios?.requestPermissions(
          alert: true,
          sound: true,
          badge: true,
        ) ==
        true;
  }

  DateTime _utc(dynamic raw) {
    final value = raw.toString();
    return DateTime.parse(
      value.endsWith('Z') || value.contains('+')
          ? value
          : '${value.replaceFirst(' ', 'T')}Z',
    ).toUtc();
  }

  Future<void> schedule(Map<String, dynamic> reminder) async {
    if (!supported) {
      throw StateError('Phone reminders are not supported on this device.');
    }
    await initialize();
    final id = reminder['id'] as int;
    final at = _utc(reminder['remind_at_utc']);
    if (!at.isAfter(DateTime.now().toUtc())) return;
    await _plugin.zonedSchedule(
      id: id,
      title: reminder['title'] as String,
      body: (reminder['note'] as String?)?.trim().isNotEmpty == true
          ? reminder['note'] as String
          : 'You have a date coming up in your Journey.',
      scheduledDate: tz.TZDateTime.from(at, tz.UTC),
      notificationDetails: const NotificationDetails(
        android: AndroidNotificationDetails(
          'journey_reminders',
          'Journey reminders',
          channelDescription: 'Dates you saved in your Journey',
          importance: Importance.high,
          priority: Priority.high,
        ),
        iOS: DarwinNotificationDetails(),
      ),
      androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
      payload: 'journey-reminder:$id',
    );
    final prefs = await SharedPreferences.getInstance();
    final ids = prefs.getStringList(_idsKey)?.toSet() ?? <String>{};
    ids.add('$id');
    await prefs.setStringList(_idsKey, ids.toList());
  }

  Future<void> cancel(int id) async {
    if (supported) {
      await initialize();
      await _plugin.cancel(id: id);
    }
    final prefs = await SharedPreferences.getInstance();
    final ids = prefs.getStringList(_idsKey)?.toSet() ?? <String>{};
    ids.remove('$id');
    await prefs.setStringList(_idsKey, ids.toList());
  }

  Future<void> cancelSaved() async {
    final prefs = await SharedPreferences.getInstance();
    final ids = prefs.getStringList(_idsKey) ?? [];
    if (supported) {
      await initialize();
      for (final value in ids) {
        final id = int.tryParse(value);
        if (id != null) await _plugin.cancel(id: id);
      }
    }
    await prefs.remove(_idsKey);
  }

  Future<void> reconcile(
    List<Map<String, dynamic>> reminders, {
    required bool Function() isCurrent,
  }) async {
    if (!supported) return;
    final prefs = await SharedPreferences.getInstance();
    final existing = prefs.getStringList(_idsKey) ?? [];
    final current = reminders.map((item) => '${item['id']}').toSet();
    for (final value in existing) {
      if (!isCurrent()) return;
      final id = int.tryParse(value);
      if (id != null && !current.contains(value)) await cancel(id);
    }
    for (final reminder in reminders) {
      if (!isCurrent()) return;
      try {
        await schedule(reminder);
        if (!isCurrent()) {
          await cancel(reminder['id'] as int);
          return;
        }
      } on Object {
        // Keep the account record; the device may need notification permission.
      }
    }
  }
}

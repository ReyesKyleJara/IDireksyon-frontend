import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../features/roadmap/id_journey.dart';
import 'journey_reminder_service.dart';
import 'notification_preferences.dart';

enum InboxAction { markRead, markUnread, delete }

/// Local check-ins and read status belong to one signed-in account on this phone.
class JourneyNotifications {
  static String key(String account) => 'journey_checkins_v1:$account';
  static String _reminderKey(String account) =>
      'journey_reminder_inbox_v1:$account';
  static final reminderChanges = ValueNotifier(0);
  static Future<void>? _reminderWrites;

  static Future<Map<String, dynamic>> _editReminders(
    String account,
    void Function(Map<String, dynamic>) edit, {
    DateTime? now,
    bool notify = true,
  }) async {
    final previous = _reminderWrites;
    final turn = Completer<void>();
    _reminderWrites = turn.future;
    try {
      if (previous != null) await previous;
      final prefs = await SharedPreferences.getInstance();
      final cacheKey = _reminderKey(account);
      final raw = prefs.getString(cacheKey);
      final state = raw == null
          ? <String, dynamic>{}
          : Map<String, dynamic>.from(jsonDecode(raw) as Map);
      final current = now ?? DateTime.now();
      void flagDue() {
        for (final entry in state.values) {
          final time = JourneyReminderService.parseTime(entry['remind_at']);
          if (time != null && !time.isAfter(current)) entry['notified'] = true;
        }
      }

      flagDue();
      edit(state);
      flagDue();
      final encoded = jsonEncode(state);
      if (encoded != (raw ?? '{}')) {
        if (!await prefs.setString(cacheKey, encoded)) {
          throw StateError('Could not save the reminder history.');
        }
        if (notify) reminderChanges.value++;
      }
      return state;
    } finally {
      if (identical(_reminderWrites, turn.future)) _reminderWrites = null;
      turn.complete();
    }
  }

  static void _rememberDate(
    Map<String, dynamic> state,
    Map<String, dynamic> row,
  ) {
    final id = row['id'];
    final title = row['title'];
    final time = JourneyReminderService.parseTime(row['remind_at_utc']);
    if (id is! int || title is! String || time == null) return;
    final instant = time.toUtc().toIso8601String();
    final key = '$id:$instant';
    state.removeWhere(
      (key, value) => value['id'] == id && value['notified'] != true,
    );
    final entry = state.putIfAbsent(
      key,
      () => {
        'id': id,
        'title': title,
        'note': row['note'] is String ? row['note'] : null,
        'remind_at': instant,
        'notified': false,
        'read': false,
      },
    );
    // Older inbox entries did not store the link. Reattach it on the next sync
    // without replacing their read state or their original notification copy.
    entry['journey_id'] ??= row['resident_journey_id'];
    entry['step_identity'] ??= row['step_identity'];
    if (row['scheduled_at_utc'] case final String date) {
      entry['scheduled_at'] ??= date;
    }
  }

  static Future<void> syncReminders(
    String account,
    List<Map<String, dynamic>> rows, {
    DateTime? now,
  }) => _editReminders(account, (state) {
    state.removeWhere((_, value) => value['notified'] != true);
    for (final row in rows) {
      _rememberDate(state, row);
    }
  }, now: now);

  static Future<void> rememberDate(String account, Map<String, dynamic> row) =>
      _editReminders(account, (state) => _rememberDate(state, row));

  static Future<void> forgetDate(String account, int id) => _editReminders(
    account,
    (state) => state.removeWhere(
      (_, entry) => entry['id'] == id && entry['notified'] != true,
    ),
  );

  static Future<Map<String, dynamic>> reminders(
    String account, {
    DateTime? now,
  }) => _editReminders(account, (_) {}, now: now, notify: false);

  static Future<void> markRemindersRead(String account, {String? entryKey}) =>
      _editReminders(account, (state) {
        for (final entry in state.entries) {
          if (entryKey == null || entry.key == entryKey) {
            _applyAction(entry.value, InboxAction.markRead);
          }
        }
      });

  static Future<void> changeReminder(
    String account,
    String entryKey,
    InboxAction action,
  ) => _editReminders(account, (state) {
    _applyAction(state[entryKey], action);
    if (action == InboxAction.delete && state[entryKey]?['dismissed'] == true) {
      // Keep the alert ID and step link for deduplication and phone taps.
      (state[entryKey] as Map)
        ..remove('title')
        ..remove('note')
        ..remove('scheduled_at');
    }
  });

  static void _applyAction(Object? entry, InboxAction action) {
    if (entry is! Map ||
        entry['notified'] != true ||
        entry['dismissed'] == true) {
      return;
    }
    switch (action) {
      case InboxAction.markRead:
        entry['read'] = true;
      case InboxAction.markUnread:
        entry['read'] = false;
      case InboxAction.delete:
        entry['dismissed'] = true;
    }
  }

  static Future<Map<String, dynamic>> update(
    String account,
    List<IdJourney> journeys, {
    DateTime? now,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final checkInsEnabled =
        await NotificationPreferences.journeyCheckInsEnabled(account);
    final current = (now ?? DateTime.now()).toUtc();
    final raw = prefs.getString(key(account));
    final state = raw == null
        ? <String, dynamic>{}
        : Map<String, dynamic>.from(jsonDecode(raw) as Map);
    final activeIds = <String>{};
    for (final journey in journeys) {
      if (journey.id == null) continue;
      final id = '${journey.id}';
      if (journey.isCompleted) {
        state.remove(id);
        continue;
      }
      activeIds.add(id);
      final identities = journey.completedStepIdentities.toList()..sort();
      final signature = jsonEncode([
        identities,
        journey.completedSteps,
        journey.completionProgress,
      ]);
      final old = state[id];
      if (old is! Map || old['signature'] != signature) {
        state[id] = {
          'signature': signature,
          'since': current.toIso8601String(),
          'read': false,
          'notified': false,
          'name': journey.targetIds.join(', '),
        };
        continue;
      }
      final entry = Map<String, dynamic>.from(old);
      final since = DateTime.tryParse(entry['since'] as String? ?? '');
      if (entry['notified'] != true &&
          checkInsEnabled &&
          since != null &&
          current.difference(since) >= const Duration(days: 7)) {
        entry['notified'] = true;
        entry['notified_at'] = current.toIso8601String();
      }
      state[id] = entry;
    }
    await prefs.setString(key(account), jsonEncode(state));
    return Map.fromEntries(
      state.entries.where((entry) => activeIds.contains(entry.key)),
    );
  }

  static Future<void> markRead(String account) =>
      _editCheckIns(account, (state) {
        for (final value in state.values) {
          _applyAction(value, InboxAction.markRead);
        }
      });

  static Future<void> changeCheckIn(
    String account,
    String entryKey,
    InboxAction action,
  ) => _editCheckIns(account, (state) => _applyAction(state[entryKey], action));

  static Future<void> _editCheckIns(
    String account,
    void Function(Map<String, dynamic>) edit,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(key(account));
    if (raw == null) return;
    final state = Map<String, dynamic>.from(jsonDecode(raw) as Map);
    edit(state);
    if (!await prefs.setString(key(account), jsonEncode(state))) {
      throw StateError('Could not save the check-in history.');
    }
  }
}

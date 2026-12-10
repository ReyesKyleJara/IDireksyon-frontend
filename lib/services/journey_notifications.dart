import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../features/roadmap/id_journey.dart';
import 'notification_preferences.dart';

/// Local check-ins and read status belong to one signed-in account on this phone.
class JourneyNotifications {
  static String key(String account) => 'journey_checkins_v1:$account';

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
      if (checkInsEnabled &&
          since != null &&
          current.difference(since) >= const Duration(days: 7)) {
        entry['notified'] = true;
      }
      state[id] = entry;
    }
    await prefs.setString(key(account), jsonEncode(state));
    return Map.fromEntries(
      state.entries.where((entry) => activeIds.contains(entry.key)),
    );
  }

  static Future<void> markRead(String account) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(key(account));
    if (raw == null) return;
    final state = Map<String, dynamic>.from(jsonDecode(raw) as Map);
    for (final value in state.values) {
      if (value is Map && value['notified'] == true) value['read'] = true;
    }
    await prefs.setString(key(account), jsonEncode(state));
  }
}

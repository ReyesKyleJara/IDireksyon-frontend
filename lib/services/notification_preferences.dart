import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Preferences are separate for each account on this device.
class NotificationPreferences {
  static final ValueNotifier<int> changes = ValueNotifier(0);

  static String _checkInKey(String account) =>
      'notification.checkins.v1:$account';

  static Future<bool> journeyCheckInsEnabled(String account) async =>
      (await SharedPreferences.getInstance()).getBool(_checkInKey(account)) ??
      true;

  static Future<void> setJourneyCheckInsEnabled(
    String account,
    bool enabled,
  ) async {
    final ok = await (await SharedPreferences.getInstance()).setBool(
      _checkInKey(account),
      enabled,
    );
    if (!ok) throw StateError('Could not save notification preference.');
    changes.value++;
  }
}

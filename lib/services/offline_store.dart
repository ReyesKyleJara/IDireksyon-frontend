import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Read-only snapshots. Personal journeys remain in secure storage and are
/// returned only to the account that saved them.
class OfflineStore {
  static const _catalogKey = 'offline.catalog.v1';
  static const _journeyKey = 'offline.journeys.v1';
  static const _secure = FlutterSecureStorage();
  static String _accountKey(String account) =>
      '$_journeyKey.${base64Url.encode(utf8.encode(account))}';

  static Future<Map<String, dynamic>?> catalog() async {
    final value = (await SharedPreferences.getInstance()).getString(
      _catalogKey,
    );
    return _decode(value);
  }

  static Future<void> saveCatalog(Map<String, dynamic> snapshot) async {
    if (!await (await SharedPreferences.getInstance()).setString(
      _catalogKey,
      jsonEncode(snapshot),
    )) {
      throw StateError('Could not save offline directory.');
    }
  }

  static Future<void> saveJourneys(
    String account,
    List<Map<String, dynamic>> rows, {
    bool Function()? isCurrent,
  }) async {
    if (isCurrent != null && !isCurrent()) return;
    await _secure.write(
      key: _accountKey(account),
      value: jsonEncode({
        'account': account,
        'updated': DateTime.now().toUtc().toIso8601String(),
        'rows': rows,
      }),
    );
    if (isCurrent != null && !isCurrent()) {
      await _secure.delete(key: _accountKey(account));
    }
  }

  static Future<Map<String, dynamic>?> journeys(String account) async {
    final value = _decode(await _secure.read(key: _accountKey(account)));
    return value?['account'] == account ? value : null;
  }

  static Future<void> clearJourneys([String? account]) async {
    if (account != null) {
      await _secure.delete(key: _accountKey(account));
    }
    await _secure.delete(key: _journeyKey);
  }

  static Map<String, dynamic>? _decode(String? value) {
    if (value == null) return null;
    try {
      final decoded = jsonDecode(value);
      return decoded is Map<String, dynamic> ? decoded : null;
    } on FormatException {
      return null;
    }
  }
}

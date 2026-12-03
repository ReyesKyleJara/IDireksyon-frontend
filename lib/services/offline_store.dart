import 'dart:convert';
import 'dart:async';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'offline_preparation.dart';

/// Cached snapshots and pending preparation changes. Personal journeys remain
/// in secure storage and are returned only to the account that saved them.
class OfflineStore {
  static Future<void>? _writes;
  static Future<T> _serial<T>(Future<T> Function() action) {
    final previous = _writes;
    final released = Completer<void>();
    _writes = released.future;
    return (() async {
      try {
        if (previous != null) await previous;
        return await action();
      } finally {
        if (identical(_writes, released.future)) _writes = null;
        released.complete();
      }
    })();
  }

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
  }) => _serial(() async {
    if (isCurrent != null && !isCurrent()) return;
    final pending =
        (await journeys(account))?['pending_preparations'] as List? ?? [];
    var projected = rows;
    for (final action in pending.whereType<Map>()) {
      projected = projected
          .map((row) => projectPreparation(row, action))
          .toList();
    }
    await _secure.write(
      key: _accountKey(account),
      value: jsonEncode({
        'account': account,
        'updated': DateTime.now().toUtc().toIso8601String(),
        'rows': projected,
        'pending_preparations': pending,
      }),
    );
    if (isCurrent != null && !isCurrent()) {
      await _secure.delete(key: _accountKey(account));
    }
  });

  static Future<Map<String, dynamic>> queuePreparation(
    String account,
    int journeyId,
    Map<String, dynamic> resolution, {
    bool Function()? isCurrent,
  }) => _serial(() async {
    if (isCurrent != null && !isCurrent()) throw StateError('Session changed');
    final snapshot = await journeys(account);
    if (snapshot == null)
      throw StateError('Open this journey while connected first.');
    final action = {'journey_id': journeyId, 'resolution': resolution};
    final rows = (snapshot['rows'] as List)
        .cast<Map>()
        .map(
          (row) => projectPreparation(Map<String, dynamic>.from(row), action),
        )
        .toList();
    final result = rows.where((row) => row['id'] == journeyId).firstOrNull;
    if (result == null)
      throw StateError('Open this journey while connected first.');
    final pending = List<dynamic>.from(
      snapshot['pending_preparations'] as List? ?? [],
    );
    // Preserve operation order: a response-lost retry remains idempotent.
    pending.add(action);
    if (isCurrent != null && !isCurrent()) throw StateError('Session changed');
    await _secure.write(
      key: _accountKey(account),
      value: jsonEncode({
        ...snapshot,
        'rows': rows,
        'pending_preparations': pending,
      }),
    );
    return result;
  });

  static Future<void> acknowledgePreparation(String account) =>
      _serial(() async {
        final snapshot = await journeys(account);
        if (snapshot == null) return;
        final pending = List<dynamic>.from(
          snapshot['pending_preparations'] as List? ?? [],
        );
        if (pending.isNotEmpty) pending.removeAt(0);
        await _secure.write(
          key: _accountKey(account),
          value: jsonEncode({...snapshot, 'pending_preparations': pending}),
        );
      });

  static Future<Map<String, dynamic>?> journeys(String account) async {
    final value = _decode(await _secure.read(key: _accountKey(account)));
    return value?['account'] == account ? value : null;
  }

  static Future<void> clearJourneys([String? account]) => _serial(() async {
    if (account != null) {
      await _secure.delete(key: _accountKey(account));
    }
    await _secure.delete(key: _journeyKey);
  });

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

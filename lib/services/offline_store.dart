import 'dart:convert';
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'offline_preparation.dart';
import 'offline_completion.dart';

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
    return value == null ? null : compute(_decode, value);
  }

  static Future<void> saveCatalog(Map<String, dynamic> snapshot) async {
    final encoded = await compute(jsonEncode, snapshot);
    if (!await (await SharedPreferences.getInstance()).setString(
      _catalogKey,
      encoded,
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
      projected = projected.map((row) {
        final result = action['completion'] is Map
            ? projectCompletion(row, action)
            : projectPreparation(row, action);
        if (result['id'] == action['journey_id']) result['pending_sync'] = true;
        return result;
      }).toList();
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
    if (isCurrent != null && !isCurrent() && pending.isEmpty) {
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
    if (snapshot == null) {
      throw StateError('Open this journey while connected first.');
    }
    final action = {'journey_id': journeyId, 'resolution': resolution};
    final rows = (snapshot['rows'] as List)
        .cast<Map>()
        .map(
          (row) => projectPreparation(Map<String, dynamic>.from(row), action),
        )
        .toList();
    final result = rows.where((row) => row['id'] == journeyId).firstOrNull;
    if (result == null) {
      throw StateError('Open this journey while connected first.');
    }
    result['pending_sync'] = true;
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
        final pendingIds = pending
            .whereType<Map>()
            .map((item) => item['journey_id'])
            .toSet();
        final rows = (snapshot['rows'] as List? ?? []).map((item) {
          final row = Map<String, dynamic>.from(item as Map);
          row['pending_sync'] = pendingIds.contains(row['id']);
          return row;
        }).toList();
        await _secure.write(
          key: _accountKey(account),
          value: jsonEncode({
            ...snapshot,
            'rows': rows,
            'pending_preparations': pending,
          }),
        );
      });

  static Future<Map<String, dynamic>> queueCompletion(
    String account,
    int journeyId,
    Map<String, dynamic> completion, {
    bool Function()? isCurrent,
  }) => _serial(() async {
    if (isCurrent != null && !isCurrent()) throw StateError('Session changed');
    final snapshot = await journeys(account);
    if (snapshot == null || snapshot['rows'] is! List) {
      throw StateError('Open this journey while connected first.');
    }
    final action = {
      'journey_id': journeyId,
      'completion': completion,
      'created_at': DateTime.now().toUtc().toIso8601String(),
    };
    final rows = (snapshot['rows'] as List)
        .cast<Map>()
        .map((row) => projectCompletion(Map<String, dynamic>.from(row), action))
        .toList();
    final result = rows.where((row) => row['id'] == journeyId).firstOrNull;
    if (result == null) {
      throw StateError('Open this journey while connected first.');
    }
    final pending = List<dynamic>.from(
      snapshot['pending_preparations'] as List? ?? [],
    );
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

  static Future<void> cacheServerJourney(
    String account,
    Map<String, dynamic> saved, {
    required bool Function() isCurrent,
  }) => _serial(() async {
    if (!isCurrent()) return;
    final snapshot = await journeys(account);
    final oldRows = snapshot?['rows'];
    if (snapshot == null || oldRows is! List) return;
    var projected = saved;
    try {
      for (final action
          in (snapshot['pending_preparations'] as List? ?? [])
              .whereType<Map>()) {
        if (action['journey_id'] != saved['id']) continue;
        projected = action['completion'] is Map
            ? projectCompletion(projected, action)
            : projectPreparation(projected, action);
        projected['pending_sync'] = true;
      }
    } on FormatException {
      // Keep the previous local snapshot until the pending action is reviewed.
      return;
    }
    final rows = oldRows.map((item) {
      final row = Map<String, dynamic>.from(item as Map);
      return row['id'] == saved['id'] ? projected : row;
    }).toList();
    if (!isCurrent()) return;
    await _secure.write(
      key: _accountKey(account),
      value: jsonEncode({
        ...snapshot,
        'updated': DateTime.now().toUtc().toIso8601String(),
        'rows': rows,
      }),
    );
  });

  static Future<Map<String, dynamic>?> journeys(String account) async {
    final value = _decode(await _secure.read(key: _accountKey(account)));
    return value?['account'] == account ? value : null;
  }

  static Future<void> discardPendingAfterReview(
    String account,
    List<Map<String, dynamic>> serverRows,
    String expectedActions, {
    required bool Function() isCurrent,
  }) => _serial(() async {
    if (!isCurrent()) throw StateError('Session changed');
    final current = await journeys(account);
    final actions = current?['pending_preparations'] as List? ?? [];
    if (jsonEncode(actions) != expectedActions) {
      throw StateError('Saved changes changed. Review them again.');
    }
    await _secure.write(
      key: _accountKey(account),
      value: jsonEncode({
        'account': account,
        'updated': DateTime.now().toUtc().toIso8601String(),
        'rows': serverRows,
        'pending_preparations': [],
      }),
    );
  });

  static Future<void> clearJourneys([
    String? account,
    bool preservePending = false,
  ]) => _serial(() async {
    if (account != null) {
      final pending = preservePending
          ? ((await journeys(account))?['pending_preparations'] as List? ?? [])
          : [];
      if (pending.isEmpty) await _secure.delete(key: _accountKey(account));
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

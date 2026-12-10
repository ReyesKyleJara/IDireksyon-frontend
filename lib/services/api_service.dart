import 'dart:convert';
import 'dart:async';

import 'package:flutter/foundation.dart';

import '../core/api_config.dart';
import '../models/government_id.dart';
import 'offline_store.dart';

import 'package:http/http.dart' as http;

class ApiService {
  static final String baseUrl = ApiConfig.baseUrl;
  static final ValueNotifier<bool> usingOfflineCatalog = ValueNotifier(false);
  static final ValueNotifier<int> offlineCatalogRevision = ValueNotifier(0);
  static Future<void>? _directoryRefresh;
  static DateTime? _lastAttempt;
  static final _pendingReads = <String, Future<dynamic>>{};

  /// Keep a complete snapshot in the background without repeating expensive
  /// downloads on every screen build. Failures leave the last copy untouched.
  static Future<void> refreshOfflineDirectory({http.Client? client}) {
    final pending = _directoryRefresh;
    if (pending != null) return pending;
    final now = DateTime.now();
    if (_lastAttempt != null &&
        now.difference(_lastAttempt!) < const Duration(minutes: 5)) {
      return Future.value();
    }
    _lastAttempt = now;
    final work = () async {
      try {
        final saved = await OfflineStore.catalog();
        final updated = DateTime.tryParse('${saved?['updated']}');
        if (!usingOfflineCatalog.value &&
            saved?['source'] == baseUrl &&
            updated != null &&
            now.difference(updated.toLocal()) < const Duration(hours: 6)) {
          return;
        }
        await downloadDirectory(client: client);
      } catch (_) {
        // Online browsing must remain available even if background caching fails.
      }
    }();
    _directoryRefresh = work;
    work.whenComplete(() => _directoryRefresh = null);
    return work;
  }

  static Future<dynamic> _get(
    String path, {
    http.Client? client,
    bool allowOffline = true,
  }) async {
    try {
      if (client != null) return await _read(path, client);
      return await _pendingReads.putIfAbsent(path, () async {
        final activeClient = http.Client();
        try {
          return await _read(path, activeClient);
        } finally {
          activeClient.close();
          _pendingReads.remove(path);
        }
      });
    } on http.ClientException {
      if (!allowOffline) rethrow;
      return _offline(path);
    } on TimeoutException {
      if (!allowOffline) rethrow;
      return _offline(path);
    }
  }

  static Future<dynamic> _read(String path, http.Client activeClient) async {
    final response = await activeClient
        .get(
          Uri.parse('$baseUrl/$path'),
          headers: {'Accept': 'application/json'},
        )
        .timeout(const Duration(seconds: 20));
    if (response.statusCode != 200) {
      throw Exception('Unable to load Government ID information.');
    }
    final body = jsonDecode(utf8.decode(response.bodyBytes));
    if (body is! Map<String, dynamic> || !body.containsKey('data')) {
      throw const FormatException('Invalid Government ID response');
    }
    return body['data'];
  }

  static Future<dynamic> _offline(String path) async {
    final snapshot = await OfflineStore.catalog();
    final records = snapshot?['records'];
    if (snapshot?['source'] != baseUrl ||
        records is! Map ||
        !records.containsKey(path)) {
      throw Exception('Connect to the internet to load this item.');
    }
    usingOfflineCatalog.value = true;
    return records[path];
  }

  /// Fetches a complete snapshot before replacing the previous download.
  static Future<void> downloadDirectory({http.Client? client}) async {
    final records = <String, dynamic>{};
    final images = <String, String>{};
    final activeClient = client ?? http.Client();
    try {
      for (final type in ['government-ids', 'documents']) {
        final list = await _get(
          type,
          client: activeClient,
          allowOffline: false,
        );
        if (list is! List) throw const FormatException('Invalid directory');
        records[type] = list;
        for (final item in list) {
          if (item is! Map || item['id'] is! int) {
            throw const FormatException('Invalid directory item');
          }
          final path = '$type/${item['id']}';
          final detail = await _get(
            path,
            client: activeClient,
            allowOffline: false,
          );
          if (detail is! Map) {
            throw const FormatException('Invalid directory detail');
          }
          records[path] = detail;
          final imagePath = detail['image_url'];
          if (imagePath is String && imagePath.trim().isNotEmpty) {
            final uri = Uri.parse(baseUrl).resolve(imagePath);
            final image = await activeClient
                .get(uri)
                .timeout(const Duration(seconds: 20));
            if (image.statusCode != 200) {
              throw Exception('Could not download an image.');
            }
            images[uri.toString()] = base64Encode(image.bodyBytes);
          }
        }
      }
      await OfflineStore.saveCatalog({
        'source': baseUrl,
        'updated': DateTime.now().toUtc().toIso8601String(),
        'records': records,
        'images': images,
      });
      offlineCatalogRevision.value++;
    } finally {
      if (client == null) activeClient.close();
    }
  }

  static Future<List<GovernmentIdDetails>> getGovernmentIds({
    http.Client? client,
  }) async {
    final data = await _get('government-ids', client: client);
    if (data is! List) throw const FormatException('Invalid ID directory');
    return data
        .map((row) => GovernmentIdDetails.fromJson(row as Map<String, dynamic>))
        .toList();
  }

  static Future<GovernmentIdDetails> getGovernmentId(
    int id, {
    http.Client? client,
  }) async {
    final data = await _get('government-ids/$id', client: client);
    if (data is! Map<String, dynamic>) {
      throw const FormatException('Invalid ID detail');
    }
    return GovernmentIdDetails.fromJson(data);
  }

  static Future<List<GovernmentIdDetails>> getDocuments({
    http.Client? client,
  }) async {
    final data = await _get('documents', client: client);
    if (data is! List) {
      throw const FormatException('Invalid document directory');
    }
    return data
        .map(
          (row) => GovernmentIdDetails.fromJson({
            ...Map<String, dynamic>.from(row),
            'record_type': 'document',
          }),
        )
        .toList();
  }

  static Future<GovernmentIdDetails> getDocument(
    int id, {
    http.Client? client,
  }) async {
    final data = await _get('documents/$id', client: client);
    if (data is! Map<String, dynamic>) {
      throw const FormatException('Invalid document detail');
    }
    return GovernmentIdDetails.fromJson({...data, 'record_type': 'document'});
  }

  static Future<Map<String, dynamic>> checkHealth() async {
    final response = await http.get(
      Uri.parse('$baseUrl/health'),
      headers: {'Accept': 'application/json'},
    );

    if (response.statusCode == 200) {
      return jsonDecode(response.body);
    } else {
      throw Exception(
        'Failed to connect to backend. Status: ${response.statusCode}',
      );
    }
  }
}

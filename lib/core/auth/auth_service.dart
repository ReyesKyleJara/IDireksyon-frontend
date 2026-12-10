import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../api_config.dart';
import 'device_app_lock.dart';
import 'session_store.dart';
import '../../models/roadmap_plan.dart';
import '../../services/application_preparation.dart';
import '../../services/offline_store.dart';
import '../../services/journey_reminder_service.dart';
import '../../services/journey_notifications.dart';

class AuthException implements Exception {
  const AuthException(
    this.message, {
    this.fieldErrors = const {},
    this.retryAfterSeconds,
    this.connectionFailure = false,
    this.httpStatus,
    this.pendingSyncConflict = false,
  });

  final String message;
  final int? retryAfterSeconds;
  final bool connectionFailure;
  final int? httpStatus;
  final bool pendingSyncConflict;
  final Map<String, String> fieldErrors;

  String? field(String name) => fieldErrors[name];
}

class AuthService extends ChangeNotifier {
  AuthService({
    http.Client? client,
    String? baseUrl,
    SessionStore? sessionStore,
  }) : _client = client ?? http.Client(),
       sessionStore = sessionStore ?? SessionStore(),
       baseUrl = baseUrl == null || baseUrl.trim().isEmpty
           ? ApiConfig.baseUrl
           : baseUrl.trim().replaceAll(RegExp(r'/+$'), '');

  static AuthService instance = AuthService();

  final http.Client _client;

  String baseUrl;

  final SessionStore sessionStore;
  DateTime? _expiresAt;
  bool _appLockEnabled = false;

  bool get appLockEnabled => _appLockEnabled;
  static const lockedStartupRoute = '/app-lock';

  // Mirrors ResidentAuthController::session(): tokens expire after 30 days.
  // This local upper bound also avoids restoring an expired token offline.
  static const _sessionLifetime = Duration(days: 30);
  String? token;
  int inventoryRevision = 0;
  int preparationRevision = 0;
  // Automatic walkthroughs belong only to the current registration session.
  bool isRegistrationSession = false;
  Map<String, dynamic>? _user;

  Map<String, dynamic>? get user => _user;
  String? get offlineAccount {
    final id = _user?['id'];
    return token == null || id == null ? null : '$baseUrl|$id';
  }

  // Notify mounted user-data widgets whenever a session response replaces it.
  set user(Map<String, dynamic>? value) {
    _user = value;
    notifyListeners();
  }

  Future<String> startupRoute({
    bool deviceUnlocked = false,
    VoidCallback? onValidatingSavedSession,
  }) async {
    isRegistrationSession = false;
    final saved = await sessionStore.read();
    if (saved == null) {
      token = null;
      user = null;
      return await sessionStore.onboardingCompleted ? '/login' : '/onboarding';
    }
    if (!DateTime.now().toUtc().isBefore(saved.expiresAt)) {
      await _clearSession();
      return '/login';
    }
    final lockEnabled =
        DeviceAppLock.isMobile && await sessionStore.appLockEnabledFor(saved);
    if (lockEnabled && !deviceUnlocked) return lockedStartupRoute;

    _appLockEnabled = lockEnabled;
    token = saved.token;
    _expiresAt = saved.expiresAt;
    user = saved.user;
    onValidatingSavedSession?.call();
    return await validateSessionForUnlock() ? '/home' : '/login';
  }

  Future<void> setAppLockEnabled(bool enabled) async {
    final saved = await sessionStore.read();
    if (saved == null || saved.token != token) {
      throw const AuthException('Sign in again to change App Lock.');
    }
    await sessionStore.setAppLockEnabled(saved, enabled);
    if (token != saved.token) return;
    _appLockEnabled = enabled;
    notifyListeners();
  }

  Future<void> configureAppLock(String pin, bool biometrics) async {
    final saved = await sessionStore.read();
    if (saved == null || saved.token != token) {
      throw const AuthException('Sign in again to change App Lock.');
    }
    await sessionStore.setAppLockPin(saved, pin, biometrics);
    if (token != saved.token) return;
    _appLockEnabled = true;
    notifyListeners();
  }

  Future<String> verifyAppLockPin(String pin) async {
    final saved = await sessionStore.read();
    if (saved == null) return 'Sign in with your password.';
    return sessionStore.verifyPin(saved, pin);
  }

  Future<bool> appLockBiometricsEnabled() async {
    final saved = await sessionStore.read();
    return saved != null && await sessionStore.biometricsEnabled(saved);
  }

  Future<bool> appLockPinEnabled() async {
    final saved = await sessionStore.read();
    return saved != null && await sessionStore.appLockPinEnabled(saved);
  }

  Future<void> setAppLockBiometrics(bool enabled) async {
    final saved = await sessionStore.read();
    if (saved == null || saved.token != token || !_appLockEnabled) {
      throw const AuthException('Sign in again to change App Lock.');
    }
    await sessionStore.setAppLockBiometrics(saved, enabled);
    notifyListeners();
  }

  Future<void> signInWithPassword() async {
    final session = token ?? (await sessionStore.read())?.token;
    await _clearSession();
    if (session != null) {
      _post('logout', {}, sessionToken: session).ignore();
    }
  }

  /// Keep the existing offline session policy when the server cannot respond.
  Future<bool> validateSessionForUnlock() async {
    final session = token;
    if (session == null) return false;
    if (_sessionExpired) {
      await _clearSession();
      return false;
    }
    try {
      final response = await _client
          .get(
            Uri.parse('$baseUrl/auth/me'),
            headers: {
              'Accept': 'application/json',
              'Authorization': 'Bearer $session',
            },
          )
          .timeout(const Duration(seconds: 20));
      if (token != session) return false;
      if (response.statusCode == 401 || response.statusCode == 403) {
        await _clearSession();
        return false;
      }
      if (response.statusCode >= 200 && response.statusCode < 300) {
        final data = jsonDecode(response.body);
        if (data is Map<String, dynamic> &&
            data['user'] is Map<String, dynamic>) {
          await _cacheProfile(data['user'] as Map<String, dynamic>);
        }
      }
    } on TimeoutException {
      // A timeout does not invalidate the saved session.
    } on http.ClientException {
      // An offline resident can still open cached data after device unlock.
    } on FormatException {
      // A malformed response does not prove that the token is invalid.
    }
    if (token != session) return false;
    if (_sessionExpired) {
      await _clearSession();
      return false;
    }
    return true;
  }

  bool get _sessionExpired {
    final expiresAt = _expiresAt;
    return expiresAt != null && !DateTime.now().toUtc().isBefore(expiresAt);
  }

  /// Refresh visible profile data without discarding the current offline session.
  Future<void> refreshProfile() async {
    final session = token;
    if (session == null) return;
    try {
      final response = await _client
          .get(
            Uri.parse('$baseUrl/auth/me'),
            headers: {
              'Accept': 'application/json',
              'Authorization': 'Bearer $session',
            },
          )
          .timeout(const Duration(seconds: 20));
      if (token != session || response.statusCode != 200) return;
      final data = jsonDecode(response.body);
      if (data is Map<String, dynamic> &&
          data['user'] is Map<String, dynamic>) {
        user = data['user'] as Map<String, dynamic>;
      }
    } on Object {
      // Keep the current profile available when refresh is unavailable.
    }
  }

  Future<void> _clearSession({bool preservePending = true}) async {
    isRegistrationSession = false;
    final account = offlineAccount;
    // Invalidate in-flight downloads before any asynchronous cleanup begins.
    token = null;
    try {
      try {
        await JourneyReminderService.instance.cancelSaved();
      } on Object {
        // Session cleanup must still proceed if the notification service fails.
      }
      await sessionStore.clear();
      await OfflineStore.clearJourneys(account, preservePending);
    } catch (_) {
      throw const AuthException(
        'Could not clear the saved session. Please try again.',
      );
    } finally {
      token = null;
      _expiresAt = null;
      _appLockEnabled = false;
      user = null;
    }
  }

  Future<void> _cacheProfile(Map<String, dynamic> profile) async {
    final session = token;
    if (session != null) {
      try {
        await sessionStore.save(
          SavedSession(
            session,
            profile,
            _expiresAt ?? DateTime.now().toUtc().add(_sessionLifetime),
          ),
        );
      } catch (_) {
        throw const AuthException(
          'Could not save your session securely. Please try again.',
        );
      }
    }
    user = profile;
  }

  Future<Map<String, dynamic>> getRequirementPreparation(
    String recordType,
    int recordId,
  ) => _requirementPreparation(recordType, recordId);

  Future<Map<String, dynamic>> saveRequirementPreparation(
    String recordType,
    int recordId,
    int itemId,
    bool prepared, {
    bool addToInventory = false,
  }) => _requirementPreparation(
    recordType,
    recordId,
    change: {
      'item_id': itemId,
      'prepared': prepared,
      'add_to_inventory': addToInventory,
    },
  );

  Future<Map<String, dynamic>> _requirementPreparation(
    String recordType,
    int recordId, {
    Map<String, dynamic>? change,
  }) async {
    final session = token;
    if (session == null) throw const AuthException('Please sign in again.');
    if (!['government_id', 'document'].contains(recordType) || recordId <= 0) {
      throw const AuthException('Invalid application.');
    }
    final uri = Uri.parse(
      '$baseUrl/auth/requirement-preparation/$recordType/$recordId',
    );
    final headers = {
      'Accept': 'application/json',
      'Authorization': 'Bearer $session',
      'Content-Type': 'application/json',
    };
    try {
      final response =
          await (change == null
                  ? _client.get(uri, headers: headers)
                  : _client.put(
                      uri,
                      headers: headers,
                      body: jsonEncode(change),
                    ))
              .timeout(const Duration(seconds: 20));
      if (token != session) {
        throw const AuthException(
          'Your session changed. Please reload this checklist.',
        );
      }
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw const AuthException(
          'Could not save or load your checklist. Please try again.',
        );
      }
      final body = jsonDecode(response.body);
      if (body is! Map<String, dynamic> ||
          body['data'] is! Map<String, dynamic>) {
        throw const FormatException();
      }
      final data = body['data'] as Map<String, dynamic>;
      if (data['record_type'] != recordType || data['record_id'] != recordId) {
        throw const FormatException();
      }
      ApplicationPreparation.fromJson(data);
      if (change != null) {
        final rows = data['items'] as List;
        if (!rows.any(
          (row) =>
              row['item_id'] == change['item_id'] &&
              row['prepared'] == change['prepared'],
        )) {
          throw const FormatException();
        }
        preparationRevision++;
        if (data['inventory_updated'] == true) inventoryRevision++;
        notifyListeners();
      }
      return data;
    } on TimeoutException {
      throw const AuthException(
        'The connection timed out. Please reload and try again.',
      );
    } on http.ClientException {
      throw const AuthException(
        'Cannot connect to the server. Please try again.',
      );
    } on FormatException {
      throw const AuthException(
        'The server returned an unexpected checklist response.',
      );
    }
  }

  Future<void> login(String identifier, String password) => _authenticate(
    'login',
    {'identifier': identifier.trim(), 'password': password},
  );

  Future<void> logout() async {
    final session = token;
    // Clear locally before waiting for the network, so closing the app during
    // a slow logout cannot restore the session on the next launch.
    await _clearSession(preservePending: true);
    if (session != null) {
      await _post('logout', {}, sessionToken: session);
    }
  }

  /// Signs out of this device without waiting for the network. The server is
  /// told in the background; if that fails, the resident stays signed out.
  Future<void> logoutWithoutWaiting() async {
    final session = token;
    await _clearSession(preservePending: true);
    if (session != null) {
      _post('logout', {}, sessionToken: session).ignore();
    }
  }

  // Deletion failures must leave the resident signed in.
  Future<void> deleteAccount({required String password}) async {
    final session = token;
    if (session == null) throw const AuthException('Please sign in again.');
    final result = await _post('account/delete', {'password': password});
    if (result['message'] != 'Account deleted.') {
      throw const AuthException(
        'The server returned an unexpected deletion response.',
      );
    }
    if (token != session) {
      throw const AuthException(
        'Your session changed. Please reload before continuing.',
      );
    }
    await _clearSession(preservePending: false);
  }

  Future<String> sendPasswordResetEmail(String email) async {
    final data = await _post('forgot-password', {'email': email.trim()});
    final message = data['message'];
    if (message is! String || message.trim().isEmpty) {
      throw const AuthException('The server returned an unexpected response.');
    }
    return message;
  }

  Future<RoadmapPlan> roadmapPlan(
    List<int> targets, {
    List<int> documentTargets = const [],
    Map<String, dynamic>? resolution,
    bool startFresh = false,
  }) async {
    if (token == null) throw const AuthException('Please sign in again.');
    final response = await _post('roadmap-plan', {
      'target_government_id_ids': targets,
      if (documentTargets.isNotEmpty) 'target_document_ids': documentTargets,
      'resolution': ?resolution,
      if (startFresh) 'start_fresh': true,
    });
    try {
      final plan = RoadmapPlan.fromJson(
        Map<String, dynamic>.from(response['data'] as Map),
      );
      if (!listEquals(plan.targetIds, targets) ||
          !listEquals(plan.targetDocumentIds, documentTargets)) {
        throw const FormatException();
      }
      _preparationResolved(resolution);
      return plan;
    } catch (_) {
      throw const AuthException(
        'The server returned an unexpected ID journey response.',
      );
    }
  }

  Future<void> register({
    String? emailVerificationToken,
    required String contact,
    required bool usePhone,
    required String password,
    required String confirmation,
    required bool accepted,
  }) => _authenticate('register', {
    'email_verification_token': emailVerificationToken,
    usePhone ? 'phone' : 'email': contact.trim(),
    'password': password,
    'password_confirmation': confirmation,
    'terms_accepted': accepted,
  });

  final Map<String, DateTime> _signupResendAt = {};

  int signupResendSeconds(String email) {
    final deadline = _signupResendAt[email.trim().toLowerCase()];
    if (deadline == null) return 0;
    final seconds = (deadline.difference(DateTime.now()).inMilliseconds / 1000)
        .ceil();
    return seconds > 0 ? seconds : 0;
  }

  String _signupCooldownMessage(int seconds) =>
      'A code was already requested. You can resend in ${seconds}s.';

  Future<String> sendSignupEmailCode(String email) async {
    final key = email.trim().toLowerCase();
    final remaining = signupResendSeconds(key);
    if (remaining > 0) {
      throw AuthException(
        _signupCooldownMessage(remaining),
        retryAfterSeconds: remaining,
      );
    }
    try {
      final data = await _post('email-verification/send', {'email': key});
      final id = data['challenge_id'];
      if (id is! String) {
        throw const AuthException(
          'The server returned an unexpected response.',
        );
      }
      final seconds = (data['resend_after'] as num?)?.toInt() ?? 60;
      _signupResendAt[key] = DateTime.now().add(Duration(seconds: seconds));
      return id;
    } on AuthException catch (error) {
      final seconds = error.retryAfterSeconds;
      if (seconds != null) {
        _signupResendAt[key] = DateTime.now().add(Duration(seconds: seconds));
      }
      rethrow;
    }
  }

  Future<String> verifySignupEmailCode(String challengeId, String code) async {
    final data = await _post('email-verification/verify', {
      'challenge_id': challengeId,
      'code': code.trim(),
    });
    final proof = data['email_verification_token'];
    if (proof is! String) {
      throw const AuthException('The server returned an unexpected response.');
    }
    return proof;
  }

  Future<void> _authenticate(String path, Map<String, dynamic> body) async {
    final issuedAt = DateTime.now().toUtc();
    final data = await _post(path, body);

    final newToken = data['token'];
    final newUser = data['user'];

    if (newToken is! String ||
        newToken.trim().isEmpty ||
        newUser is! Map<String, dynamic>) {
      throw const AuthException('The server returned an unexpected response.');
    }

    final expiresAt = issuedAt.add(_sessionLifetime);
    try {
      await sessionStore.completeOnboarding();
      await sessionStore.save(SavedSession(newToken, newUser, expiresAt));
    } catch (_) {
      throw const AuthException(
        'Could not save your session securely. Please try again.',
      );
    }
    _appLockEnabled = false;
    isRegistrationSession = path == 'register';
    _expiresAt = expiresAt;
    token = newToken;
    user = newUser;
  }

  Future<void> saveProfileSetup({
    required String name,
    required String dateOfBirth,
    required int barangayId,
    required List<int> governmentIdIds,
    required List<int> documentIds,
  }) async {
    if (token == null) {
      throw const AuthException('Please sign in again.');
    }

    final data = await _post('profile-setup', {
      'name': name.trim(),
      'date_of_birth': dateOfBirth,
      'barangay_id': barangayId,
      'government_id_ids': governmentIdIds,
      'document_ids': documentIds,
    });

    final profile = data['user'];

    if (profile is! Map<String, dynamic>) {
      throw const AuthException('The server returned an unexpected response.');
    }

    await _cacheProfile(profile);
  }

  Future<Map<String, dynamic>> _post(
    String path,
    Map<String, dynamic> body, {
    String? sessionToken,
  }) async {
    final bearerToken = sessionToken ?? token;
    try {
      final response = await _client
          .post(
            Uri.parse('${baseUrl.replaceAll(RegExp(r'/$'), '')}/auth/$path'),
            headers: {
              'Accept': 'application/json',
              'Content-Type': 'application/json',
              if (path != 'login' && path != 'register' && bearerToken != null)
                'Authorization': 'Bearer $bearerToken',
            },
            body: jsonEncode(body),
          )
          .timeout(const Duration(seconds: 20));

      if (response.statusCode >= 500) {
        throw const AuthException(
          'The server is unavailable. Please try again.',
        );
      }

      if (response.statusCode == 429) {
        Map<String, dynamic>? cooldown;
        try {
          final decoded = jsonDecode(response.body);
          if (decoded is Map<String, dynamic>) cooldown = decoded;
        } on FormatException {
          // A proxy may return a non-JSON response; still honor Retry-After.
        }
        final seconds =
            int.tryParse('${cooldown?['remaining_seconds']}') ??
            int.tryParse(response.headers['retry-after'] ?? '');
        throw AuthException(
          path == 'email-verification/send' && seconds != null
              ? (cooldown?['message']?.toString() ??
                    _signupCooldownMessage(seconds))
              : 'Too many attempts. Please wait a minute and try again.',
          retryAfterSeconds: seconds,
        );
      }

      final decoded = jsonDecode(response.body);

      if (decoded is! Map<String, dynamic>) {
        throw const FormatException();
      }

      final data = Map<String, dynamic>.from(decoded);

      if (response.statusCode < 200 || response.statusCode >= 300) {
        final fieldErrors = <String, String>{};

        final errors = data['errors'];

        if (errors is Map) {
          for (final entry in errors.entries) {
            final key = entry.key.toString();
            final value = entry.value;

            if (value is List && value.isNotEmpty) {
              fieldErrors[key] = value.first.toString();
            } else if (value is String && value.isNotEmpty) {
              fieldErrors[key] = value;
            }
          }
        }

        final message = fieldErrors.isNotEmpty
            ? fieldErrors.values.first
            : data['message']?.toString() ??
                  'Unable to complete the request. Please try again.';

        throw AuthException(message, fieldErrors: fieldErrors);
      }

      return data;
    } on TimeoutException {
      throw const AuthException('The connection timed out. Please try again.');
    } on http.ClientException {
      throw const AuthException(
        'Cannot connect to the server. Check your connection and try again.',
      );
    } on FormatException {
      throw const AuthException('The server returned an unexpected response.');
    }
  }

  Future<void> updateAccount({
    required String name,
    required String contact,
    required bool usePhone,
    int? barangayId,
    String? dateOfBirth,
  }) async {
    if (token == null) {
      throw const AuthException('Please sign in again.');
    }

    final data = await _post('account', {
      'name': name.trim(),
      'barangay_id': ?barangayId,
      'date_of_birth': ?dateOfBirth,
      usePhone ? 'phone' : 'email': contact.trim(),
    });

    final profile = data['user'];

    if (profile is! Map<String, dynamic>) {
      throw const AuthException('The server returned an unexpected response.');
    }

    await _cacheProfile(profile);
  }

  Future<void> updatePassword({
    required String current,
    required String password,
    required String confirmation,
  }) async {
    if (token == null) {
      throw const AuthException('Please sign in again.');
    }

    await _post('password', {
      'current_password': current,
      'password': password,
      'password_confirmation': confirmation,
    });
  }

  Future<List<Map<String, dynamic>>> getJourneys() async {
    final session = token;
    final account = offlineAccount;
    await syncPreparedItems();
    if (token != session || offlineAccount != account) {
      throw const AuthException('Your session changed. Please try again.');
    }
    return getServerJourneys();
  }

  Future<List<Map<String, dynamic>>> getServerJourneys() async {
    final response = await _journeyRequest('GET', 'journeys');
    final data = response['data'];
    if (data is! List) {
      throw const AuthException('The server returned unexpected journey data.');
    }
    if (data.any((item) => item is! Map)) {
      throw const AuthException('The server returned unexpected journey data.');
    }
    return data.map((item) => Map<String, dynamic>.from(item as Map)).toList();
  }

  Future<void>? _preparationSync;
  String? _preparationSyncSession;

  Future<void> syncPreparedItems() async {
    final session = token;
    final previous = _preparationSync;
    final previousSession = _preparationSyncSession;
    if (previous != null) {
      try {
        await previous;
      } catch (_) {
        if (session == previousSession) rethrow;
      }
      if (token == session && session != null) await syncPreparedItems();
      return;
    }
    final current = _syncPreparedItems();
    _preparationSync = current;
    _preparationSyncSession = session;
    try {
      await current;
    } finally {
      if (identical(_preparationSync, current)) {
        _preparationSync = null;
        _preparationSyncSession = null;
      }
    }
  }

  Future<void> _syncPreparedItems() async {
    final account = offlineAccount;
    final session = token;
    if (account == null) return;
    while (offlineAccount == account && token == session) {
      final pending =
          (await OfflineStore.journeys(account))?['pending_preparations']
              as List? ??
          [];
      if (pending.isEmpty) return;
      final action = pending.first as Map;
      try {
        final completion = action['completion'];
        final response = await _journeyRequest(
          'PUT',
          'journeys/${action['journey_id']}/${completion is Map ? 'completion' : 'resolution'}',
          completion is Map
              ? Map<String, dynamic>.from(completion)
              : {'resolution': action['resolution']},
        );
        final saved = response['data'];
        if (saved is! Map ||
            saved['id'] != action['journey_id'] ||
            saved['plan'] is! Map) {
          throw const AuthException(
            'The server returned unexpected journey data.',
          );
        }
        if (response['inventory_updated'] == true) {
          inventoryRevision++;
          notifyListeners();
        }
        if (completion is Map &&
            completion['add_to_inventory'] == true &&
            response['inventory_updated'] != true) {
          if (token != session || offlineAccount != account) return;
          final identity = completion['step_identity'] as String? ?? '';
          final parts = identity.split(':');
          if (parts.length == 2 &&
              ['government_id', 'document'].contains(parts.first)) {
            final inventory = await getInventory();
            if (token != session || offlineAccount != account) return;
            final key = parts.first == 'document'
                ? 'documents'
                : 'government_ids';
            final rows = inventory[key];
            final owned =
                rows is List &&
                rows.whereType<Map>().any(
                  (item) =>
                      '${item['id']}' == parts[1] && item['owned'] == true,
                );
            if (!owned) {
              throw const AuthException(
                'This offline completion needs inventory review. Your change is still on this phone.',
                pendingSyncConflict: true,
              );
            }
            inventoryRevision++;
            notifyListeners();
          }
        }
      } on AuthException catch (error) {
        if ([400, 404, 409, 422].contains(error.httpStatus) &&
            token == session) {
          throw const AuthException(
            'An offline change needs review. Your saved change is still on this phone.',
            pendingSyncConflict: true,
          );
        }
        rethrow;
      }
      if (offlineAccount != account || token != session) return;
      await OfflineStore.acknowledgePreparation(account);
      preparationRevision++;
    }
  }

  Future<Map<String, dynamic>> prepareJourneyLocally(
    int journeyId,
    Map<String, dynamic> resolution,
  ) {
    final account = offlineAccount;
    final session = token;
    if (account == null) throw const AuthException('Please sign in again.');
    return OfflineStore.queuePreparation(
      account,
      journeyId,
      resolution,
      isCurrent: () => offlineAccount == account && token == session,
    );
  }

  Future<Map<String, dynamic>> completeJourneyLocally(
    int journeyId,
    String identity, {
    required bool completed,
    bool acknowledgeOrder = false,
    bool? addToInventory,
  }) async {
    final account = offlineAccount;
    final session = token;
    if (account == null) throw const AuthException('Please sign in again.');
    try {
      return await OfflineStore.queueCompletion(account, journeyId, {
        'step_identity': identity,
        'completed': completed,
        if (acknowledgeOrder) 'acknowledge_order': true,
        'add_to_inventory': ?addToInventory,
      }, isCurrent: () => offlineAccount == account && token == session);
    } on StateError catch (error) {
      throw AuthException(error.message.toString());
    } on FormatException catch (error) {
      throw AuthException(error.message);
    } on Object {
      throw const AuthException(
        'Could not save this change on the phone. Please try again.',
      );
    }
  }

  Future<bool> hasPendingJourneyChanges() async {
    final account = offlineAccount;
    if (account == null) return false;
    final pending = (await OfflineStore.journeys(
      account,
    ))?['pending_preparations'];
    return pending is List && pending.isNotEmpty;
  }

  Future<Map<String, dynamic>> saveJourney(
    List<int> targets,
    List<int> documents,
  ) async {
    final response = await _journeyRequest('POST', 'journeys', {
      'target_government_id_ids': targets,
      'target_document_ids': documents,
    });
    if (response['data'] is! Map) {
      throw const AuthException('The server returned unexpected journey data.');
    }
    return Map<String, dynamic>.from(response['data'] as Map);
  }

  Future<Map<String, dynamic>> resolveJourneyStep(
    int journeyId,
    Map<String, dynamic> resolution,
  ) async {
    final response = await _journeyRequest(
      'PUT',
      'journeys/$journeyId/resolution',
      {'resolution': resolution},
    );
    if (response['data'] is! Map) {
      throw const AuthException('The server returned unexpected journey data.');
    }
    _preparationResolved(resolution);
    return Map<String, dynamic>.from(response['data'] as Map);
  }

  void _preparationResolved(Map<String, dynamic>? resolution) {
    if (resolution?['item_id'] == null && resolution?['type'] != 'manual') {
      return;
    }
    preparationRevision++;
    notifyListeners();
  }

  Future<Map<String, dynamic>> completeJourneyStep(
    int journeyId,
    String identity, {
    bool acknowledgeOrder = false,
    bool? addToInventory,
  }) async {
    final session = token;
    final account = offlineAccount;
    final response = await _journeyRequest(
      'PUT',
      'journeys/$journeyId/completion',
      {
        'step_identity': identity,
        if (acknowledgeOrder) 'acknowledge_order': true,
        'add_to_inventory': ?addToInventory,
      },
    );
    if (token != session || offlineAccount != account) {
      throw const AuthException('Your session changed. Please try again.');
    }
    final data = _journeyData(response);
    if (response['inventory_updated'] == true) {
      inventoryRevision++;
      notifyListeners();
    }
    await _cacheSavedJourney(data, account, session);
    return data;
  }

  Future<void> _cacheSavedJourney(
    Map<String, dynamic> data,
    String? account,
    String? session,
  ) async {
    if (account == null || session == null) return;
    try {
      await OfflineStore.cacheServerJourney(
        account,
        data,
        isCurrent: () => offlineAccount == account && token == session,
      );
    } on Object {
      // The server save succeeded. A later refresh can rebuild the cache.
    }
  }

  Future<Map<String, dynamic>> reviewJourneyInventory(
    int journeyId,
    String identity, {
    required bool acquired,
  }) async {
    final response = await _journeyRequest(
      'PUT',
      'journeys/$journeyId/inventory-review',
      {'step_identity': identity, 'acquired': acquired},
    );
    final data = _journeyData(response);
    if (response['inventory_updated'] == true) {
      inventoryRevision++;
      notifyListeners();
    }
    return data;
  }

  Future<Map<String, dynamic>> undoJourneyStep(
    int journeyId,
    String identity,
  ) async {
    final session = token;
    final account = offlineAccount;
    final data = _journeyData(
      await _journeyRequest('PUT', 'journeys/$journeyId/completion', {
        'step_identity': identity,
        'completed': false,
      }),
    );
    if (token != session || offlineAccount != account) {
      throw const AuthException('Your session changed. Please try again.');
    }
    await _cacheSavedJourney(data, account, session);
    return data;
  }

  Future<Map<String, dynamic>> refreshJourney(int journeyId) async =>
      _journeyData(await _journeyRequest('PUT', 'journeys/$journeyId/refresh'));

  Future<void> removeJourney(int journeyId) async {
    await _journeyRequest('DELETE', 'journeys/$journeyId');
  }

  int _reminderRevision = 0;

  Future<List<Map<String, dynamic>>> journeyReminders() async {
    final account = offlineAccount;
    final revision = _reminderRevision;
    final response = await _journeyRequest('GET', 'journey-reminders');
    final data = response['data'];
    if (data is! List) throw const AuthException('Unable to load reminders.');
    final rows = data
        .map((row) => Map<String, dynamic>.from(row as Map))
        .toList();
    if (account != null &&
        account == offlineAccount &&
        revision == _reminderRevision) {
      await _cacheReminderInbox(
        JourneyNotifications.syncReminders(account, rows),
      );
    }
    return rows;
  }

  Future<Map<String, dynamic>> saveJourneyReminder(
    int journeyId,
    Map<String, dynamic> payload, {
    int? reminderId,
  }) async {
    final account = offlineAccount;
    final entry = _journeyData(
      await _journeyRequest(
        reminderId == null ? 'POST' : 'PUT',
        reminderId == null
            ? 'journeys/$journeyId/reminders'
            : 'journey-reminders/$reminderId',
        payload,
      ),
    );
    _reminderRevision++;
    if (account != null && account == offlineAccount) {
      await _cacheReminderInbox(
        JourneyNotifications.rememberDate(account, entry),
      );
    }
    return entry;
  }

  Future<void> deleteJourneyReminder(int reminderId) async {
    final account = offlineAccount;
    await _journeyRequest('DELETE', 'journey-reminders/$reminderId');
    _reminderRevision++;
    if (account != null && account == offlineAccount) {
      await _cacheReminderInbox(
        JourneyNotifications.forgetDate(account, reminderId),
      );
    }
  }

  Future<void> _cacheReminderInbox(Future<void> update) async {
    try {
      await update;
    } on Object {
      // The account copy is authoritative if the phone cache cannot be updated.
    }
  }

  Map<String, dynamic> _journeyData(Map<String, dynamic> response) {
    if (response['data'] is! Map) {
      throw const AuthException('The server returned unexpected journey data.');
    }
    return Map<String, dynamic>.from(response['data'] as Map);
  }

  Future<Map<String, dynamic>> _journeyRequest(
    String method,
    String path, [
    Map<String, dynamic>? payload,
  ]) async {
    final session = token;
    if (session == null) throw const AuthException('Please sign in again.');
    try {
      final request = http.Request(
        method,
        Uri.parse('${baseUrl.replaceAll(RegExp(r'/$'), '')}/auth/$path'),
      );
      request.headers.addAll({
        'Accept': 'application/json',
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $session',
      });
      if (payload != null) request.body = jsonEncode(payload);
      final response = await _client
          .send(request)
          .then(http.Response.fromStream)
          .timeout(const Duration(seconds: 20));
      if (token != session) {
        throw const AuthException(
          'Your session changed. Please reload before continuing.',
        );
      }
      if (response.statusCode >= 500) {
        throw AuthException(
          'Unable to save or load your journey. Please try again.',
          httpStatus: response.statusCode,
        );
      }
      final decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic>) throw const FormatException();
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw AuthException(
          decoded['message']?.toString() ??
              'Unable to update your journey. Please try again.',
          httpStatus: response.statusCode,
        );
      }
      return decoded;
    } on TimeoutException {
      throw const AuthException(
        'The connection timed out. Please try again.',
        connectionFailure: true,
      );
    } on http.ClientException {
      throw const AuthException(
        'Cannot connect to the server. Please try again.',
        connectionFailure: true,
      );
    } on FormatException {
      throw const AuthException('The server returned unexpected journey data.');
    }
  }

  Future<Map<String, dynamic>> getInventory() async {
    if (token == null) {
      throw const AuthException('Please sign in again.');
    }

    try {
      final response = await _client
          .get(
            Uri.parse(
              '${baseUrl.replaceAll(RegExp(r'/$'), '')}/auth/inventory',
            ),
            headers: {
              'Accept': 'application/json',
              'Authorization': 'Bearer $token',
            },
          )
          .timeout(const Duration(seconds: 20));

      if (response.statusCode >= 500) {
        throw const AuthException(
          'The server is unavailable. Please try again.',
        );
      }

      final body = jsonDecode(response.body);

      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw AuthException(
          body is Map<String, dynamic>
              ? body['message']?.toString() ?? 'Unable to load My IDs & Docs.'
              : 'Unable to load My IDs & Docs.',
        );
      }

      if (body is! Map<String, dynamic> ||
          body['data'] is! Map<String, dynamic>) {
        throw const AuthException(
          'The server returned an unexpected My IDs & Docs response.',
        );
      }

      return body['data'] as Map<String, dynamic>;
    } on TimeoutException {
      throw const AuthException('The connection timed out. Please try again.');
    } on http.ClientException {
      throw const AuthException(
        'Cannot connect to the server. Check your connection and try again.',
      );
    } on FormatException {
      throw const AuthException('The server returned an unexpected response.');
    }
  }

  Future<Map<String, dynamic>> saveInventory({
    required List<int> governmentIdIds,
    required List<int> documentIds,
  }) async {
    if (token == null) {
      throw const AuthException('Please sign in again.');
    }

    try {
      final response = await _client
          .put(
            Uri.parse(
              '${baseUrl.replaceAll(RegExp(r'/$'), '')}/auth/inventory',
            ),
            headers: {
              'Accept': 'application/json',
              'Content-Type': 'application/json',
              'Authorization': 'Bearer $token',
            },
            body: jsonEncode({
              'government_id_ids': governmentIdIds,
              'document_ids': documentIds,
            }),
          )
          .timeout(const Duration(seconds: 20));

      final body = jsonDecode(response.body);

      if (response.statusCode < 200 || response.statusCode >= 300) {
        String message = 'Unable to save My IDs & Docs.';

        if (body is Map<String, dynamic>) {
          final errors = body['errors'];

          if (errors is Map && errors.isNotEmpty) {
            final first = errors.values.first;

            if (first is List && first.isNotEmpty) {
              message = first.first.toString();
            }
          } else if (body['message'] != null) {
            message = body['message'].toString();
          }
        }

        throw AuthException(message);
      }

      if (body is! Map<String, dynamic> ||
          body['data'] is! Map<String, dynamic>) {
        throw const AuthException(
          'The server returned an unexpected My IDs & Docs response.',
        );
      }

      inventoryRevision++;
      notifyListeners();
      return body['data'] as Map<String, dynamic>;
    } on TimeoutException {
      throw const AuthException('The connection timed out. Please try again.');
    } on http.ClientException {
      throw const AuthException(
        'Cannot connect to the server. Check your connection and try again.',
      );
    } on FormatException {
      throw const AuthException('The server returned an unexpected response.');
    }
  }

  Future<List<Map<String, dynamic>>> getBarangays() async {
    try {
      final response = await _client
          .get(
            Uri.parse('${baseUrl.replaceAll(RegExp(r'/$'), '')}/barangays'),
            headers: {'Accept': 'application/json'},
          )
          .timeout(const Duration(seconds: 20));

      if (response.statusCode >= 500) {
        throw const AuthException(
          'The server is unavailable. Please try again.',
        );
      }

      final body = jsonDecode(response.body);

      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw const AuthException('Unable to load barangays.');
      }

      if (body is! Map<String, dynamic> || body['data'] is! List) {
        throw const AuthException(
          'The server returned an unexpected barangay response.',
        );
      }

      return (body['data'] as List)
          .whereType<Map>()
          .map((item) => Map<String, dynamic>.from(item))
          .toList();
    } on TimeoutException {
      throw const AuthException('The connection timed out. Please try again.');
    } on http.ClientException {
      throw const AuthException(
        'Cannot connect to the server. Check your connection and try again.',
      );
    } on FormatException {
      throw const AuthException('The server returned an unexpected response.');
    }
  }
}

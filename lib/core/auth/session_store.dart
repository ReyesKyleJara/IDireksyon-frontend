import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

class SavedSession {
  const SavedSession(this.token, this.user, this.expiresAt);

  final String token;
  final Map<String, dynamic> user;
  final DateTime expiresAt;

  String encode() => jsonEncode({
    'token': token,
    'user': user,
    'expires_at': expiresAt.toUtc().toIso8601String(),
  });

  static SavedSession decode(String value) {
    final data = jsonDecode(value);
    if (data is! Map<String, dynamic> ||
        data['token'] is! String ||
        (data['token'] as String).trim().isEmpty ||
        data['user'] is! Map<String, dynamic> ||
        data['expires_at'] is! String) {
      throw const FormatException('Invalid saved session');
    }
    return SavedSession(
      data['token'] as String,
      data['user'] as Map<String, dynamic>,
      DateTime.parse(data['expires_at'] as String),
    );
  }
}

/// Only non-sensitive flags go in preferences. The token and cached profile
/// are written together to the platform's secure storage; passwords are never saved.
class SessionStore {
  SessionStore({FlutterSecureStorage? storage})
    : _storage =
          storage ??
          const FlutterSecureStorage(
            iOptions: IOSOptions(
              accessibility: KeychainAccessibility.unlocked_this_device,
            ),
            mOptions: MacOsOptions(
              accessibility: KeychainAccessibility.unlocked_this_device,
            ),
          );

  static const sessionKey = 'idireksyon.auth.session.v1';
  static const _appLockKey = 'idireksyon.auth.app_lock.session';
  static const onboardingKey = 'idireksyon.onboarding.completed';
  static const installationKey = 'idireksyon.installation.initialized';
  static const signedOutKey = 'idireksyon.auth.signed_out';

  final FlutterSecureStorage _storage;

  Future<bool> get onboardingCompleted async =>
      (await SharedPreferences.getInstance()).getBool(onboardingKey) ?? false;

  Future<void> completeOnboarding() async {
    final prefs = await SharedPreferences.getInstance();
    if (!await prefs.setBool(onboardingKey, true)) {
      throw StateError('Could not save onboarding completion.');
    }
  }

  Future<SharedPreferences> _installation() async {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(installationKey) != true) {
      // Apple Keychain can survive uninstall. Never reuse that old session.
      await _storage.delete(key: sessionKey);
      if (!await prefs.setBool(installationKey, true)) {
        throw StateError('Could not initialize session storage.');
      }
    }
    return prefs;
  }

  Future<SavedSession?> read() async {
    final prefs = await _installation();
    if (prefs.getBool(signedOutKey) == true) return null;
    final value = await _storage.read(key: sessionKey);
    if (value == null) return null;
    try {
      return SavedSession.decode(value);
    } on FormatException {
      await clear();
      return null;
    }
  }

  Future<void> save(SavedSession session) async {
    final prefs = await _installation();
    await _storage.write(key: sessionKey, value: session.encode());
    if (!await prefs.setBool(signedOutKey, false)) {
      throw StateError('Could not save session state.');
    }
  }

  // Scope opt-in to this saved session. Signing in again starts with App Lock off.
  String _lockSessionId(SavedSession session) =>
      '${session.user['id']}:${session.expiresAt.microsecondsSinceEpoch}';

  Future<bool> appLockEnabledFor(SavedSession session) async {
    final value = await _storage.read(key: _appLockKey);
    return value == _lockSessionId(session) || await _pinState(session) != null;
  }

  Future<void> setAppLockEnabled(SavedSession session, bool enabled) async {
    if (enabled) {
      await _storage.write(key: _appLockKey, value: _lockSessionId(session));
    } else {
      await _storage.delete(key: _appLockKey);
    }
  }

  Future<void> setAppLockPin(
    SavedSession session,
    String pin,
    bool biometrics,
  ) async {
    if (!RegExp(r'^\d{6}$').hasMatch(pin)) throw FormatException('Invalid PIN');
    final random = Random.secure();
    final salt = List<int>.generate(16, (_) => random.nextInt(256));
    final digest = _pinDigest(pin, salt);
    await _storage.write(
      key: _appLockKey,
      value: jsonEncode({
        'session': _lockSessionId(session),
        'salt': base64Encode(salt),
        'digest': base64Encode(digest),
        'failures': 0,
        'biometrics': biometrics,
      }),
    );
  }

  List<int> _pinDigest(String pin, List<int> salt) {
    final hmac = Hmac(sha256, utf8.encode(pin));
    var block = hmac.convert([...salt, 0, 0, 0, 1]).bytes;
    final result = List<int>.from(block);
    for (var i = 1; i < 100000; i++) {
      block = hmac.convert(block).bytes;
      for (var j = 0; j < result.length; j++) {
        result[j] ^= block[j];
      }
    }
    return result;
  }

  Future<Map<String, dynamic>?> _pinState(SavedSession session) async {
    final value = await _storage.read(key: _appLockKey);
    if (value == null) return null;
    try {
      final state = jsonDecode(value);
      if (state is Map<String, dynamic> &&
          state['session'] == _lockSessionId(session)) {
        return state;
      }
    } on FormatException {
      // Legacy device-lock settings remain locked until password sign-in.
    }
    return null;
  }

  Future<bool> biometricsEnabled(SavedSession session) async =>
      await _storage.read(key: _appLockKey) == _lockSessionId(session) ||
      (await _pinState(session))?['biometrics'] == true;

  Future<bool> appLockPinEnabled(SavedSession session) async =>
      (await _pinState(session))?['digest'] is String;

  Future<void> setAppLockBiometrics(SavedSession session, bool enabled) async {
    final state = await _pinState(session);
    if (state == null) throw StateError('Set up an App Lock PIN first.');
    state['biometrics'] = enabled;
    await _storage.write(key: _appLockKey, value: jsonEncode(state));
  }

  Future<String> verifyPin(SavedSession session, String pin) async {
    final state = await _pinState(session);
    if (state == null) {
      return 'Sign in with your password to set up App Lock again.';
    }
    final failures = (state['failures'] as int?) ?? 0;
    if (failures >= 5) return 'Too many attempts. Sign in with your password.';
    // Save the attempt before checking so closing the app cannot reset the limit.
    state['failures'] = failures + 1;
    await _storage.write(key: _appLockKey, value: jsonEncode(state));
    final expected = base64Decode(state['digest'] as String);
    final actual = _pinDigest(pin, base64Decode(state['salt'] as String));
    var difference = expected.length ^ actual.length;
    for (var i = 0; i < actual.length && i < expected.length; i++) {
      difference |= actual[i] ^ expected[i];
    }
    if (difference != 0) {
      return failures + 1 >= 5
          ? 'Too many attempts. Sign in with your password.'
          : 'Incorrect PIN. ${4 - failures} attempts left.';
    }
    state['failures'] = 0;
    await _storage.write(key: _appLockKey, value: jsonEncode(state));
    return '';
  }

  Future<void> clear() async {
    final prefs = await SharedPreferences.getInstance();
    // If Keychain deletion fails, this non-sensitive marker still prevents a
    // manual logout from being undone by the next startup.
    if (!await prefs.setBool(signedOutKey, true)) {
      throw StateError('Could not clear session state.');
    }
    await _storage.delete(key: sessionKey);
    await _storage.delete(key: _appLockKey);
  }
}

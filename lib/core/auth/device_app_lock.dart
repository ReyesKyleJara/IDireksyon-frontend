import 'package:flutter/foundation.dart';
import 'package:local_auth/local_auth.dart';

abstract final class DeviceAppLock {
  static final _authentication = LocalAuthentication();

  static bool get isMobile =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  static Future<bool> isAvailable() async =>
      isMobile && await _authentication.isDeviceSupported();

  static Future<bool> hasBiometrics() async =>
      isMobile && (await _authentication.getAvailableBiometrics()).isNotEmpty;

  static Future<bool> authenticate({
    String reason = 'Use your screen lock to unlock IDireksyon.',
  }) async =>
      isMobile &&
      await _authentication.authenticate(
        localizedReason: reason,
        biometricOnly: true,
      );
}

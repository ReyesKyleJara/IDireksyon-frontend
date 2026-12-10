import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/auth/auth_service.dart';

import '../../core/auth/device_app_lock.dart';

class AppLockScreen extends StatefulWidget {
  const AppLockScreen({
    super.key,
    required this.onUnlocked,
    required this.onPassword,
    this.authenticate = DeviceAppLock.authenticate,
  });

  final Future<void> Function() onUnlocked;
  final Future<void> Function() onPassword;
  final Future<bool> Function() authenticate;

  @override
  State<AppLockScreen> createState() => _AppLockScreenState();
}

class _AppLockScreenState extends State<AppLockScreen> {
  final _pin = TextEditingController();
  bool _biometrics = false;
  bool _pinEnabled = false;
  bool _showPin = false;
  bool _busy = false;
  bool _offerRecovery = false;
  String? _message;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _prepare();
    });
  }

  @override
  void dispose() {
    _pin.dispose();
    super.dispose();
  }

  Future<void> _prepare() async {
    try {
      final enabled = await AuthService.instance.appLockBiometricsEnabled();
      final pinEnabled = await AuthService.instance.appLockPinEnabled();
      if (!mounted) return;
      setState(() {
        _biometrics = enabled;
        _pinEnabled = pinEnabled;
        _showPin = !enabled && pinEnabled;
        if (!enabled && !pinEnabled) {
          _offerRecovery = true;
          _message = 'No App Lock method is available.';
        }
      });
      if (enabled) await _unlock();
    } catch (_) {
      if (mounted) {
        setState(() {
          _offerRecovery = true;
          _message = 'Could not load App Lock.';
        });
      }
    }
  }

  Future<void> _unlockPin() async {
    if (_busy) return;
    if (_pin.text.length != 6) {
      setState(() => _message = 'Enter your 6-digit PIN.');
      return;
    }
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      final error = await AuthService.instance.verifyAppLockPin(_pin.text);
      if (!mounted) return;
      if (error.isEmpty) {
        await widget.onUnlocked();
      } else {
        _pin.clear();
        _message = error;
        _offerRecovery = true;
      }
    } catch (_) {
      _message = 'Could not verify your PIN. Try again.';
      _offerRecovery = true;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _unlock() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      final unlocked = await widget.authenticate();
      if (!mounted) return;
      if (unlocked) {
        await widget.onUnlocked();
      } else {
        _message = _pinEnabled
            ? 'Biometrics did not unlock the app. Try again or use your PIN.'
            : 'Biometrics did not unlock the app. Try again.';
        if (!_pinEnabled) _offerRecovery = true;
      }
    } catch (_) {
      _message = _pinEnabled
          ? 'Could not unlock IDireksyon. Try again or use your PIN.'
          : 'Could not unlock IDireksyon. Try again.';
      if (!_pinEnabled) _offerRecovery = true;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _recoverAccess() async {
    final confirmed = await showDialog<bool>(
      context: context,
      useRootNavigator: false,
      builder: (context) => AlertDialog(
        title: const Text('Sign out to recover access?'),
        content: const Text('You’ll need to sign in again to use IDireksyon.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Sign out'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true || _busy) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      await widget.onPassword();
    } catch (_) {
      _message = 'Could not open sign-in. Please try again.';
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final dark = colors.brightness == Brightness.dark;
    final background = dark ? Colors.black : Colors.white;
    return PopScope(
      canPop: false,
      child: Scaffold(
        backgroundColor: background,
        resizeToAvoidBottomInset: true,
        body: SafeArea(
          child: Column(
            children: [
              Expanded(
                child: Center(
                  child: Semantics(
                    label: 'IDireksyon',
                    child: Image.asset(
                      'assets/onboarding pictures/IDireksyon (2) 1.png',
                      width: 110,
                    ),
                  ),
                ),
              ),
              Container(
                width: double.infinity,
                decoration: BoxDecoration(
                  color: dark
                      ? const Color(0xFF1C1C1E)
                      : const Color(0xFFF2F6FC),
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(28),
                  ),
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 520),
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(24, 24, 24, 20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'Unlock IDireksyon',
                            style: Theme.of(context).textTheme.titleLarge
                                ?.copyWith(fontWeight: FontWeight.w800),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            _showPin
                                ? 'Enter your 6-digit App Lock PIN.'
                                : 'Use biometrics to unlock your app.',
                            style: TextStyle(color: colors.onSurfaceVariant),
                          ),
                          if (_showPin) ...[
                            const SizedBox(height: 12),
                            TextField(
                              controller: _pin,
                              keyboardType: TextInputType.number,
                              obscureText: true,
                              maxLength: 6,
                              inputFormatters: [
                                FilteringTextInputFormatter.digitsOnly,
                              ],
                              decoration: const InputDecoration(
                                labelText: 'App Lock PIN',
                              ),
                              onSubmitted: (_) => _unlockPin(),
                            ),
                          ],
                          if (_message case final message?) ...[
                            const SizedBox(height: 12),
                            Semantics(liveRegion: true, child: Text(message)),
                          ],
                          const SizedBox(height: 16),
                          if (_showPin)
                            FilledButton(
                              onPressed: _busy ? null : _unlockPin,
                              child: Text(_busy ? 'Please wait…' : 'Unlock'),
                            )
                          else if (_biometrics)
                            FilledButton.icon(
                              onPressed: _busy ? null : _unlock,
                              icon: const Icon(Icons.fingerprint),
                              label: Text(
                                _busy
                                    ? 'Please wait…'
                                    : 'Unlock with biometrics',
                              ),
                            ),
                          if (_biometrics && _pinEnabled)
                            TextButton(
                              onPressed: _busy
                                  ? null
                                  : () => setState(() {
                                      _showPin = !_showPin;
                                      _message = null;
                                    }),
                              child: Text(
                                _showPin ? 'Use biometrics' : 'Use App PIN',
                              ),
                            ),
                          if (_offerRecovery)
                            TextButton(
                              onPressed: _busy ? null : _recoverAccess,
                              child: const Text('Recover access'),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

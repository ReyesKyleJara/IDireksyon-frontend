import '../../core/widgets/app_dialog.dart';

import 'dart:async';

import '../../core/widgets/app_error_dialog.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/auth/auth_service.dart';
import '../../core/auth/device_app_lock.dart';
import '../../core/auth/password_policy.dart';
import '../../core/profile/profile_photo_service.dart';
import '../auth/forgot_password_screen.dart';
import 'app_lock_setup_screen.dart';

class PasswordSecurityScreen extends StatefulWidget {
  const PasswordSecurityScreen({super.key});

  @override
  State<PasswordSecurityScreen> createState() => _PasswordSecurityScreenState();
}

class _PasswordSecurityScreenState extends State<PasswordSecurityScreen> {
  static const _navy = Color(0xFF1E3A8A);

  final _formKey = GlobalKey<FormState>();

  final _currentPassword = TextEditingController();
  final _newPassword = TextEditingController();
  final _confirmPassword = TextEditingController();

  final _newPasswordFocus = FocusNode();
  final _confirmPasswordFocus = FocusNode();

  bool _hideCurrent = true;
  bool _hideNew = true;
  bool _hideConfirm = true;
  bool _saving = false;
  bool _updated = false;
  bool _canUseAppLock = false;
  bool _changingAppLock = false;
  bool _biometricsEnabled = false;
  bool _pinEnabled = false;
  String? _appLockMessage;
  Timer? _updatedTimer;
  Map<String, String> _fieldErrors = {};

  @override
  void initState() {
    super.initState();
    _currentPassword.addListener(_edited);
    _newPassword.addListener(_edited);
    _confirmPassword.addListener(_edited);
    if (DeviceAppLock.isMobile) _checkAppLock();
    if (AuthService.instance.appLockEnabled) _loadBiometrics();
  }

  Future<void> _loadBiometrics() async {
    try {
      final enabled = await AuthService.instance.appLockBiometricsEnabled();
      final pinEnabled = await AuthService.instance.appLockPinEnabled();
      if (mounted) {
        setState(() {
          _biometricsEnabled = enabled;
          _pinEnabled = pinEnabled;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _appLockMessage = 'Could not load biometric settings.');
      }
    }
  }

  Future<void> _setUpPin() async {
    final auth = AuthService.instance;
    final session = auth.token;
    final pin = await Navigator.of(context).push<String>(
      MaterialPageRoute(builder: (_) => const AppLockSetupScreen()),
    );
    if (pin == null ||
        !mounted ||
        auth.token != session ||
        !auth.appLockEnabled) {
      return;
    }
    setState(() {
      _changingAppLock = true;
      _appLockMessage = null;
    });
    try {
      await auth.configureAppLock(pin, _biometricsEnabled);
      if (mounted) setState(() => _pinEnabled = true);
    } catch (_) {
      if (mounted) {
        setState(
          () => _appLockMessage = 'Could not save PIN. Please try again.',
        );
      }
    } finally {
      if (mounted) setState(() => _changingAppLock = false);
    }
  }

  Future<void> _checkAppLock() async {
    try {
      final available = DeviceAppLock.isMobile;
      if (mounted) setState(() => _canUseAppLock = available);
    } catch (_) {
      // Keep password settings available when the device lock is unsupported.
    }
  }

  Future<void> _changeAppLock(bool enabled) async {
    final auth = AuthService.instance;
    final session = auth.token;
    FocusScope.of(context).unfocus();
    setState(() {
      _changingAppLock = true;
      _appLockMessage = null;
    });
    try {
      if (enabled || _biometricsEnabled) {
        if (enabled && !await DeviceAppLock.hasBiometrics()) {
          _appLockMessage = 'Set up fingerprint or face unlock on your phone, then try again.';
          return;
        }
        final confirmed = await DeviceAppLock.authenticate(
          reason: enabled
              ? 'Confirm biometrics to enable App Lock.'
              : 'Confirm biometrics to turn off App Lock.',
        );
        if (!mounted || auth.token != session) return;
        if (!confirmed) {
          _appLockMessage = 'App Lock setting was not changed.';
          return;
        }
        await auth.setAppLockEnabled(enabled);
        _biometricsEnabled = enabled;
        _pinEnabled = false;
      } else {
        final verified = await showDialog<String>(
          context: context,
          builder: (dialogContext) {
            final controller = TextEditingController();
            return AlertDialog(
              title: const Text('Turn off App Lock'),
              content: TextField(
                controller: controller,
                obscureText: true,
                keyboardType: TextInputType.number,
                maxLength: 6,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: const InputDecoration(labelText: 'App Lock PIN'),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  onPressed: () =>
                      Navigator.pop(dialogContext, controller.text),
                  child: const Text('Confirm'),
                ),
              ],
            );
          },
        );
        if (verified == null) return;
        final error = await auth.verifyAppLockPin(verified);
        if (error.isNotEmpty) {
          _appLockMessage = error;
          return;
        }
        await auth.setAppLockEnabled(false);
      }
    } catch (_) {
      _appLockMessage = 'Could not change App Lock. Please try again.';
    } finally {
      if (mounted) setState(() => _changingAppLock = false);
    }
  }

  void _edited() {
    _updatedTimer?.cancel();
    if (mounted && (_updated || _fieldErrors.isNotEmpty)) {
      setState(() {
        _updated = false;
        _fieldErrors = {};
      });
    }
  }

  @override
  void dispose() {
    _updatedTimer?.cancel();
    _currentPassword.removeListener(_edited);
    _newPassword.removeListener(_edited);
    _confirmPassword.removeListener(_edited);
    _currentPassword.dispose();
    _newPassword.dispose();
    _confirmPassword.dispose();
    _newPasswordFocus.dispose();
    _confirmPasswordFocus.dispose();
    super.dispose();
  }

  void _showMessage(String message) {
    showAppError(context, message);
  }

  Future<void> _changePassword() async {
    if (_saving || !_formKey.currentState!.validate()) {
      return;
    }

    FocusScope.of(context).unfocus();
    setState(() => _saving = true);

    try {
      await AuthService.instance.updatePassword(
        current: _currentPassword.text,
        password: _newPassword.text,
        confirmation: _confirmPassword.text,
      );

      if (!mounted) return;

      _currentPassword.clear();
      _newPassword.clear();
      _confirmPassword.clear();

      _formKey.currentState?.reset();
      setState(() {
        _updated = true;
        _fieldErrors = {};
      });
      _updatedTimer?.cancel();
      _updatedTimer = Timer(const Duration(seconds: 3), () {
        if (mounted) setState(() => _updated = false);
      });
    } on AuthException catch (error) {
      if (mounted) {
        const supported = {
          'current_password',
          'password',
          'password_confirmation',
        };
        final fields = Map<String, String>.fromEntries(
          error.fieldErrors.entries.where(
            (entry) => supported.contains(entry.key),
          ),
        );
        if (fields.isNotEmpty) {
          setState(() => _fieldErrors = fields);
        } else {
          _showMessage(error.message);
        }
      }
    } catch (_) {
      if (mounted) {
        _showMessage('Unable to change your password. Please try again.');
      }
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  Future<void> _confirmDeleteAccount() async {
    FocusScope.of(context).unfocus();

    final deletedUser = AuthService.instance.user;
    final deleted = await showDialog<bool>(
      context: context,
      builder: (_) => const _DeleteAccountDialog(),
    );

    if (!mounted || deleted != true) return;

    try {
      await ProfilePhotoService.instance.forget(deletedUser);
    } catch (_) {
      // The account is already gone; a leftover local photo is harmless.
    }

    if (!mounted) return;

    Navigator.of(context).pushNamedAndRemoveUntil('/login', (_) => false);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final muted = colors.onSurfaceVariant;
    final appLockEnabled = AuthService.instance.appLockEnabled;

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,

      // BACK ARROW ONLY
      appBar: AppBar(
        backgroundColor: theme.scaffoldBackgroundColor,
        elevation: 0,
        scrolledUnderElevation: 0,
      ),

      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 12, 24, 36),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 600),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_canUseAppLock || appLockEnabled) ...[
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text(
                          'App Lock',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                        subtitle: Text(
                          _appLockMessage ??
                              'Use biometrics to unlock IDireksyon.',
                        ),
                        value: appLockEnabled,
                        onChanged: _changingAppLock ? null : _changeAppLock,
                      ),
                      if (appLockEnabled)
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(
                            _pinEnabled ? 'PIN is set up' : 'Set up PIN',
                          ),
                          subtitle: Text(
                            _pinEnabled
                                ? 'You can also unlock with your PIN.'
                                : 'Add a 6-digit PIN as another way to unlock.',
                          ),
                          trailing: _pinEnabled
                              ? const Icon(Icons.check_circle_outline)
                              : const Icon(Icons.chevron_right),
                          onTap: _changingAppLock || _pinEnabled
                              ? null
                              : _setUpPin,
                        ),
                      const SizedBox(height: 12),
                      Divider(color: colors.outlineVariant),
                      const SizedBox(height: 20),
                    ],
                    // PAGE HEADING
                    const Text(
                      'Change password',
                      style: TextStyle(
                        fontSize: 27,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.5,
                      ),
                    ),

                    const SizedBox(height: 7),

                    Text(
                      'Enter your current password. ${PasswordPolicy.requirements}',
                      style: TextStyle(fontSize: 14, color: muted, height: 1.4),
                    ),

                    const SizedBox(height: 36),

                    // CURRENT PASSWORD
                    _passwordField(
                      label: 'Current password',
                      fieldKey: 'current_password',
                      controller: _currentPassword,
                      textInputAction: TextInputAction.next,
                      onSubmitted: (_) => _newPasswordFocus.requestFocus(),
                      hidden: _hideCurrent,
                      onVisibilityPressed: () {
                        setState(() {
                          _hideCurrent = !_hideCurrent;
                        });
                      },
                      validator: (value) {
                        if (value == null || value.isEmpty) {
                          return 'Enter your current password.';
                        }
                        return null;
                      },
                    ),

                    const SizedBox(height: 23),

                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton(
                        onPressed: _saving
                            ? null
                            : () => Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) => ForgotPasswordScreen(
                                    initialEmail:
                                        AuthService.instance.user?['email']
                                            as String? ??
                                        '',
                                  ),
                                ),
                              ),
                        child: const Text('Forgot password?'),
                      ),
                    ),
                    const SizedBox(height: 12),

                    // NEW PASSWORD
                    _passwordField(
                      label: 'New password',
                      fieldKey: 'password',
                      controller: _newPassword,
                      focusNode: _newPasswordFocus,
                      textInputAction: TextInputAction.next,
                      onSubmitted: (_) => _confirmPasswordFocus.requestFocus(),
                      hidden: _hideNew,
                      onVisibilityPressed: () {
                        setState(() {
                          _hideNew = !_hideNew;
                        });
                      },
                      validator: (value) {
                        if (value == null || value.isEmpty) {
                          return 'Enter a new password.';
                        }

                        final error = PasswordPolicy.validate(value);
                        if (error != null) return error;

                        if (value == _currentPassword.text) {
                          return 'Choose a different password.';
                        }

                        return null;
                      },
                    ),

                    const SizedBox(height: 23),

                    // CONFIRM PASSWORD
                    _passwordField(
                      label: 'Confirm new password',
                      fieldKey: 'password_confirmation',
                      controller: _confirmPassword,
                      focusNode: _confirmPasswordFocus,
                      textInputAction: TextInputAction.done,
                      onSubmitted: (_) => _changePassword(),
                      hidden: _hideConfirm,
                      onVisibilityPressed: () {
                        setState(() {
                          _hideConfirm = !_hideConfirm;
                        });
                      },
                      validator: (value) {
                        if (value == null || value.isEmpty) {
                          return 'Confirm your new password.';
                        }

                        if (value != _newPassword.text) {
                          return 'Passwords do not match.';
                        }

                        return null;
                      },
                    ),

                    const SizedBox(height: 36),

                    // UPDATE BUTTON
                    FilledButton(
                      onPressed: _saving ? null : _changePassword,
                      style: FilledButton.styleFrom(
                        backgroundColor: _navy,
                        foregroundColor: Colors.white,
                        minimumSize: const Size.fromHeight(52),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      child: _saving
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                color: Colors.white,
                                strokeWidth: 2,
                              ),
                            )
                          : Text(
                              _updated ? 'Password updated' : 'Update password',
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                    ),

                    const SizedBox(height: 20),

                    Text(
                      'Your current password is required to make this change.',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 12, color: muted, height: 1.4),
                    ),

                    const SizedBox(height: 40),
                    Divider(color: colors.outlineVariant),
                    const SizedBox(height: 28),

                    // DELETE ACCOUNT
                    const Text(
                      'Delete account',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                      ),
                    ),

                    const SizedBox(height: 7),

                    Text(
                      'Permanently delete your IDireksyon account, profile, and saved IDs and documents. This cannot be undone.',
                      style: TextStyle(fontSize: 14, color: muted, height: 1.4),
                    ),

                    const SizedBox(height: 20),

                    OutlinedButton.icon(
                      onPressed: _saving ? null : _confirmDeleteAccount,
                      icon: const Icon(Icons.delete_outline_rounded),
                      label: const Text(
                        'Delete account',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: colors.error,
                        side: BorderSide(color: colors.error),
                        minimumSize: const Size.fromHeight(52),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _passwordField({
    required String label,
    required String fieldKey,
    required TextEditingController controller,
    FocusNode? focusNode,
    required TextInputAction textInputAction,
    required ValueChanged<String> onSubmitted,
    required bool hidden,
    required VoidCallback onVisibilityPressed,
    required String? Function(String?) validator,
  }) {
    final colors = Theme.of(context).colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
        ),

        const SizedBox(height: 10),

        TextFormField(
          controller: controller,
          focusNode: focusNode,
          textInputAction: textInputAction,
          onEditingComplete: () {},
          onFieldSubmitted: onSubmitted,
          readOnly: _saving,
          obscureText: hidden,
          enableSuggestions: false,
          autocorrect: false,
          validator: validator,
          forceErrorText: _fieldErrors[fieldKey],
          autovalidateMode: AutovalidateMode.onUserInteraction,
          decoration: InputDecoration(
            errorMaxLines: 3,
            filled: true,
            fillColor: colors.surface,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 17,
            ),

            // SHOW / HIDE PASSWORD
            suffixIcon: ExcludeFocusTraversal(
              child: IconButton(
                onPressed: _saving ? null : onVisibilityPressed,
                icon: Icon(
                  hidden
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined,
                  color: colors.onSurfaceVariant,
                ),
                tooltip: hidden ? 'Show password' : 'Hide password',
              ),
            ),

            border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide(color: colors.outlineVariant),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: const BorderSide(color: _navy, width: 1.5),
            ),
          ),
        ),
      ],
    );
  }
}

class _DeleteAccountDialog extends StatefulWidget {
  const _DeleteAccountDialog();

  @override
  State<_DeleteAccountDialog> createState() => _DeleteAccountDialogState();
}

class _DeleteAccountDialogState extends State<_DeleteAccountDialog> {
  final _formKey = GlobalKey<FormState>();
  final _password = TextEditingController();

  bool _hidden = true;
  bool _deleting = false;
  String? _passwordError;
  String? _error;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  Future<void> _delete() async {
    setState(() {
      _passwordError = null;
      _error = null;
    });

    if (_deleting || !_formKey.currentState!.validate()) {
      return;
    }

    setState(() => _deleting = true);

    try {
      await AuthService.instance.deleteAccount(password: _password.text);

      if (mounted) Navigator.pop(context, true);
    } on AuthException catch (error) {
      if (!mounted) return;

      setState(() {
        _deleting = false;
        _passwordError = error.field('password');
        _error = _passwordError == null ? error.message : null;
      });
    } catch (_) {
      if (!mounted) return;

      setState(() {
        _deleting = false;
        _error = 'Unable to delete your account. Please try again.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return PopScope(
      canPop: !_deleting,
      child: AppDialog(
        title: const Text(
          'Delete your account?',
          style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
        ),
        content: SingleChildScrollView(
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Your profile and saved IDs and documents will be permanently deleted. This cannot be undone.',
                  style: TextStyle(
                    fontSize: 14,
                    height: 1.5,
                    color: colors.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 18),
                TextFormField(
                  controller: _password,
                  enabled: !_deleting,
                  obscureText: _hidden,
                  enableSuggestions: false,
                  autocorrect: false,
                  autofocus: true,
                  onFieldSubmitted: (_) => _delete(),
                  validator: (value) => value == null || value.isEmpty
                      ? 'Enter your password to confirm.'
                      : null,
                  decoration: InputDecoration(
                    labelText: 'Password',
                    errorText: _passwordError,
                    errorMaxLines: 3,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                    suffixIcon: IconButton(
                      onPressed: _deleting
                          ? null
                          : () => setState(() => _hidden = !_hidden),
                      icon: Icon(
                        _hidden
                            ? Icons.visibility_off_outlined
                            : Icons.visibility_outlined,
                      ),
                      tooltip: _hidden ? 'Show password' : 'Hide password',
                    ),
                  ),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    _error!,
                    style: TextStyle(fontSize: 13, color: colors.error),
                  ),
                ],
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: _deleting ? null : () => Navigator.pop(context, false),
            style: TextButton.styleFrom(
              foregroundColor: colors.onSurfaceVariant,
            ),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: _deleting ? null : _delete,
            style: FilledButton.styleFrom(
              backgroundColor: colors.error,
              foregroundColor: colors.onError,
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: _deleting
                ? SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      color: colors.onError,
                      strokeWidth: 2,
                    ),
                  )
                : const Text('Delete permanently'),
          ),
        ],
      ),
    );
  }
}

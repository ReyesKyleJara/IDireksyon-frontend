import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';

import '../../core/auth/auth_service.dart';
import '../../core/theme/app_theme.dart';
import '../../services/notification_preferences.dart';

class NotificationSettingsScreen extends StatefulWidget {
  const NotificationSettingsScreen({super.key});
  @override
  State<NotificationSettingsScreen> createState() =>
      _NotificationSettingsScreenState();
}

class _NotificationSettingsScreenState
    extends State<NotificationSettingsScreen> {
  String? account;
  bool enabled = true;
  bool loading = true;
  bool preferencesLoaded = false;
  bool saving = false;
  String? error;
  String? deviceSettingsError;

  @override
  void initState() {
    super.initState();
    account = AuthService.instance.offlineAccount;
    _load();
  }

  Future<void> _load() async {
    final current = account;
    if (current == null) {
      if (mounted) {
        setState(() {
          loading = false;
          error = 'Sign in to manage Journey check-ins.';
        });
      }
      return;
    }
    try {
      final value = await NotificationPreferences.journeyCheckInsEnabled(
        current,
      );
      if (mounted && AuthService.instance.offlineAccount == current) {
        setState(() {
          enabled = value;
          preferencesLoaded = true;
          loading = false;
          error = null;
        });
      }
    } on Object {
      if (mounted) {
        setState(() {
          loading = false;
          error = 'Could not load settings. Please try again.';
        });
      }
    }
  }

  Future<void> _setEnabled(bool value) async {
    final current = account;
    if (current == null ||
        saving ||
        AuthService.instance.offlineAccount != current) {
      return;
    }
    setState(() {
      saving = true;
      error = null;
    });
    try {
      await NotificationPreferences.setJourneyCheckInsEnabled(current, value);
      if (mounted && AuthService.instance.offlineAccount == current) {
        setState(() => enabled = value);
      }
    } on Object {
      if (mounted) {
        setState(
          () => error = 'Could not save your setting. Please try again.',
        );
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Future<void> _openDeviceSettings() async {
    const failure =
        'Could not open phone settings. Open IDireksyon in your phone’s settings.';
    try {
      final opened = await Geolocator.openAppSettings();
      if (mounted) {
        setState(() => deviceSettingsError = opened ? null : failure);
      }
    } on Object {
      if (mounted) setState(() => deviceSettingsError = failure);
    }
  }

  Widget _settingsCard(Widget child) {
    final colors = Theme.of(context).colorScheme;
    return Material(
      color: colors.surface,
      elevation: 1,
      shadowColor: AppTheme.cardShadow,
      shape: AppTheme.cardShape(colors),
      clipBehavior: Clip.antiAlias,
      child: child,
    );
  }

  Widget _settingIcon(IconData icon) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      width: 36,
      height: 36,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: colors.primaryContainer,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Icon(icon, size: 20, color: colors.onPrimaryContainer),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final theme = Theme.of(context);
    final mobile =
        !kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.iOS);
    final cardTitle = theme.textTheme.titleSmall?.copyWith(
      fontWeight: FontWeight.w700,
      color: colors.onSurface,
    );
    final supportingText = theme.textTheme.bodySmall?.copyWith(
      color: colors.onSurfaceVariant,
      height: 1.45,
    );
    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(backgroundColor: theme.scaffoldBackgroundColor),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
              children: [
                Text(
                  'Notification settings',
                  style: theme.textTheme.headlineMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 20),
                _settingsCard(
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SwitchListTile(
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16,
                        ),
                        secondary: _settingIcon(Icons.flag_outlined),
                        title: Text('Journey check-ins', style: cardTitle),
                        value: enabled,
                        onChanged:
                            loading ||
                                saving ||
                                account == null ||
                                !preferencesLoaded
                            ? null
                            : _setEnabled,
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                        child: Text(
                          'Get an in-app check-in after 7 days without recorded Journey progress on this device.',
                          style: supportingText,
                        ),
                      ),
                    ],
                  ),
                ),
                if (error case final message?) ...[
                  const SizedBox(height: 8),
                  Text(
                    message,
                    style: supportingText?.copyWith(color: colors.error),
                  ),
                  if (account != null && !saving)
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: TextButton(
                        onPressed: _load,
                        child: const Text('Retry'),
                      ),
                    ),
                ],
                const SizedBox(height: 14),
                _settingsCard(
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            _settingIcon(Icons.notifications_outlined),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                'Phone reminder alerts',
                                style: cardTitle,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          mobile
                              ? 'Manage phone alerts for your saved dates in your device settings.'
                              : 'Phone alerts for saved dates are available in the Android and iOS app.',
                          style: supportingText,
                        ),
                        if (mobile) ...[
                          const SizedBox(height: 12),
                          OutlinedButton.icon(
                            onPressed: _openDeviceSettings,
                            icon: const Icon(
                              Icons.open_in_new_rounded,
                              size: 18,
                            ),
                            label: const Text('Open phone settings'),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                if (deviceSettingsError case final message?) ...[
                  const SizedBox(height: 8),
                  Text(
                    message,
                    style: supportingText?.copyWith(color: colors.error),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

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
    try {
      final opened = await Geolocator.openAppSettings();
      if (!opened && mounted) {
        setState(
          () => error = 'Could not open device settings. Open IDireksyon settings on your phone.',
        );
      }
    } on Object {
      if (mounted) {
        setState(
          () => error = 'Could not open device settings. Open IDireksyon settings on your phone.',
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final theme = Theme.of(context);
    final mobile =
        !kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.iOS);
    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(backgroundColor: theme.scaffoldBackgroundColor),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
          children: [
            Text(
              'Notification settings',
              style: theme.textTheme.headlineMedium?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Choose how IDireksyon keeps you updated.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 26),
            Text(
              'IN THE APP',
              style: theme.textTheme.labelMedium?.copyWith(
                color: colors.primary,
                fontWeight: FontWeight.w800,
                letterSpacing: .8,
              ),
            ),
            const SizedBox(height: 10),
            Material(
              color: colors.surface,
              shape: AppTheme.cardShape(colors),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: SwitchListTile(
                  title: const Text('Journey check-ins'),
                  subtitle: const Text(
                    'Show a check-in in the app when there is no recorded Journey progress for 7 days on this phone.',
                  ),
                  value: enabled,
                  onChanged:
                      loading || saving || account == null || !preferencesLoaded
                      ? null
                      : _setEnabled,
                ),
              ),
            ),
            const SizedBox(height: 10),
            Text(
              'This setting is saved for your account on this phone. Existing check-ins stay in your notification list.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
                height: 1.5,
              ),
            ),
            const SizedBox(height: 26),
            Text(
              'ON THIS PHONE',
              style: theme.textTheme.labelMedium?.copyWith(
                color: colors.primary,
                fontWeight: FontWeight.w800,
                letterSpacing: .8,
              ),
            ),
            const SizedBox(height: 10),
            Material(
              color: colors.surface,
              shape: AppTheme.cardShape(colors),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.notifications_outlined,
                          color: colors.primary,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'Phone reminder alerts',
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      mobile
                          ? 'Allow or block IDireksyon notifications in your phone’s app settings. Saved dates stay in your account.'
                          : 'Phone reminder alerts are available on supported Android and iOS devices.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                        height: 1.5,
                      ),
                    ),
                    if (mobile) ...[
                      const SizedBox(height: 12),
                      OutlinedButton.icon(
                        onPressed: _openDeviceSettings,
                        icon: const Icon(Icons.open_in_new_rounded, size: 18),
                        label: const Text('Open phone app settings'),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            if (error != null) ...[
              const SizedBox(height: 16),
              Text(
                error!,
                style: theme.textTheme.bodySmall?.copyWith(color: colors.error),
              ),
              if (account != null && !saving)
                TextButton(onPressed: _load, child: const Text('Retry')),
            ],
          ],
        ),
      ),
    );
  }
}

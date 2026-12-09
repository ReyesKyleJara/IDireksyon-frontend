import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({
    super.key,
    this.entries = const {},
    this.onMarkRead,
  });
  final Map<String, dynamic> entries;
  final Future<void> Function()? onMarkRead;

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  late final Map<String, dynamic> entries = {
    for (final entry in widget.entries.entries)
      if (entry.value is Map && entry.value['notified'] == true)
        entry.key: Map<String, dynamic>.from(entry.value as Map),
  };
  bool saving = false;

  Future<void> markRead() async {
    if (saving || widget.onMarkRead == null) return;
    setState(() => saving = true);
    try {
      await widget.onMarkRead!();
      if (mounted) {
        setState(() {
          for (final entry in entries.values) {
            entry['read'] = true;
          }
        });
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final unread = entries.values.any((entry) => entry['read'] != true);
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
          children: [
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: IconButton(
                tooltip: 'Back',
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(Icons.arrow_back_rounded),
              ),
            ),
            const SizedBox(height: 18),
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: Text(
                    'Notifications',
                    style: Theme.of(context).textTheme.headlineMedium
                        ?.copyWith(fontWeight: FontWeight.w800),
                  ),
                ),
                if (unread)
                  TextButton(
                    onPressed: saving ? null : markRead,
                    child: const Text('Mark all as read'),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'A little help along the way.',
              style: Theme.of(context).textTheme.bodyMedium
                  ?.copyWith(color: colors.onSurfaceVariant),
            ),
            const SizedBox(height: 28),
            if (entries.isEmpty)
              Text(
                'No notifications yet.',
                style: Theme.of(context).textTheme.bodyLarge
                    ?.copyWith(color: colors.onSurfaceVariant),
              )
            else ...[
              Text(
                'Journey check-ins',
                style: Theme.of(context).textTheme.titleMedium
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 12),
              for (final entry in entries.values)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: entry['read'] == true
                          ? colors.surface
                          : colors.primaryContainer.withValues(alpha: .45),
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: AppTheme.cardBorder(colors)),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(Icons.route_rounded, color: colors.primary),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Continue your Journey',
                                style: Theme.of(context).textTheme.titleSmall
                                    ?.copyWith(fontWeight: FontWeight.w800),
                              ),
                              const SizedBox(height: 5),
                              Text(
                                'Any updates on ${entry['name']}? Record your progress whenever you’re ready.',
                                style: Theme.of(context).textTheme.bodyMedium,
                              ),
                            ],
                          ),
                        ),
                        if (entry['read'] != true)
                          Padding(
                            padding: const EdgeInsets.only(left: 8, top: 5),
                            child: Icon(
                              Icons.circle,
                              size: 10,
                              color: colors.primary,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

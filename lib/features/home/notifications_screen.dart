import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/app_error_dialog.dart';
import '../../core/widgets/journey_flag_icon.dart';
import '../../core/widgets/page_header.dart';
import '../../services/journey_notifications.dart';
import '../../services/journey_reminder_service.dart';

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({
    super.key,
    this.entries = const {},
    this.reminders,
    this.onMarkRead,
    this.onMarkReminderRead,
    this.onOpenReminder,
    this.onReminderAction,
    this.onCheckInAction,
  });

  final Map<String, dynamic> entries;
  final ValueListenable<Map<String, dynamic>>? reminders;
  final Future<void> Function()? onMarkRead;
  final Future<void> Function(String key)? onMarkReminderRead;
  final Future<void> Function(String key)? onOpenReminder;
  final Future<void> Function(String key, InboxAction action)? onReminderAction;
  final Future<void> Function(String key, InboxAction action)? onCheckInAction;

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  late final Map<String, dynamic> entries = {
    for (final entry in widget.entries.entries)
      if (entry.value is Map &&
          entry.value['notified'] == true &&
          entry.value['dismissed'] != true)
        entry.key: Map<String, dynamic>.from(entry.value as Map),
  };
  bool saving = false;
  bool _openingReminder = false;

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
    } on Object {
      if (mounted) {
        showAppError(context, 'Could not mark notifications as read.');
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Future<void> _changeNotification(
    String key,
    InboxAction action, {
    required bool reminder,
  }) async {
    final change = reminder ? widget.onReminderAction : widget.onCheckInAction;
    if (saving || change == null) return;
    if (action == InboxAction.delete) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Delete notification?'),
          content: const Text('This removes it from your Notifications list.'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Delete'),
            ),
          ],
        ),
      );
      if (!mounted || confirmed != true || saving) return;
    }
    setState(() => saving = true);
    try {
      await change(key, action);
      if (!mounted || reminder) return;
      setState(() {
        if (action == InboxAction.delete) {
          entries.remove(key);
        } else {
          entries[key]?['read'] = action == InboxAction.markRead;
        }
      });
    } on Object {
      if (mounted) showAppError(context, 'Could not update this notification.');
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Future<void> _openReminder(String key, {required bool markRead}) async {
    if (_openingReminder) return;
    _openingReminder = true;
    try {
      if (markRead) await widget.onMarkReminderRead?.call(key);
    } on Object {
      // The step is still available if the read status cannot be saved.
    }
    try {
      if (mounted) await widget.onOpenReminder?.call(key);
    } finally {
      _openingReminder = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final reminders = widget.reminders;
    return reminders == null
        ? _buildPage(context, const {})
        : ValueListenableBuilder(
            valueListenable: reminders,
            builder: (context, value, _) => _buildPage(context, value),
          );
  }

  void _showUpcomingReminders() {
    final reminders = widget.reminders;
    if (reminders == null) return;
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (context) => Scaffold(
          body: SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const BackPageHeader('Upcoming reminders'),
                    Expanded(
                      child: ValueListenableBuilder(
                        valueListenable: reminders,
                        builder: (context, value, _) {
                          final upcoming =
                              value.entries
                                  .where(
                                    (entry) =>
                                        entry.value['notified'] != true &&
                                        entry.value['dismissed'] != true,
                                  )
                                  .toList()
                                ..sort(
                                  (a, b) => (a.value['remind_at'] as String)
                                      .compareTo(
                                        b.value['remind_at'] as String,
                                      ),
                                );
                          return ListView(
                            padding: _listPadding,
                            children: [
                              for (final reminder in upcoming)
                                _reminderCard(reminder, upcoming: true),
                              if (upcoming.isEmpty)
                                const Center(
                                  child: Text('No upcoming reminders.'),
                                ),
                            ],
                          );
                        },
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

  static const _listPadding = EdgeInsets.fromLTRB(
    AppTheme.pageGutter,
    AppTheme.sectionGap,
    AppTheme.pageGutter,
    AppTheme.sectionGap,
  );

  Widget _buildPage(BuildContext context, Map<String, dynamic> reminders) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dueReminders = reminders.entries.where(
      (entry) =>
          entry.value['notified'] == true && entry.value['dismissed'] != true,
    );
    final history =
        [
          for (final reminder in dueReminders)
            (
              time: JourneyReminderService.parseTime(
                reminder.value['remind_at'],
              ),
              card: _reminderCard(reminder, upcoming: false),
            ),
          for (final checkIn in entries.entries)
            (
              time: JourneyReminderService.parseTime(
                checkIn.value['notified_at'],
              ),
              card: _checkInCard(checkIn),
            ),
        ].indexed.toList()..sort((a, b) {
          // Older check-ins can have no timestamp. Keep their original order.
          final byTime = (b.$2.time?.millisecondsSinceEpoch ?? 0).compareTo(
            a.$2.time?.millisecondsSinceEpoch ?? 0,
          );
          return byTime != 0 ? byTime : a.$1.compareTo(b.$1);
        });
    final unread =
        entries.values.any((entry) => entry['read'] != true) ||
        dueReminders.any((entry) => entry.value['read'] != true);
    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      bottomNavigationBar: unread && widget.onMarkRead != null
          ? DecoratedBox(
              decoration: BoxDecoration(
                color: theme.scaffoldBackgroundColor,
                border: Border(top: BorderSide(color: colors.outlineVariant)),
              ),
              child: SafeArea(
                top: false,
                minimum: const EdgeInsets.fromLTRB(20, 10, 20, 12),
                child: OutlinedButton(
                  onPressed: saving ? null : markRead,
                  child: const Text('Mark all as read'),
                ),
              ),
            )
          : null,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const PageBackButton(),
                          if (widget.reminders != null)
                            IconButton(
                              tooltip: 'Upcoming reminders',
                              color: colors.primary,
                              onPressed: _showUpcomingReminders,
                              icon: const Icon(Icons.calendar_today_outlined),
                            ),
                        ],
                      ),
                      const SizedBox(height: 18),
                      Padding(
                        padding: const EdgeInsetsDirectional.only(start: 20),
                        child: Text(
                          'Notifications',
                          style: theme.textTheme.headlineMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: ListView(
                    padding: _listPadding,
                    children: [
                      if (history.isEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 28),
                          child: Column(
                            children: [
                              Icon(
                                Icons.notifications_none_rounded,
                                color: colors.primary,
                                size: 32,
                              ),
                              const SizedBox(height: 10),
                              Text(
                                'No notifications yet.',
                                textAlign: TextAlign.center,
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  color: colors.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                      for (final (index, (_, item)) in history.indexed) ...[
                        if (index > 0)
                          Divider(
                            height: 1,
                            color: AppTheme.cardBorder(colors),
                          ),
                        item.card,
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _checkInCard(MapEntry<String, dynamic> entry) => _card(
    icon: JourneyFlagIcon(
      color: Theme.of(context).colorScheme.onPrimaryContainer,
      size: 21,
    ),
    title: 'Continue your Journey',
    body:
        'Any updates on ${entry.value['name']}? Record your progress whenever you’re ready.',
    time: _reminderTime(context, entry.value['notified_at'] as String?),
    isRead: entry.value['read'] == true,
    onTap: entry.value['read'] != true && widget.onCheckInAction != null
        ? () => _changeNotification(
            entry.key,
            InboxAction.markRead,
            reminder: false,
          )
        : null,
    onAction: widget.onCheckInAction == null
        ? null
        : (action) => _changeNotification(entry.key, action, reminder: false),
  );

  Widget _reminderCard(
    MapEntry<String, dynamic> reminder, {
    required bool upcoming,
  }) {
    final entry = reminder.value;
    final note = (entry['note'] as String?)?.trim();
    final alertTime = _reminderTime(context, entry['remind_at'] as String?);
    final eventTime = upcoming
        ? _reminderTime(context, entry['scheduled_at'] as String?)
        : null;
    final isRead = upcoming || entry['read'] == true;
    return _card(
      icon: Icon(
        upcoming
            ? Icons.event_available_outlined
            : Icons.notifications_none_rounded,
      ),
      title: entry['title'] as String,
      body: eventTime == null
          ? (note?.isNotEmpty == true ? note : null)
          : 'Saved date · $eventTime',
      time: upcoming && alertTime != null ? 'Reminder · $alertTime' : alertTime,
      isRead: isRead,
      upcoming: upcoming,
      onAction: upcoming || widget.onReminderAction == null
          ? null
          : (action) =>
                _changeNotification(reminder.key, action, reminder: true),
      onTap:
          widget.onOpenReminder != null ||
              (!isRead && widget.onMarkReminderRead != null)
          ? () => _openReminder(reminder.key, markRead: !isRead)
          : null,
    );
  }

  String? _reminderTime(BuildContext context, String? value) {
    final instant = value == null ? null : DateTime.tryParse(value)?.toLocal();
    if (instant == null) return null;
    final date = MaterialLocalizations.of(context).formatMediumDate(instant);
    final time = TimeOfDay.fromDateTime(instant).format(context);
    return '$date at $time';
  }

  Widget _card({
    required Widget icon,
    required String title,
    required String? body,
    required bool isRead,
    bool upcoming = false,
    String? time,
    VoidCallback? onTap,
    ValueChanged<InboxAction>? onAction,
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final shape = upcoming
        ? AppTheme.cardShape(colors)
        : RoundedRectangleBorder(borderRadius: BorderRadius.circular(12));
    final cardColor = isRead
        ? (upcoming ? colors.surface : theme.scaffoldBackgroundColor)
        : Color.alphaBlend(
            colors.primary.withValues(alpha: .07),
            colors.surface,
          );
    return Padding(
      padding: EdgeInsets.only(bottom: upcoming ? 10 : 0),
      child: Material(
        color: cardColor,
        shape: shape,
        child: InkWell(
          customBorder: shape,
          onTap: onTap,
          child: Padding(
            padding: EdgeInsetsDirectional.fromSTEB(
              14,
              12,
              upcoming ? 14 : 6,
              12,
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Container(
                  width: 40,
                  height: 40,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: colors.primaryContainer.withValues(alpha: .65),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: IconTheme.merge(
                    data: IconThemeData(
                      size: 21,
                      color: colors.onPrimaryContainer,
                    ),
                    child: icon,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: isRead
                              ? FontWeight.w700
                              : FontWeight.w800,
                        ),
                      ),
                      if (body != null) ...[
                        const SizedBox(height: 4),
                        Text(
                          body,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ],
                      if (time != null) ...[
                        const SizedBox(height: 5),
                        Text(
                          time,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                if (!isRead)
                  SizedBox(
                    width: 48,
                    height: 48,
                    child: Center(
                      child: Semantics(
                        label: 'Unread',
                        child: const Icon(
                          Icons.circle,
                          size: 9,
                          color: AppTheme.logoRed,
                        ),
                      ),
                    ),
                  )
                else if (onAction != null)
                  PopupMenuButton<InboxAction>(
                    tooltip: 'Notification options',
                    enabled: !saving,
                    icon: const Icon(Icons.more_horiz_rounded),
                    constraints: const BoxConstraints(maxWidth: 220),
                    color: theme.brightness == Brightness.dark
                        ? colors.surfaceContainer
                        : colors.surface,
                    surfaceTintColor: Colors.transparent,
                    elevation: 3,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                    onSelected: onAction,
                    itemBuilder: (_) => [
                      PopupMenuItem(
                        value: InboxAction.markUnread,
                        child: Text(
                          'Mark as unread',
                          style: theme.textTheme.bodyMedium,
                        ),
                      ),
                      PopupMenuItem(
                        value: InboxAction.delete,
                        child: Text(
                          'Delete',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: colors.error,
                          ),
                        ),
                      ),
                    ],
                  )
                else if (upcoming && onTap != null)
                  Padding(
                    padding: const EdgeInsetsDirectional.only(start: 8),
                    child: Icon(
                      Icons.chevron_right_rounded,
                      color: colors.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

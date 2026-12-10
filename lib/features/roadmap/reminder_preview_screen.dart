import 'package:flutter/material.dart';

import '../../core/auth/auth_service.dart';
import '../../core/theme/app_theme.dart';
import '../../services/journey_reminder_service.dart';

class ReminderPreviewScreen extends StatefulWidget {
  const ReminderPreviewScreen({
    super.key,
    required this.journeyId,
    required this.stepIdentity,
  });
  final int journeyId;
  final String stepIdentity;

  @override
  State<ReminderPreviewScreen> createState() => _ReminderPreviewScreenState();
}

class _ReminderPreviewScreenState extends State<ReminderPreviewScreen> {
  final title = TextEditingController();
  final note = TextEditingController();
  final form = GlobalKey<FormState>();
  final auth = AuthService.instance;
  final scheduler = JourneyReminderService.instance;
  List<Map<String, dynamic>> entries = [];
  bool loading = true;
  bool saving = false;
  int? editing;
  String kind = 'appointment';
  int beforeMinutes = 1440;
  DateTime? date;
  String? error;
  String? notice;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    title.dispose();
    note.dispose();
    super.dispose();
  }

  DateTime _parse(dynamic value) {
    final text = value.toString();
    return DateTime.parse(
      text.endsWith('Z') || text.contains('+')
          ? text
          : '${text.replaceFirst(' ', 'T')}Z',
    ).toLocal();
  }

  Future<void> _load() async {
    try {
      final rows = await auth.journeyReminders();
      if (!mounted) return;
      setState(() {
        entries = rows
            .where(
              (row) =>
                  row['resident_journey_id'] == widget.journeyId &&
                  row['step_identity'] == widget.stepIdentity,
            )
            .toList();
        loading = false;
        error = null;
      });
    } on Object {
      if (mounted) {
        setState(() {
          loading = false;
          error = 'Could not load your saved dates. Connect to the internet and try again.';
        });
      }
    }
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final day = await showDatePicker(
      context: context,
      initialDate: date != null && date!.isAfter(now) ? date! : now,
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: DateTime(now.year + 10),
    );
    if (day == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: date == null
          ? TimeOfDay.fromDateTime(now)
          : TimeOfDay.fromDateTime(date!),
    );
    if (time == null || !mounted) return;
    setState(
      () =>
          date = DateTime(day.year, day.month, day.day, time.hour, time.minute),
    );
  }

  String _label(DateTime d) =>
      '${d.month}/${d.day}/${d.year} · ${TimeOfDay.fromDateTime(d).format(context)}';

  void _edit(Map<String, dynamic> entry) {
    final event = _parse(entry['scheduled_at_utc']);
    final reminder = _parse(entry['remind_at_utc']);
    setState(() {
      editing = entry['id'] as int;
      title.text = entry['title'] as String;
      note.text = entry['note'] as String? ?? '';
      kind = entry['kind'] as String;
      date = event;
      final minutes = event.difference(reminder).inMinutes;
      beforeMinutes = [0, 60, 1440].contains(minutes) ? minutes : 0;
      notice = null;
    });
  }

  void _reset() {
    editing = null;
    title.clear();
    note.clear();
    date = null;
    kind = 'appointment';
    beforeMinutes = 1440;
  }

  Future<void> _save() async {
    if (!form.currentState!.validate() || saving) return;
    final event = date;
    if (event == null) {
      setState(() => error = 'Choose the date and time.');
      return;
    }
    final remind = event.subtract(Duration(minutes: beforeMinutes));
    if (!remind.isAfter(DateTime.now())) {
      setState(() => error = 'Choose a future reminder time.');
      return;
    }
    final session = auth.token;
    setState(() {
      saving = true;
      error = null;
      notice = null;
    });
    try {
      final result = await auth.saveJourneyReminder(widget.journeyId, {
        'step_identity': widget.stepIdentity,
        'kind': kind,
        'title': title.text.trim(),
        'scheduled_at_utc': event.toUtc().toIso8601String(),
        'remind_at_utc': remind.toUtc().toIso8601String(),
        'time_zone': 'UTC',
        'note': note.text.trim().isEmpty ? null : note.text.trim(),
      }, reminderId: editing);
      if (!mounted || auth.token != session) return;
      var scheduled = false;
      try {
        if (editing != null) await scheduler.cancel(editing!);
        final permission = await scheduler.requestPermission();
        if (permission && auth.token == session) {
          await scheduler.schedule(result);
          scheduled = true;
        }
        if (auth.token != session) {
          await scheduler.cancel(result['id'] as int);
          return;
        }
      } on Object {
        scheduled = false;
      }
      if (!mounted) return;
      setState(() {
        _reset();
        notice = scheduled ? 'Date saved and phone reminder scheduled.' : 'Date saved to your account, but the phone reminder could not be scheduled. Check notification and alarm permissions.';
      });
      await _load();
    } on AuthException catch (e) {
      if (mounted) {
        setState(
          () => error = e.connectionFailure
              ? 'Connect to the internet to save this date.'
              : e.message,
        );
      }
    } on Object {
      if (mounted) {
        setState(() => error = 'Could not save this date. Please try again.');
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Future<void> _delete(Map<String, dynamic> entry) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Remove this date?'),
        content: const Text(
          'The saved date and its phone reminder will be removed.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() {
      saving = true;
      error = null;
    });
    try {
      await auth.deleteJourneyReminder(entry['id'] as int);
      var cancelled = true;
      try {
        await scheduler.cancel(entry['id'] as int);
      } on Object {
        cancelled = false;
      }
      if (mounted) {
        setState(() {
          if (editing == entry['id']) _reset();
          notice = cancelled ? 'Date removed.' : 'Date removed from your account, but the phone reminder could not be cancelled.';
        });
        await _load();
      }
    } on Object {
      if (mounted) {
        setState(
          () => error = 'Could not remove this date. Connect and try again.',
        );
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final theme = Theme.of(context);
    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(backgroundColor: theme.scaffoldBackgroundColor),
      body: SafeArea(
        child: loading
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
                children: [
                  Text(
                    'Save a date',
                    style: theme.textTheme.headlineMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Keep a date for this Journey step and choose when to be reminded.',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: colors.onSurfaceVariant,
                      height: 1.5,
                    ),
                  ),
                  if (error != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 16),
                      child: Text(
                        error!,
                        style: TextStyle(color: colors.error),
                      ),
                    ),
                  if (notice != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 16),
                      child: Text(
                        notice!,
                        style: TextStyle(color: colors.primary),
                      ),
                    ),
                  if (error != null && entries.isEmpty)
                    TextButton(
                      onPressed: saving ? null : _load,
                      child: const Text('Retry loading'),
                    ),
                  if (entries.isNotEmpty) ...[
                    const SizedBox(height: 20),
                    Text(
                      'Saved dates',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    for (final entry in entries)
                      Card(
                        child: ListTile(
                          title: Text(entry['title'] as String),
                          subtitle: Text(
                            _label(_parse(entry['scheduled_at_utc'])),
                          ),
                          trailing: Wrap(
                            children: [
                              IconButton(
                                tooltip: 'Edit date',
                                onPressed: saving ? null : () => _edit(entry),
                                icon: const Icon(Icons.edit_outlined),
                              ),
                              IconButton(
                                tooltip: 'Remove date',
                                onPressed: saving ? null : () => _delete(entry),
                                icon: const Icon(Icons.delete_outline),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                  const SizedBox(height: 24),
                  Form(
                    key: form,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        DropdownButtonFormField<String>(
                          key: ValueKey('kind:$editing:$kind'),
                          initialValue: kind,
                          decoration: const InputDecoration(
                            labelText: 'What is this date for?',
                            border: OutlineInputBorder(),
                          ),
                          items: const [
                            DropdownMenuItem(
                              value: 'appointment',
                              child: Text('Appointment'),
                            ),
                            DropdownMenuItem(
                              value: 'pickup',
                              child: Text('Pickup or release'),
                            ),
                            DropdownMenuItem(
                              value: 'delivery',
                              child: Text('Expected delivery'),
                            ),
                            DropdownMenuItem(
                              value: 'other',
                              child: Text('Other'),
                            ),
                          ],
                          onChanged: saving
                              ? null
                              : (value) => setState(() => kind = value!),
                        ),
                        const SizedBox(height: 16),
                        TextFormField(
                          controller: title,
                          maxLength: 150,
                          decoration: const InputDecoration(
                            labelText: 'Title',
                            hintText: 'e.g. Passport appointment',
                            border: OutlineInputBorder(),
                          ),
                          validator: (value) =>
                              value == null || value.trim().isEmpty
                              ? 'Enter a title.'
                              : null,
                        ),
                        const SizedBox(height: 12),
                        OutlinedButton.icon(
                          onPressed: saving ? null : _pickDate,
                          icon: const Icon(Icons.calendar_today_outlined),
                          label: Text(
                            date == null
                                ? 'Choose date and time'
                                : _label(date!),
                          ),
                        ),
                        const SizedBox(height: 16),
                        DropdownButtonFormField<int>(
                          key: ValueKey('remind:$editing:$beforeMinutes'),
                          initialValue: beforeMinutes,
                          decoration: const InputDecoration(
                            labelText: 'Remind me',
                            border: OutlineInputBorder(),
                          ),
                          items: const [
                            DropdownMenuItem(
                              value: 0,
                              child: Text('At the scheduled time'),
                            ),
                            DropdownMenuItem(
                              value: 60,
                              child: Text('1 hour before'),
                            ),
                            DropdownMenuItem(
                              value: 1440,
                              child: Text('1 day before'),
                            ),
                          ],
                          onChanged: saving
                              ? null
                              : (value) =>
                                    setState(() => beforeMinutes = value!),
                        ),
                        const SizedBox(height: 16),
                        TextFormField(
                          controller: note,
                          maxLength: 2000,
                          maxLines: 3,
                          decoration: const InputDecoration(
                            labelText: 'Note (optional)',
                            hintText: 'e.g. Bring your confirmation slip',
                            border: OutlineInputBorder(),
                          ),
                        ),
                        const SizedBox(height: 12),
                        FilledButton(
                          onPressed: saving ? null : _save,
                          style: FilledButton.styleFrom(
                            minimumSize: const Size.fromHeight(50),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(
                                AppTheme.controlRadius,
                              ),
                            ),
                          ),
                          child: Text(
                            saving
                                ? 'Saving…'
                                : editing == null
                                ? 'Save date'
                                : 'Save changes',
                          ),
                        ),
                        if (editing != null)
                          TextButton(
                            onPressed: saving ? null : () => setState(_reset),
                            child: const Text('Cancel editing'),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

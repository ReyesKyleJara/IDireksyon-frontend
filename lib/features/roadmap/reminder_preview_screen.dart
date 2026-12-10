import 'package:flutter/material.dart';

import '../../core/auth/auth_service.dart';
import '../../core/theme/app_theme.dart';
import '../../services/journey_reminder_service.dart';

typedef SavedJourneyDate = ({Map<String, dynamic> entry, bool scheduled});

class ReminderPreviewScreen extends StatefulWidget {
  const ReminderPreviewScreen({
    super.key,
    required this.journeyId,
    required this.stepIdentity,
    this.initialEntry,
  });
  final int journeyId;
  final String stepIdentity;
  final Map<String, dynamic>? initialEntry;

  @override
  State<ReminderPreviewScreen> createState() => _ReminderPreviewScreenState();
}

class _ReminderPreviewScreenState extends State<ReminderPreviewScreen> {
  final title = TextEditingController();
  final note = TextEditingController();
  final form = GlobalKey<FormState>();
  final _scroll = ScrollController();
  final auth = AuthService.instance;
  final scheduler = JourneyReminderService.instance;
  bool saving = false;
  int? get editing => widget.initialEntry?['id'] as int?;
  String kind = 'appointment';
  int beforeMinutes = 1440;
  DateTime? date;
  String? error;
  DateTime? get reminderTime =>
      date?.subtract(Duration(minutes: beforeMinutes));

  @override
  void initState() {
    super.initState();
    final entry = widget.initialEntry;
    if (entry == null) return;
    title.text = entry['title'] as String;
    note.text = entry['note'] as String? ?? '';
    kind = entry['kind'] as String;
    final event = JourneyReminderService.parseTime(entry['scheduled_at_utc']);
    final reminder = JourneyReminderService.parseTime(entry['remind_at_utc']);
    date = event?.toLocal();
    if (event != null && reminder != null) {
      final minutes = event.difference(reminder).inMinutes;
      beforeMinutes = [0, 60, 1440].contains(minutes) ? minutes : 0;
    }
  }

  @override
  void dispose() {
    title.dispose();
    note.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _showFeedback() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _scroll.hasClients) {
        _scroll.animateTo(
          0,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Widget _fieldLabel(String label) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Text(
      label,
      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
    ),
  );

  InputDecoration _fieldDecoration({String? hint, Widget? suffix}) {
    final colors = Theme.of(context).colorScheme;
    return InputDecoration(
      hintText: hint,
      suffixIcon: suffix,
      counterText: '',
      filled: true,
      fillColor: colors.surface,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 17),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: colors.outlineVariant),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: colors.primary, width: 1.5),
      ),
      errorMaxLines: 3,
    );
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

  Future<void> _save() async {
    if (!form.currentState!.validate() || saving) return;
    final event = date;
    if (event == null) {
      setState(() => error = 'Choose the date and time.');
      _showFeedback();
      return;
    }
    final remind = reminderTime!;
    if (!remind.isAfter(DateTime.now())) {
      setState(() => error = 'Choose a future reminder time.');
      _showFeedback();
      return;
    }
    final session = auth.token;
    setState(() {
      saving = true;
      error = null;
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
          scheduled = await scheduler.schedule(result);
          if (auth.token != session && scheduled) {
            await scheduler.cancel(result['id'] as int);
          }
        }
      } on Object {
        scheduled = false;
      }
      if (!mounted || auth.token != session) return;
      Navigator.of(context)
          .pop<SavedJourneyDate>((entry: result, scheduled: scheduled));
    } on AuthException catch (e) {
      if (mounted) {
        setState(
          () => error = e.connectionFailure
              ? 'Connect to the internet to save this date.'
              : e.httpStatus == 404 || (e.httpStatus ?? 0) >= 500
              ? 'Dates are temporarily unavailable. Please try again later.'
              : e.message,
        );
      }
    } on Object {
      if (mounted) {
        setState(() => error = 'Could not save this date. Please try again.');
      }
    } finally {
      if (mounted && error != null) _showFeedback();
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final theme = Theme.of(context);
    final reminder = reminderTime;
    return PopScope(
      canPop: !saving,
      child: Scaffold(
        backgroundColor: theme.scaffoldBackgroundColor,
        appBar: AppBar(backgroundColor: theme.scaffoldBackgroundColor),
        body: SafeArea(
          child: ListView(
            controller: _scroll,
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
            children: [
              Text(
                editing == null ? 'Save a date' : 'Edit saved date',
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
                  child: Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: colors.errorContainer.withValues(alpha: .45),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          error!,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colors.onErrorContainer,
                            height: 1.4,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              const SizedBox(height: 24),
              Form(
                key: form,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _fieldLabel('What is this date for?'),
                    DropdownButtonFormField<String>(
                      key: ValueKey('kind:$editing:$kind'),
                      initialValue: kind,
                      isExpanded: true,
                      dropdownColor: colors.surface,
                      decoration: _fieldDecoration(),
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
                        DropdownMenuItem(value: 'other', child: Text('Other')),
                      ],
                      onChanged: saving
                          ? null
                          : (value) => setState(() => kind = value!),
                    ),
                    const SizedBox(height: 20),
                    _fieldLabel('Title'),
                    TextFormField(
                      controller: title,
                      maxLength: 150,
                      decoration: _fieldDecoration(
                        hint: 'e.g. Passport appointment',
                      ),
                      validator: (value) =>
                          value == null || value.trim().isEmpty
                          ? 'Enter a title.'
                          : null,
                    ),
                    const SizedBox(height: 20),
                    _fieldLabel('Date and time'),
                    OutlinedButton(
                      onPressed: saving ? null : _pickDate,
                      style: OutlinedButton.styleFrom(
                        backgroundColor: colors.surface,
                        foregroundColor: colors.onSurface,
                        minimumSize: const Size.fromHeight(56),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 17,
                        ),
                        side: BorderSide(color: colors.outlineVariant),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              date == null
                                  ? 'Choose date and time'
                                  : formatJourneyDate(context, date!),
                              style: TextStyle(
                                color: date == null
                                    ? colors.onSurfaceVariant
                                    : colors.onSurface,
                              ),
                            ),
                          ),
                          Icon(
                            Icons.calendar_today_outlined,
                            size: 20,
                            color: colors.primary,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),
                    _fieldLabel('Remind me'),
                    DropdownButtonFormField<int>(
                      key: ValueKey('remind:$editing:$beforeMinutes'),
                      initialValue: beforeMinutes,
                      isExpanded: true,
                      dropdownColor: colors.surface,
                      decoration: _fieldDecoration(),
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
                          : (value) => setState(() => beforeMinutes = value!),
                    ),
                    if (reminder != null) ...[
                      const SizedBox(height: 10),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            Icons.notifications_outlined,
                            size: 18,
                            color: colors.primary,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              reminder.isAfter(DateTime.now())
                                  ? 'Reminder time · ${formatJourneyDate(context, reminder)}'
                                  : 'Choose a reminder time in the future.',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                    const SizedBox(height: 20),
                    _fieldLabel('Note (optional)'),
                    TextFormField(
                      controller: note,
                      maxLength: 2000,
                      maxLines: 3,
                      decoration: _fieldDecoration(
                        hint: 'e.g. Bring your confirmation slip',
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
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

String formatJourneyDate(BuildContext context, DateTime date) {
  final local = date.toLocal();
  final labels = MaterialLocalizations.of(context);
  final time = TimeOfDay.fromDateTime(local).format(context);
  return '${labels.formatMediumDate(local)} at $time';
}

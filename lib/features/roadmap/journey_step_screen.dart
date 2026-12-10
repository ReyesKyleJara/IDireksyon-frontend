import 'roadmap_dialog.dart';
import 'reminder_preview_screen.dart';

import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';

import '../../core/theme/app_theme.dart';
import '../../core/auth/auth_service.dart';
import '../../core/widgets/app_error_dialog.dart';
import '../../models/roadmap_plan.dart';
import '../../services/journey_reminder_service.dart';
import '../ids/guide_steps.dart';
import '../ids/id_details_screen.dart';
import '../tutorial/diro_tour.dart';

/// A journey milestone's saved guide. Request methods stay in catalog details.
class JourneyStepScreen extends StatefulWidget {
  const JourneyStepScreen({
    super.key,
    required this.step,
    this.completedIdentities = const {},
    this.onSave,
    this.guideId,
    this.journeyId,
    this.diroTour,
  });

  final RoadmapPlanStep step;
  final DiroTour? diroTour;
  final Set<String> completedIdentities;
  final int? guideId;
  final int? journeyId;
  final Future<Set<String>> Function(String identity, bool completed)? onSave;

  @override
  State<JourneyStepScreen> createState() => _JourneyStepScreenState();
}

class _JourneyStepScreenState extends State<JourneyStepScreen> {
  late Set<String> _completed = {...widget.completedIdentities};
  bool _saving = false;

  Future<void> _save(String identity, bool completed) async {
    final onSave = widget.onSave;
    if (_saving || onSave == null) return;
    final parent = identity == widget.step.identity;
    final guide = widget.step.applicationSteps;
    final finishesLegacy =
        !parent &&
        completed &&
        !widget.step.explicitMilestone &&
        guide.isNotEmpty &&
        guide.every(
          (row) =>
              '${widget.step.identity}:guide:${row['id']}' == identity ||
              _completed.contains('${widget.step.identity}:guide:${row['id']}'),
        );
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => RoadmapDialog(
        title: Text(
          parent && completed || finishesLegacy
              ? 'Have you received ${widget.step.name}?'
              : completed
              ? 'Mark as completed?'
              : 'Undo completion?',
        ),
        content: Text(
          parent && completed
              ? (widget.step.explicitMilestone
                    ? 'Confirm that you received this ID or document. It will be added to My IDs & Docs.'
                    : 'Confirm that you received this ID or document. It will be added to My IDs & Docs and its guide steps will be marked completed.')
              : finishesLegacy
              ? 'Completing this last step will add ${widget.step.name} to My IDs & Docs as acquired. Confirm that you received it.'
              : completed
              ? 'Record this step as done?'
              : 'This reopens the milestone. Any item already added to My IDs & Docs stays there; you can update My IDs & Docs separately.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(completed ? 'Confirm' : 'Undo'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _saving = true);
    try {
      final saved = await onSave(identity, completed);
      if (mounted) {
        setState(() => _completed = {...saved});
      }
    } catch (_) {
      if (mounted) {
        showAppError(context, 'Progress was not saved. Please try again.');
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _openCatalog() {
    final step = widget.step;
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => IdDetailsScreen(
          governmentId: step.id,
          recordType: step.type,
          idName: step.name,
          showRequestMethodsFirst: step.type == 'document',
        ),
      ),
    );
  }

  void _openGuideStep(int id) {
    final onSave = widget.onSave;
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => JourneyStepScreen(
          step: widget.step,
          guideId: id,
          journeyId: widget.journeyId,
          completedIdentities: _completed,
          onSave: onSave == null
              ? null
              : (identity, completed) async {
                  final saved = await onSave(identity, completed);
                  if (mounted) setState(() => _completed = {...saved});
                  return saved;
                },
        ),
      ),
    );
  }

  Widget _bottomAction({
    required String label,
    required VoidCallback? onPressed,
    required bool completed,
  }) => SafeArea(
    top: false,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(
        AppTheme.pageGutter,
        12,
        AppTheme.pageGutter,
        12,
      ),
      child: Center(
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: onPressed,
              style: FilledButton.styleFrom(
                backgroundColor: completed
                    ? Theme.of(context).colorScheme.primaryContainer
                    : const Color(0xFF124680),
                foregroundColor: completed
                    ? Theme.of(context).colorScheme.onPrimaryContainer
                    : Colors.white,
                minimumSize: const Size.fromHeight(48),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppTheme.controlRadius),
                ),
              ),
              child: Text(_saving ? 'Saving…' : label),
            ),
          ),
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => DiroTourHost(
    tour: widget.diroTour,
    area: 'practiceGuide',
    onContinue: () => Navigator.of(context).pop(),
    onSkip: () => Navigator.of(context).popUntil((route) => route.isFirst),
    child: _buildPage(context),
  );

  Widget _buildPage(BuildContext context) {
    final step = widget.step;
    final canSave = widget.onSave != null;
    final savedGuide = (step.journeyPath['guide'] as List? ?? const [])
        .whereType<Map>()
        .map((row) => Map<String, dynamic>.from(row))
        .toList();
    final fullGuide = canSave && savedGuide.isNotEmpty
        ? savedGuide
        : step.applicationSteps;
    final guideId = widget.guideId;
    final index = guideId == null
        ? -1
        : fullGuide.indexWhere((row) => row['id'] == guideId);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final appBar = AppBar(
      backgroundColor: theme.scaffoldBackgroundColor,
      scrolledUnderElevation: 0,
    );
    if (index >= 0) {
      final identity = '${step.identity}:guide:$guideId';
      final finished = _completed.contains(identity);
      return Scaffold(
        appBar: appBar,
        body: SafeArea(
          top: false,
          bottom: false,
          child: GuideSteps.detail(
            steps: fullGuide,
            path: step.journeyPath,
            detailIndex: index,
            recordName: step.name,
            onOpenRecord: _openCatalog,
            detailFooter: canSave && widget.journeyId != null
                ? _StepReminders(
                    key: ValueKey((widget.journeyId, identity)),
                    journeyId: widget.journeyId!,
                    identity: identity,
                  )
                : null,
          ),
        ),
        bottomNavigationBar: canSave
            ? _bottomAction(
                completed: finished,
                label: finished ? 'Undo completion' : 'Mark as Completed',
                onPressed: _saving ? null : () => _save(identity, !finished),
              )
            : null,
      );
    }

    final guide = guideId == null ? fullGuide : <Map<String, dynamic>>[];
    final completedIds = {
      for (final row in guide)
        if (row['id'] is int &&
            _completed.contains('${step.identity}:guide:${row['id']}'))
          row['id'] as int,
    };
    final done = completedIds.length;
    final finished = _completed.contains(step.identity);
    return Scaffold(
      appBar: appBar,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                DiroTarget(
                  tour: widget.diroTour,
                  id: 'guideIntro',
                  child: Text(
                    step.name,
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                if (canSave && guideId == null)
                  Text(
                    guide.isEmpty
                        ? 'Prepare this milestone using the available guide.'
                        : '$done of ${guide.length} application steps completed',
                    style: TextStyle(color: colors.onSurfaceVariant),
                  ),
                if (canSave && guideId == null && guide.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  LinearProgressIndicator(
                    value: done / guide.length,
                    backgroundColor: colors.outlineVariant,
                    minHeight: 5,
                    borderRadius: BorderRadius.circular(8),
                  ),
                ],
                TextButton.icon(
                  onPressed: _openCatalog,
                  icon: const Icon(Icons.info_outline_rounded, size: 18),
                  label: Text(
                    step.type == 'document'
                        ? 'Requirements & request guides'
                        : 'Requirements & details',
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: guide.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        canSave && guideId == null
                            ? 'Open the guide above to review the available information. Mark this milestone complete when you have finished.'
                            : 'Open the record details to review the available guidance.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: colors.onSurfaceVariant),
                      ),
                    ),
                  )
                : GuideSteps(
                    steps: guide,
                    showHeading: false,
                    path: step.journeyPath,
                    completedIds: completedIds,
                    onOpenStep: _openGuideStep,
                  ),
          ),
        ],
      ),
      bottomNavigationBar: !canSave || guideId != null
          ? null
          : _bottomAction(
              completed: finished,
              label: finished
                  ? 'Undo milestone completion'
                  : 'I’ve received this ID or document',
              onPressed:
                  _saving ||
                      (step.explicitMilestone &&
                          !finished &&
                          done < guide.length)
                  ? null
                  : () => _save(step.identity, !finished),
            ),
    );
  }
}

enum _ReminderAction { edit, delete }

class _StepReminders extends StatefulWidget {
  const _StepReminders({
    super.key,
    required this.journeyId,
    required this.identity,
  });

  final int journeyId;
  final String identity;

  @override
  State<_StepReminders> createState() => _StepRemindersState();
}

class _StepRemindersState extends State<_StepReminders> {
  final _auth = AuthService.instance;
  final _scheduler = JourneyReminderService.instance;
  List<Map<String, dynamic>> _rows = [];
  Set<int> _scheduled = {};
  bool _loading = true;
  String? _loadError;
  bool _canRetry = true;
  int? _deleting;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final session = _auth.token;
    try {
      final rows = (await _auth.journeyReminders())
          .where(
            (row) =>
                row['resident_journey_id'] == widget.journeyId &&
                row['step_identity'] == widget.identity &&
                row['id'] is int,
          )
          .toList();
      final scheduled = rows.isEmpty
          ? <int>{}
          : await _scheduler.scheduledIds().timeout(
              const Duration(seconds: 3),
              onTimeout: () => <int>{},
            );
      if (!mounted || _auth.token != session) return;
      setState(() {
        _rows = rows;
        _scheduled = scheduled;
        _loadError = null;
      });
    } on AuthException catch (e) {
      if (mounted && _auth.token == session) {
        setState(() {
          _canRetry = e.httpStatus != 401;
          _loadError = e.connectionFailure
              ? 'Connect to the internet to see saved dates.'
              : _canRetry
              ? 'Saved dates are temporarily unavailable.'
              : 'Your session has expired. Please sign in again.';
        });
      }
    } on Object {
      if (mounted && _auth.token == session) {
        setState(() {
          _canRetry = true;
          _loadError = 'Saved dates are temporarily unavailable.';
        });
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _openEditor([Map<String, dynamic>? entry]) async {
    final session = _auth.token;
    final result = await Navigator.of(context).push<SavedJourneyDate>(
      MaterialPageRoute(
        builder: (_) => ReminderPreviewScreen(
          journeyId: widget.journeyId,
          stepIdentity: widget.identity,
          initialEntry: entry,
        ),
      ),
    );
    if (!mounted || result == null || _auth.token != session) return;

    final id = result.entry['id'] as int;
    setState(() {
      final index = _rows.indexWhere((row) => row['id'] == id);
      if (index == -1) {
        _rows.add(result.entry);
      } else {
        _rows[index] = result.entry;
      }
      if (result.scheduled) {
        _scheduled.add(id);
      } else {
        _scheduled.remove(id);
      }
    });
  }

  Future<void> _delete(int id) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => RoadmapDialog(
        title: const Text('Delete this reminder?'),
        content: const Text(
          'The saved date and its phone alert will be removed.',
        ),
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
    if (!mounted || confirmed != true || _deleting != null) return;
    final session = _auth.token;
    setState(() => _deleting = id);
    try {
      await _auth.deleteJourneyReminder(id);
      if (_auth.token != session) return;
      if (mounted) {
        setState(() {
          _rows.removeWhere((row) => row['id'] == id);
          _scheduled.remove(id);
        });
      }
      try {
        await _scheduler.cancel(id);
      } on Object {
        if (mounted && _auth.token == session) {
          showAppError(
            context,
            'Date deleted, but the phone alert could not be cancelled.',
          );
        }
      }
    } on Object {
      if (mounted && _auth.token == session) {
        showAppError(context, 'Could not delete this date. Please try again.');
      }
    } finally {
      if (mounted) setState(() => _deleting = null);
    }
  }

  Future<void> _openPhoneSettings() async {
    try {
      if (await Geolocator.openAppSettings()) return;
    } on Object {
      // Some devices cannot open settings directly from the app.
    }
    if (mounted) {
      showAppError(context, 'Open IDireksyon’s app settings on your phone.');
    }
  }

  Widget _card(BuildContext context, Map<String, dynamic> entry) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final id = entry['id'] as int;
    final date = JourneyReminderService.parseTime(entry['scheduled_at_utc']);
    final reminder = JourneyReminderService.parseTime(entry['remind_at_utc']);
    final past = reminder != null && !reminder.isAfter(DateTime.now());
    final scheduled = reminder != null && !past && _scheduled.contains(id);
    final message = scheduled
        ? 'We’ll remind you on ${formatJourneyDate(context, reminder)}.'
        : past
        ? 'Reminder time has passed.'
        : 'Date saved. No phone alert scheduled.';
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      elevation: 0,
      color: colors.surface,
      shape: AppTheme.cardShape(colors),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 4, 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Icon(
                Icons.event_note_outlined,
                size: 20,
                color: colors.primary,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    entry['title'] as String,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (date != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      formatJourneyDate(context, date),
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                  const SizedBox(height: 8),
                  Text(
                    message,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheduled
                          ? colors.primary
                          : colors.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (!scheduled && !past && _scheduler.supported)
                    TextButton(
                      onPressed: _openPhoneSettings,
                      child: const Text('Phone settings'),
                    ),
                ],
              ),
            ),
            PopupMenuButton<_ReminderAction>(
              tooltip: 'Reminder options',
              enabled: _deleting == null,
              onSelected: (action) => switch (action) {
                _ReminderAction.edit => _openEditor(entry),
                _ReminderAction.delete => _delete(id),
              },
              itemBuilder: (_) => const [
                PopupMenuItem(value: _ReminderAction.edit, child: Text('Edit')),
                PopupMenuItem(
                  value: _ReminderAction.delete,
                  child: Text('Delete'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Material(
      color: colors.surfaceContainerLow,
      shape: AppTheme.cardShape(colors),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _rows.isEmpty ? 'Have a date to remember?' : 'Saved dates',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            if (_rows.isEmpty && !_loading && _loadError == null) ...[
              const SizedBox(height: 6),
              Text(
                'Add an appointment, pickup, or delivery date and choose when to be reminded.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ],
            const SizedBox(height: 10),
            if (_loading) const LinearProgressIndicator(),
            if (_loadError case final message?)
              Text(message, style: theme.textTheme.bodySmall),
            if (_loadError != null && _canRetry)
              TextButton(
                onPressed: _loading || _deleting != null
                    ? null
                    : () {
                        setState(() => _loading = true);
                        _load();
                      },
                child: const Text('Retry loading saved dates'),
              ),
            for (final entry in _rows) _card(context, entry),
            OutlinedButton.icon(
              onPressed: _loading || _deleting != null
                  ? null
                  : () => _openEditor(),
              icon: const Icon(Icons.add_rounded, size: 18),
              label: const Text('Add a date'),
            ),
          ],
        ),
      ),
    );
  }
}

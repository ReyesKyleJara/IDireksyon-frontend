import 'roadmap_dialog.dart';
import 'reminder_preview_screen.dart';

import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../core/auth/auth_service.dart';
import '../../core/widgets/app_error_dialog.dart';
import '../../models/roadmap_plan.dart';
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
  Future<List<Map<String, dynamic>>>? _reminderRows;

  @override
  void initState() {
    super.initState();
    if (widget.journeyId != null && widget.guideId != null) {
      _reminderRows = AuthService.instance.journeyReminders();
    }
  }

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
                ? _reminderPreview(context, identity)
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

  Widget _reminderPreview(BuildContext context, String identity) {
    final colors = Theme.of(context).colorScheme;
    return Material(
      color: colors.surfaceContainerLow,
      shape: AppTheme.cardShape(colors),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.event_note_rounded, color: colors.primary, size: 21),
                const SizedBox(width: 9),
                Expanded(
                  child: Text(
                    'Have a date to remember?',
                    style: Theme.of(context).textTheme.titleSmall
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'Save a date for an appointment, pickup, or another step.',
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: colors.onSurfaceVariant, height: 1.4),
            ),
            const SizedBox(height: 10),
            FutureBuilder<List<Map<String, dynamic>>>(
              future: _reminderRows,
              builder: (context, snapshot) {
                final rows = (snapshot.data ?? [])
                    .where(
                      (row) =>
                          row['resident_journey_id'] == widget.journeyId &&
                          row['step_identity'] == identity,
                    )
                    .toList();
                if (rows.isEmpty) return const SizedBox.shrink();
                return Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final row in rows)
                        Builder(
                          builder: (context) {
                            final raw = '${row['scheduled_at_utc']}'
                                .replaceFirst(' ', 'T');
                            final date = DateTime.tryParse(
                              raw.endsWith('Z') ? raw : '${raw}Z',
                            )?.toLocal();
                            final formatted = date == null
                                ? ''
                                : ' · ${date.month}/${date.day}/${date.year} ${TimeOfDay.fromDateTime(date).format(context)}';
                            return Text(
                              '${row['title']}$formatted',
                              style: Theme.of(context).textTheme.labelLarge
                                  ?.copyWith(
                                    color: colors.primary,
                                    fontWeight: FontWeight.w700,
                                  ),
                            );
                          },
                        ),
                    ],
                  ),
                );
              },
            ),
            OutlinedButton.icon(
              onPressed: () async {
                await Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => ReminderPreviewScreen(
                      journeyId: widget.journeyId!,
                      stepIdentity: identity,
                    ),
                  ),
                );
                if (mounted) {
                  setState(
                    () =>
                        _reminderRows = AuthService.instance.journeyReminders(),
                  );
                }
              },
              icon: const Icon(Icons.add_rounded, size: 18),
              label: const Text('Add a date'),
            ),
          ],
        ),
      ),
    );
  }
}

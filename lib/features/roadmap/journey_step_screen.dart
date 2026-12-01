import 'package:flutter/material.dart';

import '../../core/widgets/app_error_dialog.dart';
import '../../models/roadmap_plan.dart';
import '../ids/guide_steps.dart';
import '../ids/id_details_screen.dart';

/// A journey milestone's saved guide. Request methods stay in catalog details.
class JourneyStepScreen extends StatefulWidget {
  const JourneyStepScreen({
    super.key,
    required this.step,
    this.completedIdentities = const {},
    this.onSave,
    this.guideId,
  });

  final RoadmapPlanStep step;
  final Set<String> completedIdentities;
  final int? guideId;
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
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(completed ? 'Mark as completed?' : 'Undo completion?'),
        content: Text(
          parent && completed
              ? (widget.step.explicitMilestone
                    ? 'Confirm that you finished this application milestone.'
                    : 'Confirm that you have finished this milestone. This records its guide steps as completed too.')
              : completed
              ? 'Record this step as done?'
              : 'This reopens the milestone so you can continue later.',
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
      if (mounted) setState(() => _completed = {...saved});
    } catch (_) {
      if (mounted) {
        showAppError(context, 'Progress was not saved. Please try again.');
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final step = widget.step;
    final canSave = widget.onSave != null;
    final fullGuide = canSave
        ? (step.journeyPath['guide'] as List? ?? const [])
              .whereType<Map>()
              .map((row) => Map<String, dynamic>.from(row))
              .toList()
        : step.applicationSteps;
    final guide = widget.guideId == null
        ? fullGuide
        : fullGuide.where((row) => row['id'] == widget.guideId).toList();
    final done = guide
        .where(
          (row) => _completed.contains('${step.identity}:guide:${row['id']}'),
        )
        .length;
    final finished = _completed.contains(step.identity);
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Journey step')),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  step.name,
                  style: Theme.of(context).textTheme.headlineSmall
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 8),
                if (canSave && widget.guideId == null)
                  Text(
                    guide.isEmpty
                        ? 'Prepare this milestone using the available guide.'
                        : '$done of ${guide.length} application steps completed',
                    style: TextStyle(color: colors.onSurfaceVariant),
                  ),
                if (canSave && widget.guideId == null && guide.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  LinearProgressIndicator(
                    value: done / guide.length,
                    backgroundColor: colors.outlineVariant,
                    minHeight: 5,
                    borderRadius: BorderRadius.circular(8),
                  ),
                ],
                TextButton.icon(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => IdDetailsScreen(
                        governmentId: step.id,
                        recordType: step.type,
                        idName: step.name,
                        showRequestMethodsFirst: step.type == 'document',
                      ),
                    ),
                  ),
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
                        canSave
                            ? 'Open the guide above to review the available information. Mark this milestone complete when you have finished.'
                            : 'Open the record details to review the available guidance.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: colors.onSurfaceVariant),
                      ),
                    ),
                  )
                : GuideSteps(
                    steps: guide,
                    singleExpanded: true,
                    expandFirst: widget.guideId != null,
                    showHeading: false,
                    path: step.journeyPath,
                    completedIds: {
                      for (final row in guide)
                        if (row['id'] is int &&
                            _completed.contains(
                              '${step.identity}:guide:${row['id']}',
                            ))
                          row['id'] as int,
                    },
                    saving: _saving,
                    onToggleCompleted: !canSave
                        ? null
                        : (id) {
                            final identity = '${step.identity}:guide:$id';
                            _save(identity, !_completed.contains(identity));
                          },
                  ),
          ),
        ],
      ),
      bottomNavigationBar: !canSave || widget.guideId != null
          ? null
          : SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
                child: FilledButton(
                  onPressed:
                      _saving ||
                          (step.explicitMilestone &&
                              !finished &&
                              done < guide.length)
                      ? null
                      : () => _save(step.identity, !finished),
                  child: Text(
                    _saving
                        ? 'Saving…'
                        : finished
                        ? 'Undo milestone completion'
                        : 'Mark milestone completed',
                  ),
                ),
              ),
            ),
    );
  }
}

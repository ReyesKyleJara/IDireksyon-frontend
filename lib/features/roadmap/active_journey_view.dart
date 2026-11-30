import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/app_motion.dart';
import '../../models/roadmap_plan.dart';
import '../../services/api_service.dart';
import '../ids/id_details_screen.dart';
import '../ids/guide_steps.dart';
import 'roadmap_widgets.dart';

class _GuideJourneyStep extends StatelessWidget {
  const _GuideJourneyStep({
    required this.number,
    required this.guide,
    required this.identity,
    required this.completed,
    required this.onCompletion,
    required this.owner,
  });
  final int number;
  final Map<String, dynamic> guide;
  final String identity;
  final bool completed;
  final Future<bool> Function(String, bool)? onCompletion;
  final RoadmapPlanStep owner;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Card(
        child: ListTile(
          leading: CircleAvatar(child: Text('$number')),
          title: Text(
            '${guide['title']}',
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          subtitle: Text(completed ? 'Completed' : 'Tap to view step'),
          trailing: Icon(
            completed
                ? Icons.check_circle_rounded
                : Icons.chevron_right_rounded,
            color: colors.primary,
          ),
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => JourneyGuideDetail(
                number: number,
                guide: guide,
                identity: identity,
                completed: completed,
                onCompletion: onCompletion,
                owner: owner,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class JourneyGuideDetail extends StatefulWidget {
  const JourneyGuideDetail({
    super.key,
    required this.number,
    required this.guide,
    required this.identity,
    required this.completed,
    required this.onCompletion,
    required this.owner,
  });
  final int number;
  final Map<String, dynamic> guide;
  final String identity;
  final bool completed;
  final Future<bool> Function(String, bool)? onCompletion;
  final RoadmapPlanStep owner;

  @override
  State<JourneyGuideDetail> createState() => _JourneyGuideDetailState();
}

class _JourneyGuideDetailState extends State<JourneyGuideDetail> {
  bool saving = false;
  late final Future<Map<String, dynamic>?> path = _loadPath();

  Future<Map<String, dynamic>?> _loadPath() async {
    final blocks = (widget.guide['blocks'] as List? ?? const []).whereType<Map>();
    if (!blocks.any((block) => ['requirements', 'fees', 'offices', 'processing_time'].contains(block['type']))) return {};
    try {
      final detail = widget.owner.type == 'document'
          ? await ApiService.getDocument(widget.owner.id)
          : await ApiService.getGovernmentId(widget.owner.id);
      return detail.requestPaths.where((candidate) =>
          (candidate['guide'] as List? ?? const []).whereType<Map>().any((step) => step['id'] == widget.guide['id'])).firstOrNull;
    } catch (_) {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text('Step ${widget.number}')),
    body: FutureBuilder<Map<String, dynamic>?>(
      future: path,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
        return Column(children: [
          if (snapshot.data == null)
            const Padding(padding: EdgeInsets.all(16), child: Text('Some linked details could not be loaded. Check the ID or document details for the latest information.')),
          Expanded(child: GuideSteps(steps: [widget.guide], path: snapshot.data ?? const {}, initiallyOpen: true, startingNumber: widget.number)),
        ]);
      },
    ),
    bottomNavigationBar: widget.onCompletion == null ? null : SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: FilledButton(
          onPressed: widget.onCompletion == null || saving
              ? null
              : () async {
                  setState(() => saving = true);
                  final saved = await widget.onCompletion!(
                    widget.identity,
                    !widget.completed,
                  );
                  if (!context.mounted) return;
                  if (saved) {
                    Navigator.pop(context);
                  } else {
                    setState(() => saving = false);
                  }
                },
          child: Text(
            widget.completed ? 'Mark as not completed' : 'Mark as Completed',
          ),
        ),
      ),
    ),
  );
}

/// Active progress is explicit completion, never Inventory or prerequisite readiness.
class ActiveJourneyView extends StatelessWidget {
  const ActiveJourneyView({
    super.key,
    required this.title,
    required this.steps,
    this.fallbackTitles = const [],
    this.completedStepIdentities = const {},
    this.expanded = true,
    this.onOpen,
    this.onResolve,
    this.onComplete,
    this.onUndo,
    this.onGuideCompletion,
    this.onInventoryDecision,
    this.savedChoices = const [],
    this.onChangeChoice,
    this.onRefresh,
    this.onRemove,
    this.saving = false,
    this.savingStep,
  });

  final String title;
  final List<RoadmapPlanStep> steps;
  final List<String> fallbackTitles;
  final Set<String> completedStepIdentities;
  final bool expanded;
  final VoidCallback? onOpen;
  final ValueChanged<RoadmapPlanStep>? onResolve;
  final ValueChanged<RoadmapPlanStep>? onComplete;
  final ValueChanged<RoadmapPlanStep>? onUndo;
  final Future<bool> Function(String identity, bool completed)?
  onGuideCompletion;
  final void Function(RoadmapPlanStep, bool)? onInventoryDecision;
  final List<Map<String, dynamic>> savedChoices;
  final ValueChanged<Map<String, dynamic>>? onChangeChoice;
  final VoidCallback? onRefresh;
  final VoidCallback? onRemove;
  final bool saving;

  /// The step being saved; other steps stay disabled but keep their label.
  final String? savingStep;

  List<RoadmapPlanStep> _waitingOn(RoadmapPlanStep step) =>
      waitingOnSteps(step, steps, completedStepIdentities);

  bool _isOpen(RoadmapPlanStep step) =>
      step.isActionable &&
      !completedStepIdentities.contains(step.identity) &&
      _waitingOn(step).isEmpty;

  /// The order is a suggestion, so any unfinished step can be recorded.
  bool _canComplete(RoadmapPlanStep step) =>
      step.isActionable &&
      !completedStepIdentities.contains(step.identity) &&
      _waitingOn(step).isEmpty &&
      (!step.inventoryAvailable || step.inventoryDecision != null);

  String? _detail(int index, int current) {
    if (steps.isEmpty) return index == current ? _currentDetail : null;
    final step = steps[index];
    if (step.needsConfirmation) return step.message;
    if (step.isManualPreparation) {
      return 'Prepare ${step.name} yourself, then mark this step as completed when ready.';
    }
    if (step.isUnresolved) {
      return 'Review this requirement before continuing with your journey.';
    }
    final waiting = _waitingOn(step);
    if (waiting.isNotEmpty) {
      return 'Complete ${waiting.map((item) => item.name).join(', ')} first.';
    }
    if (index == current) return _currentDetail;
    return null;
  }

  static const _currentDetail =
      'Prepare this step first so you can continue your journey.';

  @override
  Widget build(BuildContext context) {
    final progressIds = <String>[
      for (final step in steps)
        if (step.countsForProgress)
          ...step.tracksGuide && step.applicationSteps.any((guide) => guide['id'] is int)
              ? step.applicationSteps.where((guide) => guide['id'] is int).map((guide) => '${step.identity}:guide:${guide['id']}')
              : [step.identity],
    ];
    final count = steps.isEmpty ? fallbackTitles.length : progressIds.length;
    final rowCount = steps.isEmpty ? fallbackTitles.length : steps.length;
    final completed = progressIds
        .where(completedStepIdentities.contains)
        .length;
    final progress = count == 0 ? 0.0 : completed / count;
    final current = steps.isEmpty ? 0 : steps.indexWhere(_isOpen);
    final goals = steps
        .where((step) => step.selected && !step.isUnresolved)
        .toList();
    final singleTarget = goals.length == 1;
    String stageLabel(RoadmapPlanStep step) {
      if (step.selected) return 'Apply for ${step.name}';
      if (step.type == 'government_id' && !step.inventoryAvailable) return 'Get ${step.name}';
      return 'Check your requirements';
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (expanded && (onRefresh != null || onRemove != null))
          Row(
            children: [
              Expanded(
                child: Text(
                  'Your Roadmap',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
              PopupMenuButton<String>(
                tooltip: 'Roadmap options',
                enabled: !saving,
                icon: const Icon(Icons.more_horiz_rounded),
                position: PopupMenuPosition.under,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                onSelected: (action) {
                  if (action == 'review') onRefresh?.call();
                  if (action == 'remove') onRemove?.call();
                },
                itemBuilder: (context) => [
                  if (steps.any((step) => step.catalogNotice != null) &&
                      onRefresh != null)
                    const PopupMenuItem(
                      value: 'review',
                      child: ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(Icons.refresh_rounded),
                        title: Text('Review updated Roadmap'),
                      ),
                    ),
                  if (onRemove != null)
                    PopupMenuItem(
                      value: 'remove',
                      child: ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(
                          Icons.delete_outline_rounded,
                          color: Theme.of(context).colorScheme.error,
                        ),
                        title: Text(
                          'Remove this Roadmap',
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.error,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        _JourneySummary(
          title: title,
          goals: goals,
          progress: progress,
          completed: completed,
          count: count,
          expanded: expanded,
          onOpen: onOpen,
        ),
        if (expanded) ...[
          const SizedBox(height: 20),
          if (singleTarget)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Semantics(header: true, child: Text('Check your requirements', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700))),
            ),
          for (var i = 0; i < rowCount; i++) ...[
            if (singleTarget && steps.isNotEmpty && (i == 0 ? stageLabel(steps[i]) != 'Check your requirements' : stageLabel(steps[i]) != stageLabel(steps[i - 1])))
              Padding(
                padding: const EdgeInsets.fromLTRB(0, 12, 0, 12),
                child: Semantics(header: true, child: Text(stageLabel(steps[i]), style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700))),
              ),
            if (steps.isEmpty ||
                !steps[i].selected ||
                !steps[i].isActionable ||
                steps[i].applicationSteps.every((guide) => guide['id'] is! int))
              _ActiveStep(
                key: ValueKey(
                  'active-step-${steps.isEmpty ? 'legacy:$i' : steps[i].identity}',
                ),
                number: i + 1,
                name: steps.isEmpty ? fallbackTitles[i] : steps[i].name,
                processingTime: steps.isEmpty ? null : steps[i].processingTime,
                owned: steps.isNotEmpty && steps[i].inventoryAvailable,
                completed:
                    steps.isNotEmpty &&
                    completedStepIdentities.contains(steps[i].identity),
                current: i == current,
                ready: steps.isNotEmpty && _isOpen(steps[i]),
                last: i == rowCount - 1,
                saving: saving,
                savingThis: steps.isNotEmpty && savingStep == steps[i].identity,
                onComplete:
                    steps.isNotEmpty &&
                        !(steps[i].tracksGuide && steps[i].applicationSteps.any((guide) => guide['id'] is int)) &&
                        _canComplete(steps[i]) &&
                        onComplete != null
                    ? () => onComplete!(steps[i])
                    : null,
                onUndo:
                    steps.isNotEmpty &&
                        steps[i].isActionable &&
                        !(steps[i].tracksGuide && steps[i].applicationSteps.any((guide) => guide['id'] is int)) &&
                        completedStepIdentities.contains(steps[i].identity) &&
                        onUndo != null &&
                        steps[i].inventoryDecision != true
                    ? () => onUndo!(steps[i])
                    : null,
                planStep: steps.isEmpty ? null : steps[i],
                onInventoryDecision:
                    steps.isNotEmpty &&
                        steps[i].inventoryAvailable &&
                        onInventoryDecision != null
                    ? (value) => onInventoryDecision!(steps[i], value)
                    : null,
                detail: _detail(i, current),
                resolveLabel:
                    steps.isNotEmpty && steps[i].resolutionKind == 'path'
                    ? 'Choose Application Requirements'
                    : 'See Suggested Options',
                onResolve:
                    steps.isNotEmpty &&
                        steps[i].isUnresolved &&
                        !steps[i].isManualPreparation &&
                        onResolve != null
                    ? () => onResolve!(steps[i])
                    : null,
                onTap: steps.isEmpty
                    ? null
                    : steps[i].isUnresolved
                    ? (onResolve == null ? null : () => onResolve!(steps[i]))
                    : () => Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => IdDetailsScreen(
                            governmentId: steps[i].id,
                            recordType: steps[i].type,
                            idName: steps[i].name,
                          ),
                        ),
                      ),
              ),
            if (steps.isNotEmpty && steps[i].requestMethodGuides.isNotEmpty) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 4, 0, 4),
                child: Text('Ways to request — complete the steps for any one method, or mark the item completed above.', style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
              ),
              for (final method in steps[i].requestMethodGuides)
                if (method['id'] is int)
                  ExpansionTile(
                    title: Text('${method['label'] ?? 'Request method'}'),
                    children: [
                      for (final entry in (method['steps'] as List? ?? const []).whereType<Map>().toList().asMap().entries)
                        if (entry.value['id'] is int)
                          _GuideJourneyStep(
                            number: entry.key + 1,
                            owner: steps[i],
                            guide: Map<String, dynamic>.from(entry.value),
                            identity: '${steps[i].identity}:method:${method['id']}:guide:${entry.value['id']}',
                            completed: completedStepIdentities.contains('${steps[i].identity}:method:${method['id']}:guide:${entry.value['id']}'),
                            onCompletion: onGuideCompletion,
                          ),
                    ],
                  ),
            ],
            if (steps.isNotEmpty && steps[i].tracksGuide)
              for (var j = 0; j < steps[i].applicationSteps.length; j++)
                if (steps[i].applicationSteps[j]['id'] is int)
                  _GuideJourneyStep(
                    number: j + 1,
                    owner: steps[i],
                    guide: steps[i].applicationSteps[j],
                    identity:
                        '${steps[i].identity}:guide:${steps[i].applicationSteps[j]['id']}',
                    completed: completedStepIdentities.contains(
                      '${steps[i].identity}:guide:${steps[i].applicationSteps[j]['id']}',
                    ),
                    onCompletion: onGuideCompletion,
                  ),
          ],
          if (savedChoices.isNotEmpty) ...[
            const SizedBox(height: 4),
            RoadmapSavedChoices(
              choices: savedChoices,
              onChange: saving ? null : onChangeChoice,
            ),
          ],
        ],
      ],
    );
  }
}

/// Target on the left, progress on the right; stacks when that would not fit.
class _JourneySummary extends StatelessWidget {
  const _JourneySummary({
    required this.title,
    required this.goals,
    required this.progress,
    required this.completed,
    required this.count,
    required this.expanded,
    required this.onOpen,
  });

  final String title;
  final List<RoadmapPlanStep> goals;
  final double progress;
  final int completed, count;
  final bool expanded;
  final VoidCallback? onOpen;

  /// Space three columns need, so a long word in a name is never split.
  static const _minThreeColumnWidth = 289.0;
  static const _chevronWidth = 24.0;
  static const _maxThreeColumnTextScale = 1.15;
  static const _minProgressWidth = 96.0;
  static const _maxProgressWidth = 180.0;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final percent =
        '${completed < count ? (progress * 100).round().clamp(0, 99) : (progress * 100).round()}%';
    final divider = colors.outlineVariant.withValues(alpha: .6);
    final target = _JourneyTarget(title: title, goals: goals);
    Widget summaryProgress({required bool narrow}) => _JourneyProgress(
      title: title,
      percent: percent,
      progress: progress,
      completed: completed,
      count: count,
      narrow: narrow,
    );
    final chevron = expanded
        ? const <Widget>[]
        : [
            const SizedBox(width: 4),
            Icon(
              Icons.chevron_right_rounded,
              color: colors.onSurfaceVariant,
              size: 20,
            ),
          ];
    final content = Padding(
      padding: const EdgeInsets.all(14),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final needed = _minThreeColumnWidth + (expanded ? 0 : _chevronWidth);
          final textFits =
              MediaQuery.textScalerOf(context).scale(10) / 10 <=
              _maxThreeColumnTextScale;
          if (goals.length <= 1 && constraints.maxWidth >= needed && textFits) {
            // Share spare width so the name column does not absorb all of it.
            final progressWidth =
                (_minProgressWidth + (constraints.maxWidth - needed) / 2).clamp(
                  _minProgressWidth,
                  _maxProgressWidth,
                );
            return IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(child: Center(child: target)),
                  const SizedBox(width: 10),
                  Container(width: 1, color: divider),
                  const SizedBox(width: 10),
                  SizedBox(
                    width: progressWidth,
                    child: summaryProgress(narrow: true),
                  ),
                  ...chevron,
                ],
              ),
            );
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(child: target),
                  ...chevron,
                ],
              ),
              const SizedBox(height: 12),
              Container(height: 1, color: divider),
              const SizedBox(height: 12),
              summaryProgress(narrow: false),
            ],
          );
        },
      ),
    );
    return RoadmapCard(
      child: expanded ? content : MotionInkWell(onTap: onOpen, child: content),
    );
  }
}

/// One target as icon and name; several targets as a short labeled list.
class _JourneyTarget extends StatelessWidget {
  const _JourneyTarget({required this.title, required this.goals});

  final String title;
  final List<RoadmapPlanStep> goals;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final label = TextStyle(fontSize: 12, color: colors.onSurfaceVariant);
    if (goals.length > 1) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('${goals.length} targets', style: label),
          for (final goal in goals)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Row(
                children: [
                  RoadmapRecordIcon(
                    document: goal.type == 'document',
                    size: 30,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      goal.name,
                      style: TextStyle(
                        fontSize: 14,
                        height: 1.3,
                        fontWeight: FontWeight.w700,
                        color: colors.onSurface,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      );
    }
    return Row(
      children: [
        RoadmapRecordIcon(
          document: goals.isNotEmpty && goals.first.type == 'document',
          size: 52,
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Target', style: label),
              const SizedBox(height: 3),
              Text(
                title,
                style: TextStyle(
                  fontSize: 16,
                  height: 1.25,
                  fontWeight: FontWeight.w800,
                  color: colors.primary,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Explicit step completion; a narrow column puts the percentage on its own line.
class _JourneyProgress extends StatelessWidget {
  const _JourneyProgress({
    required this.title,
    required this.percent,
    required this.progress,
    required this.completed,
    required this.count,
    required this.narrow,
  });

  final String title, percent;
  final double progress;
  final int completed, count;
  final bool narrow;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final label = Text(
      'Overall Progress',
      style: TextStyle(fontSize: 12, color: colors.onSurfaceVariant),
    );
    final value = Text(
      percent,
      style: TextStyle(
        fontSize: 20,
        height: 1.2,
        fontWeight: FontWeight.w800,
        color: colors.primary,
      ),
    );
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (narrow) ...[
          label,
          const SizedBox(height: 2),
          value,
        ] else
          Row(
            children: [
              Expanded(child: label),
              value,
            ],
          ),
        const SizedBox(height: 6),
        LinearProgressIndicator(
          value: progress,
          minHeight: 6,
          borderRadius: BorderRadius.circular(8),
          backgroundColor: colors.primary.withValues(alpha: .1),
          color: colors.primary,
          semanticsLabel: '$title journey progress',
          semanticsValue: percent,
        ),
        const SizedBox(height: 6),
        Text(
          '$completed of $count completed',
          style: TextStyle(fontSize: 11, color: colors.onSurfaceVariant),
        ),
      ],
    );
  }
}

class _ActiveStep extends StatelessWidget {
  const _ActiveStep({
    super.key,
    required this.number,
    required this.name,
    required this.completed,
    required this.current,
    required this.ready,
    required this.last,
    this.owned = false,
    this.processingTime,
    this.detail,
    this.onTap,
    this.onComplete,
    this.onUndo,
    this.planStep,
    this.onResolve,
    this.onInventoryDecision,
    this.resolveLabel = 'See Suggested Options',
    this.saving = false,
    this.savingThis = false,
  });
  final int number;
  final String name;
  final bool completed, current, ready, last, owned;
  final String? processingTime, detail;
  final VoidCallback? onTap, onComplete, onUndo, onResolve;
  final ValueChanged<bool>? onInventoryDecision;
  final RoadmapPlanStep? planStep;
  final String resolveLabel;
  final bool saving, savingThis;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final dark = colors.brightness == Brightness.dark;
    final active = (current || ready) && !completed;
    final done = completed;
    final nodeColor = done
        ? AppTheme.completedGreen
        : active
        ? colors.primary
        : colors.outlineVariant;
    final status = completed
        ? 'Completed'
        : owned && planStep?.inventoryDecision == null
        ? 'Available in Inventory'
        : planStep?.optionalInventory == true
        ? 'Not using this Inventory item'
        : current
        ? 'Pending'
        : ready
        ? 'Pending'
        : 'Locked';
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 30,
            child: Column(
              children: [
                Container(
                  width: 28,
                  height: 28,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: nodeColor,
                  ),
                  child: done
                      ? const Icon(
                          Icons.check_rounded,
                          size: 18,
                          color: Colors.white,
                        )
                      : Text(
                          '$number',
                          textScaler: TextScaler.noScaling,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: active
                                ? colors.onPrimary
                                : colors.onSurfaceVariant,
                          ),
                        ),
                ),
                if (!last)
                  Expanded(
                    child: Container(
                      width: 2,
                      margin: const EdgeInsets.symmetric(vertical: 4),
                      color: colors.outlineVariant.withValues(alpha: .6),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Material(
                color: dark ? colors.surfaceContainer : Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                  side: BorderSide(
                    width: current && !completed ? 1.5 : 1,
                    color: current && !completed
                        ? colors.primary
                        : dark
                        ? colors.outlineVariant.withValues(alpha: .35)
                        : const Color(0xFFE3ECF7),
                  ),
                ),
                clipBehavior: Clip.antiAlias,
                child: MotionInkWell(
                  onTap: saving ? null : onTap,
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                name,
                                style: TextStyle(
                                  fontSize: 14.5,
                                  height: 1.3,
                                  fontWeight: FontWeight.w700,
                                  color: colors.onSurface,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                status,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                  color: done
                                      ? (dark
                                            ? const Color(0xFF81C784)
                                            : AppTheme.completedGreen)
                                      : active
                                      ? colors.primary
                                      : colors.onSurfaceVariant,
                                ),
                              ),
                              if (owned && onInventoryDecision != null) ...[
                                const SizedBox(height: 8),
                                Text(
                                  'You already have $name in your Inventory. Would you like to use this ${planStep?.type == 'document' ? 'document' : 'ID'} for this Roadmap?',
                                  style: TextStyle(
                                    fontSize: 12,
                                    height: 1.4,
                                    color: colors.onSurfaceVariant,
                                  ),
                                ),
                                Wrap(
                                  spacing: 8,
                                  children: [
                                    TextButton(
                                      onPressed:
                                          saving ||
                                              planStep?.inventoryDecision ==
                                                  true
                                          ? null
                                          : () => onInventoryDecision!(true),
                                      child: Text(
                                        'Yes, use this ${planStep?.type == 'document' ? 'document' : 'ID'}',
                                      ),
                                    ),
                                    TextButton(
                                      onPressed:
                                          saving ||
                                              planStep?.inventoryDecision ==
                                                  false
                                          ? null
                                          : () => onInventoryDecision!(false),
                                      child: Text(
                                        'No, do not use this ${planStep?.type == 'document' ? 'document' : 'ID'}',
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                              if (detail != null && !done) ...[
                                const SizedBox(height: 6),
                                Text(
                                  detail!,
                                  style: TextStyle(
                                    fontSize: 12,
                                    height: 1.4,
                                    color: colors.onSurfaceVariant,
                                  ),
                                ),
                              ],
                              if (processingTime != null && !done) ...[
                                const SizedBox(height: 4),
                                Text(
                                  'Listed processing time: $processingTime',
                                  style: TextStyle(
                                    fontSize: 12,
                                    height: 1.4,
                                    color: colors.onSurfaceVariant,
                                  ),
                                ),
                              ],
                              if (planStep?.catalogNotice != null) ...[
                                const SizedBox(height: 4),
                                Text(
                                  planStep!.catalogNotice!,
                                  style: TextStyle(
                                    fontSize: 12,
                                    height: 1.4,
                                    fontWeight: FontWeight.w600,
                                    color: colors.onSurface,
                                  ),
                                ),
                              ],
                              if (planStep?.guidanceIncomplete == true &&
                                  !done) ...[
                                const SizedBox(height: 4),
                                Text(
                                  'Details for this item are still incomplete.',
                                  style: TextStyle(
                                    fontSize: 12,
                                    height: 1.4,
                                    color: colors.onSurfaceVariant,
                                  ),
                                ),
                              ],
                              if (planStep != null && !done)
                                RoadmapRequirementNotes(step: planStep!),
                              if (onResolve != null) ...[
                                const SizedBox(height: 10),
                                TextButton(
                                  onPressed: saving ? null : onResolve,
                                  child: Text(resolveLabel),
                                ),
                              ],
                              if (onComplete != null && !completed) ...[
                                const SizedBox(height: 10),
                                OutlinedButton(
                                  onPressed: saving ? null : onComplete,
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: colors.primary,
                                    minimumSize: const Size(0, 40),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 14,
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                  ),
                                  child: Text(
                                    savingThis
                                        ? 'Saving…'
                                        : 'Mark as Completed',
                                    style: const TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ],
                              if (onUndo != null)
                                TextButton(
                                  onPressed: saving ? null : onUndo,
                                  child: const Text('Undo'),
                                ),
                            ],
                          ),
                        ),
                        if (onTap != null) ...[
                          const SizedBox(width: 6),
                          Icon(
                            Icons.chevron_right_rounded,
                            size: 18,
                            color: colors.onSurfaceVariant,
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

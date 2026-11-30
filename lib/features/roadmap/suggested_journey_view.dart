import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../core/api_config.dart';
import '../../core/widgets/catalog_image.dart';
import '../../models/roadmap_plan.dart';
import '../ids/id_details_screen.dart';
import 'active_journey_view.dart' show JourneyGuideDetail;
import 'roadmap_widgets.dart';

/// Presentation only: keeps the server's acquisition steps and their order.
class SuggestedJourneyView extends StatelessWidget {
  const SuggestedJourneyView({
    super.key,
    required this.plan,
    this.onResolve,
    this.onChangeChoice,
    this.onInventoryDecision,
  });
  final RoadmapPlan plan;
  final ValueChanged<RoadmapPlanStep>? onResolve;
  final ValueChanged<Map<String, dynamic>>? onChangeChoice;
  final void Function(RoadmapPlanStep, bool)? onInventoryDecision;

  bool _isGoal(RoadmapPlanStep step) => step.type == 'government_id'
      ? plan.targetIds.contains(step.id)
      : step.type == 'document' && plan.targetDocumentIds.contains(step.id);

  Map<String, dynamic>? _choiceFor(RoadmapPlanStep step) => plan.savedChoices
      .where(
        (choice) =>
            choice['kind'] == 'requirement' && choice['selected'] == step.name,
      )
      .firstOrNull;

  /// Which goal a choice belongs to; only worth saying with several goals.
  String? _neededFor(RoadmapPlanStep step, List<String> goals) {
    if (goals.length < 2 || step.resolutionKind == 'path') return null;
    final owner = plan.steps.where((item) => item.identity == step.ownerKey);
    return owner.isEmpty ? null : owner.first.name;
  }

  /// With several goals, each step says what it really depends on, so its
  /// place in the list isn't mistaken for a required order.
  String? _relationship(RoadmapPlanStep step) {
    if (plan.targetIds.length + plan.targetDocumentIds.length < 2) return null;
    final needs = waitingOnSteps(step, plan.steps, const {});
    final neededBy = plan.steps.where(
      (other) => waitingOnSteps(
        other,
        plan.steps,
        const {},
      ).any((item) => item.identity == step.identity),
    );
    return [
      if (needs.isNotEmpty)
        'Suggested after ${needs.map((item) => item.name).join(', ')}.',
      if (neededBy.isNotEmpty)
        'Suggested before ${neededBy.map((item) => item.name).join(', ')}.',
      if (needs.isEmpty && neededBy.isEmpty)
        'No required order. You can work on this anytime.',
    ].join(' ');
  }

  @override
  Widget build(BuildContext context) {
    final goalNames = plan.steps
        .where(_isGoal)
        .map((step) => step.name)
        .toList();
    final goals = goalNames.join(' + ');
    final setupCards = plan.steps
        .where((step) => step.isUnresolved && step.resolutionKind == 'path')
        .toList();
    final actionableSteps = plan.steps
        .where((step) => !(step.isUnresolved && step.resolutionKind == 'path'))
        .toList();
    final timeline = actionableSteps;
    final singleTarget = plan.targetIds.length + plan.targetDocumentIds.length == 1;
    String stageLabel(RoadmapPlanStep step) {
      if (_isGoal(step)) return 'Apply for ${step.name}';
      if (step.type == 'government_id' && !step.inventoryAvailable) return 'Get ${step.name}';
      return 'Check your requirements';
    }
    bool showGuideRows(RoadmapPlanStep step) =>
        plan.targetIds.length + plan.targetDocumentIds.length == 1 &&
        _isGoal(step) &&
        step.applicationSteps.any((guide) => guide['id'] is int);
    int rowCount(RoadmapPlanStep step) => showGuideRows(step)
        ? step.applicationSteps.where((guide) => guide['id'] is int).length
        : 1;
    final timelineCount = timeline.fold<int>(0, (total, step) => total + rowCount(step));
    final totalSteps = plan.steps
        .where((step) => step.countsForProgress)
        .length;
    final completedSteps = plan.steps
        .where((step) => step.isActionable && step.inventoryDecision == true)
        .length;
    // Supporting choices already have an edit action on their matching card.
    // Keep other saved choices accessible, including application paths.
    final otherChoices = plan.savedChoices.where((choice) {
      final hasOwner = plan.steps.any(
        (step) => step.identity == choice['owner_key'],
      );
      return !hasOwner ||
          !timeline.any(
            (step) => !step.isUnresolved && _choiceFor(step) == choice,
          );
    }).toList();
    final target = plan.steps.where(_isGoal).firstOrNull;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        RoadmapGoalCard(
          title: goals,
          goals: goalNames,
          stepCount: timelineCount,
          imageUrl: target?.imageUrl,
          showImage: plan.targetIds.length + plan.targetDocumentIds.length == 1,
          readiness: target?.readiness['percentage'] as int?,
          targetLabel: goalNames.length > 1
              ? 'TARGETS'
              : target?.type == 'document'
              ? 'TARGET DOCUMENT'
              : 'TARGET ID',
        ),
        const SizedBox(height: 10),
        const RoadmapSuggestionNotice(),
        if (plan.steps.any((step) => step.inventoryAvailable)) ...[
          const SizedBox(height: 10),
          Text('$completedSteps of $totalSteps steps completed'),
          const SizedBox(height: 5),
          LinearProgressIndicator(
            value: totalSteps == 0 ? 0 : completedSteps / totalSteps,
            semanticsLabel: 'Roadmap progress',
          ),
        ],
        const SizedBox(height: 12),
        const SizedBox(height: 6),
        for (final step in setupCards) ...[
          JourneyResolutionCard(
            key: ValueKey(step.identity),
            step: step,
            onOptions: onResolve == null ? null : () => onResolve!(step),
          ),
          const SizedBox(height: 12),
        ],
        Semantics(
          header: true,
          child: const Text(
            'Your next steps',
            style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
          ),
        ),
        const SizedBox(height: 14),
        if (plan.blocked)
          Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppTheme.accentGold.withValues(alpha: .16),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              'Please check the requirements with the issuing office before starting this roadmap.',
              style: TextStyle(
                fontSize: 12,
                height: 1.4,
                color: Theme.of(context).colorScheme.onSurface,
              ),
            ),
          ),
        if (singleTarget)
          Padding(
            padding: const EdgeInsets.fromLTRB(0, 12, 0, 12),
            child: Semantics(header: true, child: Text('Check your requirements', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700))),
          ),
        for (var i = 0; i < timeline.length; i++) ...[
          if (singleTarget && (i == 0 ? stageLabel(timeline[i]) != 'Check your requirements' : stageLabel(timeline[i]) != stageLabel(timeline[i - 1])))
            Padding(
              padding: const EdgeInsets.fromLTRB(0, 12, 0, 12),
              child: Semantics(
                header: true,
                child: Text(stageLabel(timeline[i]), style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
              ),
            ),
          Padding(
            padding: EdgeInsets.only(left: singleTarget ? 12 : 0),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (showGuideRows(timeline[i]))
            for (final entry in timeline[i].applicationSteps.where((guide) => guide['id'] is int).toList().asMap().entries)
              RoadmapApplicationStep(
                key: ValueKey('guide-${timeline[i].identity}-${entry.value['id']}'),
                number: timeline.take(i).fold<int>(0, (total, step) => total + rowCount(step)) + entry.key + 1,
                isLast: i == timeline.length - 1 && entry.key == rowCount(timeline[i]) - 1,
                step: timeline[i],
                guide: entry.value,
              )
          else if (timeline[i].isUnresolved)
            JourneyResolutionCard(
              key: ValueKey(timeline[i].identity),
              step: timeline[i],
              number: timeline.take(i).fold<int>(0, (total, step) => total + rowCount(step)) + 1,
              isLast: i == timeline.length - 1,
              neededFor: _neededFor(timeline[i], goalNames),
              onOptions: onResolve == null
                  ? null
                  : () => onResolve!(timeline[i]),
            )
          else
            _ExpandableJourneyStep(
              key: ValueKey('journey-group-${timeline[i].identity}'),
              step: timeline[i],
              expandable:
                  (_isGoal(timeline[i]) || timeline[i].tracksGuide) &&
                  timeline[i].applicationSteps.isNotEmpty,
              targetBuilder: (expanded, toggle) => SuggestedJourneyStep(
                key: ValueKey(
                  'suggested-step-${timeline[i].type}-${timeline[i].id}',
                ),
                number: timeline.take(i).fold<int>(0, (total, step) => total + rowCount(step)) + 1,
                name: timeline[i].name,
                recordId: timeline[i].id,
                recordType: timeline[i].type,
                processingTime: timeline[i].processingTime,
                relationship: _relationship(timeline[i]),
                planStep: timeline[i],
                onInventoryDecision: onInventoryDecision == null
                    ? null
                    : (value) => onInventoryDecision!(timeline[i], value),
                chosenFor: _choiceFor(timeline[i]) == null
                    ? null
                    : plan.steps
                          .where(
                            (step) =>
                                step.identity ==
                                _choiceFor(timeline[i])!['owner_key'],
                          )
                          .firstOrNull
                          ?.name,
                onChangeChoice:
                    _choiceFor(timeline[i]) == null || onChangeChoice == null
                    ? null
                    : () => onChangeChoice!(_choiceFor(timeline[i])!),
                isGoal: _isGoal(timeline[i]),
                isLast: i == timeline.length - 1,
                needsAttention: timeline[i].blocked,
                informational: timeline[i].isInformational,
                earlierSteps: actionableSteps
                    .takeWhile((step) => step.identity != timeline[i].identity)
                    .where((step) => !_isGoal(step))
                    .length,
                onTap:
                    (_isGoal(timeline[i]) || timeline[i].tracksGuide) &&
                        timeline[i].applicationSteps.isNotEmpty
                    ? toggle
                    : null,
                expanded:
                    (_isGoal(timeline[i]) || timeline[i].tracksGuide) &&
                        timeline[i].applicationSteps.isNotEmpty
                    ? expanded
                    : null,
              ),
            ),
          if (timeline[i].requestMethodGuides.isNotEmpty) ...[
            const Padding(padding: EdgeInsets.fromLTRB(12, 4, 0, 4), child: Text('Ways to request — explore any method; no choice is required now.')),
            for (final method in timeline[i].requestMethodGuides)
              ExpansionTile(
                title: Text('${method['label'] ?? 'Request method'}'),
                children: [
                  for (final entry in (method['steps'] as List? ?? const []).whereType<Map>().toList().asMap().entries)
                    RoadmapApplicationStep(
                      number: entry.key + 1,
                      isLast: entry.key == (method['steps'] as List).length - 1,
                      step: timeline[i],
                      guide: Map<String, dynamic>.from(entry.value),
                    ),
                ],
              ),
          ],
            ]),
          ),
        ],
        if (otherChoices.isNotEmpty && onChangeChoice != null) ...[
          const SizedBox(height: 4),
          RoadmapSavedChoices(choices: otherChoices, onChange: onChangeChoice),
        ],
      ],
    );
  }
}

class _ExpandableJourneyStep extends StatefulWidget {
  const _ExpandableJourneyStep({
    super.key,
    required this.step,
    required this.expandable,
    required this.targetBuilder,
  });

  final RoadmapPlanStep step;
  final bool expandable;
  final Widget Function(bool expanded, VoidCallback toggle) targetBuilder;

  @override
  State<_ExpandableJourneyStep> createState() => _ExpandableJourneyStepState();
}

class _ExpandableJourneyStepState extends State<_ExpandableJourneyStep> {
  bool expanded = false;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      widget.targetBuilder(
        expanded,
        () => setState(() => expanded = !expanded),
      ),
      if (widget.expandable && expanded)
        Padding(
          padding: const EdgeInsets.only(left: 16, top: 2, bottom: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (
                var index = 0;
                index < widget.step.applicationSteps.length;
                index++
              )
                RoadmapApplicationStep(
                  key: ValueKey(
                    'substep-${widget.step.type}-${widget.step.id}-${index + 1}',
                  ),
                  number: index + 1,
                  isLast: index == widget.step.applicationSteps.length - 1,
                  step: widget.step,
                  guide: widget.step.applicationSteps[index],
                ),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => IdDetailsScreen(
                        governmentId: widget.step.id,
                        recordType: widget.step.type,
                        idName: widget.step.name,
                      ),
                    ),
                  ),
                  child: Text(
                    'View ${widget.step.type == 'document' ? 'document' : 'ID'} details',
                  ),
                ),
              ),
            ],
          ),
        ),
    ],
  );
}

/// Temporary step with no catalog identity and no Inventory ownership action.
class JourneyResolutionCard extends StatelessWidget {
  const JourneyResolutionCard({
    super.key,
    required this.step,
    this.onOptions,
    this.number,
    this.isLast = false,
    this.neededFor,
  });
  final RoadmapPlanStep step;
  final VoidCallback? onOptions;
  final int? number;
  final bool isLast;
  final String? neededFor;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final card = RoadmapCard(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              step.needsConfirmation
                  ? 'PLEASE CONFIRM'
                  : step.isManualPreparation
                  ? 'MANUAL PREPARATION'
                  : 'YOUR CHOICE',
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w800,
                letterSpacing: .7,
                color: colors.primary,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              step.name,
              style: const TextStyle(
                fontSize: 14.5,
                height: 1.3,
                fontWeight: FontWeight.w700,
              ),
            ),
            if (neededFor != null)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(
                  'Needed for $neededFor',
                  style: TextStyle(
                    fontSize: 12,
                    height: 1.4,
                    fontWeight: FontWeight.w600,
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ),
            const SizedBox(height: 4),
            Text(
              step.isManualPreparation && !step.needsConfirmation
                  ? 'Prepare this requirement yourself, then mark its step as completed when ready.'
                  : step.message ?? '',
              style: TextStyle(
                fontSize: 12,
                height: 1.4,
                color: colors.onSurfaceVariant,
              ),
            ),
            if (!step.isManualPreparation) ...[
              const SizedBox(height: 12),
              TextButton.icon(
                onPressed: onOptions,
                style: TextButton.styleFrom(
                  backgroundColor: colors.primary.withValues(alpha: .12),
                  foregroundColor: colors.primary,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  minimumSize: const Size(0, 44),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  textStyle: const TextStyle(
                    fontFamily: 'Google Sans',
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                iconAlignment: IconAlignment.end,
                icon: const Icon(Icons.arrow_forward_rounded, size: 16),
                label: Text(
                  step.resolutionKind == 'path'
                      ? 'Choose Application Requirements'
                      : 'See Suggested Options',
                ),
              ),
            ],
          ],
        ),
      ),
    );
    if (number == null) return card;
    return _JourneyTimelineRow(
      number: number!,
      isGoal: false,
      isLast: isLast,
      child: Padding(padding: const EdgeInsets.only(bottom: 10), child: card),
    );
  }
}

class RoadmapGoalCard extends StatelessWidget {
  const RoadmapGoalCard({
    super.key,
    required this.title,
    required this.stepCount,
    this.goals = const [],
    this.imageUrl,
    this.showImage = true,
    this.readiness = 0,
    this.targetLabel = 'TARGET ID',
  });
  final String title;
  final int stepCount;
  final List<String> goals;
  final String? imageUrl;
  final bool showImage;
  final int? readiness;
  final String targetLabel;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final ink = dark ? const Color(0xFFD9E9FF) : const Color(0xFF122342);
    final mutedInk = dark ? const Color(0xFFBDCADB) : const Color(0xFF465675);
    return Material(
      color: dark ? const Color(0xFF203146) : const Color(0xFFEAF2FF),
      borderRadius: BorderRadius.circular(22),
      clipBehavior: Clip.antiAlias,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: dark
                ? const [Color(0xFF1B2B3E), Color(0xFF2A4059)]
                : const [Color(0xFFF7FAFF), Color(0xFFDCEAFF)],
          ),
        ),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final compact = constraints.maxWidth < 430;
            final imageSize = compact ? 64.0 : 96.0;
            final readinessWidth = compact ? 82.0 : 150.0;
            final gap = compact ? 10.0 : 20.0;
            final nameStyle = TextStyle(
              fontSize: compact ? 15 : 20,
              fontWeight: FontWeight.w700,
              height: 1.2,
              color: ink,
            );
            return Padding(
              padding: EdgeInsets.all(compact ? 12 : 20),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  if (showImage) ...[
                    Container(
                      width: imageSize,
                      height: imageSize,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: dark
                            ? const Color(0xFF30475F)
                            : const Color(0xFFD9E9FA),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: CatalogImage(
                        url: imageUrl == null
                            ? null
                            : Uri.parse(ApiConfig.baseUrl)
                                  .resolve(imageUrl!)
                                  .toString(),
                        size: imageSize - 12,
                        fallback: Icon(
                          Icons.flag_rounded,
                          size: compact ? 30 : 42,
                          color: dark
                              ? const Color(0xFFACCEFB)
                              : const Color(0xFF164C8D),
                        ),
                      ),
                    ),
                    SizedBox(width: gap),
                  ],
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          targetLabel.toLowerCase() == 'targets'
                              ? 'Targets'
                              : targetLabel.toLowerCase() == 'target document'
                              ? 'Target document'
                              : 'Target ID',
                          style: TextStyle(
                            fontSize: compact ? 11 : 13,
                            color: mutedInk,
                          ),
                        ),
                        const SizedBox(height: 5),
                        if (goals.length > 1)
                          for (final goal in goals) Text(goal, style: nameStyle)
                        else
                          Text(title, style: nameStyle),
                        const SizedBox(height: 6),
                        Text(
                          '$stepCount ${stepCount == 1 ? 'step' : 'steps'} to complete',
                          style: TextStyle(
                            fontSize: compact ? 10.5 : 12,
                            height: 1.3,
                            color: mutedInk,
                          ),
                        ),
                      ],
                    ),
                  ),
                  SizedBox(width: gap),
                  Container(
                    width: 1,
                    height: imageSize,
                    color: dark
                        ? const Color(0xFF4A5D73)
                        : const Color(0xFFC2D0E3),
                  ),
                  SizedBox(width: gap),
                  SizedBox(
                    width: readinessWidth,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Overall readiness',
                          style: TextStyle(
                            fontSize: compact ? 10.5 : 13,
                            height: 1.2,
                            color: mutedInk,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          readiness == null ? '—' : '$readiness%',
                          style: TextStyle(
                            fontSize: compact ? 19 : 25,
                            fontWeight: FontWeight.w700,
                            color: ink,
                          ),
                        ),
                        const SizedBox(height: 8),
                        if (readiness != null)
                          LinearProgressIndicator(
                            value: readiness! / 100,
                            minHeight: 4,
                            borderRadius: BorderRadius.circular(4),
                            color: dark
                                ? const Color(0xFF8CBDF5)
                                : const Color(0xFF164C8D),
                            backgroundColor: dark
                                ? const Color(0xFF365574)
                                : const Color(0xFFC7D9F0),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

/// A saved Guide instruction shown as its own suggested roadmap row.
class RoadmapApplicationStep extends StatelessWidget {
  const RoadmapApplicationStep({
    super.key,
    required this.number,
    required this.isLast,
    required this.step,
    required this.guide,
  });

  final int number;
  final bool isLast;
  final RoadmapPlanStep step;
  final Map<String, dynamic> guide;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final title = guide['title'] as String;
    return _JourneyTimelineRow(
      number: number,
      isGoal: false,
      isLast: isLast,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 7),
        child: Material(
          color: colors.brightness == Brightness.dark
              ? colors.surfaceContainerLow
              : const Color(0xFFF9FBFE),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(color: AppTheme.cardBorder(colors)),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => JourneyGuideDetail(
                  number: number,
                  guide: guide,
                  owner: step,
                  identity: '${step.identity}:guide:${guide['id']}',
                  completed: false,
                  onCompletion: null,
                ),
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Text(
                title,
                style: TextStyle(
                  fontSize: 14,
                  height: 1.3,
                  fontWeight: FontWeight.w600,
                  color: colors.onSurface,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class SuggestedJourneyStep extends StatelessWidget {
  const SuggestedJourneyStep({
    super.key,
    required this.number,
    required this.name,
    required this.isGoal,
    required this.isLast,
    this.recordId,
    this.recordType = 'government_id',
    this.planStep,
    this.needsAttention = false,
    this.informational = false,
    this.earlierSteps = 0,
    this.processingTime,
    this.relationship,
    this.chosenFor,
    this.onChangeChoice,
    this.onTap,
    this.expanded,
    this.onInventoryDecision,
  });
  final int number, earlierSteps;
  final int? recordId;
  final String name, recordType;
  final RoadmapPlanStep? planStep;
  final String? processingTime, relationship;
  final String? chosenFor;
  final VoidCallback? onChangeChoice;
  final VoidCallback? onTap;
  final ValueChanged<bool>? onInventoryDecision;
  final bool? expanded;
  final bool isGoal, isLast, needsAttention, informational;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final muted = TextStyle(
      fontSize: 12,
      height: 1.4,
      color: colors.onSurfaceVariant,
    );
    final instruction = needsAttention
        ? 'Check availability with the issuing office before continuing.'
        : informational
        ? 'Review the issuing institution’s instructions before continuing.'
        : chosenFor != null
        ? 'Chosen as a supporting option for $chosenFor.'
        : 'Suggested to get this ${recordType == 'document' ? 'document' : 'ID'} first.';
    final requestableDocument =
        !isGoal &&
        recordType == 'document' &&
        planStep?.hasRequestMethods == true;
    void openDetails() => Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => IdDetailsScreen(
          governmentId: recordId,
          recordType: recordType,
          idName: name,
        ),
      ),
    );
    return _JourneyTimelineRow(
      number: number,
      isGoal: isGoal,
      isLast: isLast,
      completed: planStep?.inventoryDecision == true,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: RoadmapCard(
          child: InkWell(
            onTap: onTap ?? (recordId != null ? openDetails : null),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (isGoal) ...[
                    Text(
                      recordType == 'document'
                          ? 'YOUR TARGET DOCUMENT'
                          : 'YOUR TARGET ID',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        letterSpacing: .7,
                        color: colors.primary,
                      ),
                    ),
                    const SizedBox(height: 4),
                  ],
                  Row(
                    crossAxisAlignment: isGoal
                        ? CrossAxisAlignment.center
                        : CrossAxisAlignment.start,
                    children: [
                      if (!isGoal && planStep?.imageUrl != null)
                        CatalogImage(
                          url: Uri.parse(ApiConfig.baseUrl)
                              .resolve(planStep!.imageUrl!)
                              .toString(),
                          size: 48,
                          radius: 9,
                          fallback: RoadmapRecordIcon(
                            document: recordType == 'document',
                            size: 48,
                          ),
                        )
                      else if (!isGoal)
                        RoadmapRecordIcon(
                          document: recordType == 'document',
                          size: 48,
                        ),
                      if (!isGoal) const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              name,
                              style: TextStyle(
                                fontSize: isGoal ? 16 : 14.5,
                                height: 1.3,
                                fontWeight: FontWeight.w700,
                                color: colors.onSurface,
                              ),
                            ),
                            if (planStep?.inventoryAvailable == true) ...[
                              const SizedBox(height: 4),
                              Text(
                                planStep?.inventoryDecision == true
                                    ? 'Completed — using this item from Inventory.'
                                    : 'Available in Inventory',
                                style: muted,
                              ),
                              if (onInventoryDecision != null) ...[
                                const SizedBox(height: 4),
                                Text(
                                  'You already have $name in your Inventory. Would you like to use this ${recordType == 'document' ? 'document' : 'ID'} for this Roadmap?',
                                  style: muted,
                                ),
                                Wrap(
                                  spacing: 8,
                                  children: [
                                    TextButton(
                                      onPressed:
                                          planStep?.inventoryDecision == true
                                          ? null
                                          : () => onInventoryDecision!(true),
                                      child: Text(
                                        'Yes, use this ${recordType == 'document' ? 'document' : 'ID'}',
                                      ),
                                    ),
                                    TextButton(
                                      onPressed:
                                          planStep?.inventoryDecision == false
                                          ? null
                                          : () => onInventoryDecision!(false),
                                      child: Text(
                                        'No, do not use this ${recordType == 'document' ? 'document' : 'ID'}',
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ],
                            if (!isGoal ||
                                needsAttention ||
                                informational ||
                                relationship != null) ...[
                              const SizedBox(height: 3),
                              Text(
                                requestableDocument
                                    ? 'Check if you have the required copy. Otherwise, request one using the guide.'
                                    : needsAttention || informational
                                    ? instruction
                                    : relationship ?? instruction,
                                style: muted,
                              ),
                            ],
                            if (!requestableDocument && processingTime != null)
                              Padding(
                                padding: const EdgeInsets.only(top: 2),
                                child: Text(
                                  'Listed processing time: $processingTime',
                                  style: muted,
                                ),
                              ),
                            if (!requestableDocument &&
                                planStep?.guidanceIncomplete == true)
                              Padding(
                                padding: const EdgeInsets.only(top: 2),
                                child: Text(
                                  'Details for this item are still incomplete.',
                                  style: muted,
                                ),
                              ),
                            if (!requestableDocument && planStep != null)
                              RoadmapRequirementNotes(step: planStep!),
                          ],
                        ),
                      ),
                      if (isGoal && (recordId != null || expanded != null))
                        Icon(
                          expanded == null
                              ? Icons.chevron_right_rounded
                              : expanded!
                              ? Icons.keyboard_arrow_up_rounded
                              : Icons.keyboard_arrow_down_rounded,
                          color: colors.onSurfaceVariant,
                          size: 22,
                        ),
                      if (chosenFor != null && onChangeChoice != null)
                        PopupMenuButton<String>(
                          tooltip: 'Options for $name',
                          icon: const Icon(Icons.more_horiz_rounded),
                          onSelected: (value) {
                            if (value == 'change') onChangeChoice!();
                          },
                          itemBuilder: (_) => const [
                            PopupMenuItem(
                              value: 'change',
                              child: Text('Change choice'),
                            ),
                          ],
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Shared visible number and connector for both catalog and unresolved steps.
class _JourneyTimelineRow extends StatelessWidget {
  const _JourneyTimelineRow({
    required this.number,
    required this.isGoal,
    required this.isLast,
    required this.child,
    this.completed = false,
  });
  final int number;
  final bool isGoal, isLast, completed;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 34,
            child: Column(
              children: [
                Container(
                  width: 26,
                  height: 26,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: completed
                        ? AppTheme.completedGreen
                        : isGoal
                        ? AppTheme.accentGold
                        : AppTheme.primaryBlue,
                    shape: BoxShape.circle,
                  ),
                  child: completed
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
                            color: isGoal ? AppTheme.navy : Colors.white,
                          ),
                        ),
                ),
                if (!isLast)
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
          const SizedBox(width: 6),
          Expanded(child: child),
        ],
      ),
    );
  }
}

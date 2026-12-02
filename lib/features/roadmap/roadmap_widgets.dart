import '../../core/widgets/id_placeholder_icon.dart';

import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/app_motion.dart';
import '../../core/widgets/frosted.dart';
import '../../models/roadmap_plan.dart';
import '../ids/id_details_screen.dart';
import 'journey_step_screen.dart';

/// Shown once per Roadmap screen: catalog guidance is not agency-verified.
class RoadmapSuggestionNotice extends StatelessWidget {
  const RoadmapSuggestionNotice({super.key});

  @override
  Widget build(BuildContext context) => Text(
    'Suggested based on currently available information. Confirm requirements with the issuing agency.',
    style: TextStyle(
      fontSize: 12,
      height: 1.4,
      color: Theme.of(context).colorScheme.onSurfaceVariant,
    ),
  );
}

/// Requirements the app cannot check, kept visible without becoming steps.
class RoadmapRequirementNotes extends StatelessWidget {
  const RoadmapRequirementNotes({super.key, required this.step});

  final RoadmapPlanStep step;

  @override
  Widget build(BuildContext context) {
    final muted = TextStyle(
      fontSize: 12,
      height: 1.4,
      color: Theme.of(context).colorScheme.onSurfaceVariant,
    );
    final heading = muted.copyWith(fontWeight: FontWeight.w700);
    Widget section(String title, List<String> rows) => Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: heading),
          for (final row in rows) Text('• $row', style: muted),
        ],
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (step.alsoNeeded.isNotEmpty)
          section('Also needed for this application', step.alsoNeeded),
        if (step.mayApply.isNotEmpty)
          section('May apply to you', step.mayApply),
      ],
    );
  }
}

/// Saved decisions, each of which can be cleared and chosen again.
class RoadmapSavedChoices extends StatelessWidget {
  const RoadmapSavedChoices({
    super.key,
    required this.choices,
    required this.onChange,
  });

  final List<Map<String, dynamic>> choices;
  final ValueChanged<Map<String, dynamic>>? onChange;

  @override
  Widget build(BuildContext context) {
    return OutlinedButton.icon(
      onPressed: () => showModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        isScrollControlled: true,
        builder: (sheetContext) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Your saved choices',
                  style: Theme.of(sheetContext).textTheme.titleMedium,
                ),
                const SizedBox(height: 12),
                for (final choice in choices)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text('${choice['name']}'),
                    subtitle: Text('${choice['selected']}'),
                    trailing: TextButton(
                      onPressed: onChange == null
                          ? null
                          : () {
                              Navigator.pop(sheetContext);
                              onChange!(choice);
                            },
                      child: const Text('Change'),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
      icon: const Icon(Icons.tune_rounded, size: 18),
      label: Text('Edit choices (${choices.length})'),
    );
  }
}

/// True when the resident agrees to clear a saved choice.
Future<bool> confirmChangeChoice(BuildContext context) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Change this choice?'),
        content: const Text(
          'Your ID Journey will be updated so you can choose again. Steps you already completed stay saved.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Change'),
          ),
        ],
      ),
    ) ==
    true;

/// Same gradient, corners and shadow as Home's "Get started" banner.
class RoadmapGradientCard extends StatelessWidget {
  const RoadmapGradientCard({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(26),
        boxShadow: [
          BoxShadow(
            color: AppTheme.primaryBlue.withValues(alpha: .18),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(26),
        child: DecoratedBox(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [AppTheme.navy, Color(0xFF246AA5)],
            ),
          ),
          child: DecoratedBox(
            position: DecorationPosition.foreground,
            decoration: frostedBannerEdge,
            child: child,
          ),
        ),
      ),
    );
  }
}

/// Same surface as Home's cards and quick-action tiles.
class RoadmapCard extends StatelessWidget {
  const RoadmapCard({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final dark = colors.brightness == Brightness.dark;
    return Material(
      color: dark ? colors.surfaceContainer : Colors.white,
      shape: AppTheme.cardShape(colors),
      clipBehavior: Clip.antiAlias,
      child: child,
    );
  }
}

({int prepared, int required}) roadmapPreparationCounts(
  Iterable<RoadmapPlanStep> groups, {
  Set<String> completed = const {},
}) {
  var prepared = 0;
  var required = 0;
  for (final group in groups) {
    if (group.resolutionKind == 'path' ||
        group.preparationStatus == 'not_applicable') {
      continue;
    }
    if (group.preparationItems.isEmpty || group.conditionNeedsReview) {
      required++;
      if (group.preparationFinished ||
          (group.isManualPreparation && completed.contains(group.identity))) {
        prepared++;
      }
    } else {
      required += group.requiredItemCount;
      prepared += group.preparedItemCount;
    }
  }
  return (prepared: prepared, required: required);
}

/// Displays the server's plan in dependency order, with preparation inside
/// the target section or the application that needs it.
class RoadmapJourneySections extends StatelessWidget {
  const RoadmapJourneySections({
    super.key,
    required this.steps,
    required this.targetKeys,
    this.timeline = false,
    this.completed = const {},
    this.savedChoices = const [],
    this.onResolve,
    this.onResolveItem,
    this.onChangeChoice,
    this.onComplete,
    this.onUndo,
    this.onOpenApplication,
    this.onOpenGuide,
    this.saving = false,
  });

  final List<RoadmapPlanStep> steps;
  final bool timeline;
  final Set<String> targetKeys, completed;
  final List<Map<String, dynamic>> savedChoices;
  final ValueChanged<RoadmapPlanStep>? onResolve, onComplete, onUndo;
  final void Function(RoadmapPlanStep, int)? onResolveItem;
  final ValueChanged<Map<String, dynamic>>? onChangeChoice;
  final ValueChanged<RoadmapPlanStep>? onOpenApplication;
  final void Function(RoadmapPlanStep, int)? onOpenGuide;
  final bool saving;

  List<RoadmapPlanStep> _requirements(RoadmapPlanStep owner) => [
    for (final step in steps)
      if (step.isUnresolved &&
          (step.ownerKey ?? step.resolutionKey?.split(':').take(2).join(':')) ==
              owner.identity)
        step,
    ...owner.confirmedPreparation,
  ];

  bool _prepared(RoadmapPlanStep item) =>
      item.preparationFinished ||
      (item.isManualPreparation && completed.contains(item.identity));

  bool _conditional(RoadmapPlanStep item) =>
      item.conditionLabel != null ||
      item.conditionNeedsReview ||
      item.preparationStatus == 'not_applicable';

  String? _preparationProgress(Iterable<RoadmapPlanStep> items) {
    final applicable = items.where(
      (item) =>
          item.resolutionKind != 'path' &&
          item.preparationStatus != 'not_applicable',
    );
    if (applicable.isEmpty) return null;
    final counts = roadmapPreparationCounts(applicable, completed: completed);
    return '${counts.prepared} of ${counts.required} prepared';
  }

  @override
  Widget build(BuildContext context) {
    final applications = steps
        .where((step) => !step.isUnresolved && !step.alreadyOwned)
        .toList();
    final targetRequirements = {
      for (final step in applications)
        if (targetKeys.contains(step.identity) &&
            _requirements(step).isNotEmpty)
          step: _requirements(step),
    };
    final preparation = targetRequirements.values.expand((items) => items);
    final prepFinished = preparation.every(_prepared);
    final firstPending = applications.indexWhere(
      (step) => !completed.contains(step.identity),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (targetRequirements.isNotEmpty)
          _RoadmapSection(
            key: const ValueKey('roadmap-preparation-section'),
            number: 1,
            title: 'Prepare your requirements',
            subtitle: _preparationProgress(preparation),
            finished: prepFinished,
            timeline: timeline,
            current: !prepFinished,
            last: applications.isEmpty,
            children: [
              for (final entry in targetRequirements.entries) ...[
                if (targetRequirements.length > 1)
                  _sectionLabel(context, entry.key.name),
                ..._preparationRows(context, entry.value),
              ],
            ],
          ),
        for (final (index, step) in applications.indexed)
          _applicationSection(
            context,
            step,
            index + (targetRequirements.isEmpty ? 1 : 2),
            targetKeys.contains(step.identity) ? const [] : _requirements(step),
            current:
                (targetRequirements.isEmpty || prepFinished) &&
                index == firstPending,
            last: index == applications.length - 1,
          ),
        if (timeline && applications.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              'The suggested order is flexible.',
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
                fontSize: 12,
              ),
            ),
          ),
      ],
    );
  }

  Widget _sectionLabel(BuildContext context, String label) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
    child: Align(
      alignment: AlignmentDirectional.centerStart,
      child: Text(label, style: Theme.of(context).textTheme.labelLarge),
    ),
  );

  List<Widget> _preparationRows(
    BuildContext context,
    List<RoadmapPlanStep> items,
  ) => [
    for (final item in items.where((item) => !_conditional(item)))
      ..._requirementRows(item),
    if (items.any(_conditional)) ...[
      _sectionLabel(context, 'Conditional requirements'),
      for (final item in items.where(_conditional)) ..._requirementRows(item),
    ],
  ];

  List<Widget> _requirementRows(RoadmapPlanStep group) {
    if (group.conditionNeedsReview ||
        group.preparationStatus == 'not_applicable' ||
        group.preparationItems.isEmpty) {
      return [_requirementRow(group)];
    }

    final items = group.preparationItems;
    final chooseItems =
        items.length > 1 &&
        !items.every((item) => item['required_in_combination'] == true);
    return [
      if (chooseItems) _requirementRow(group),
      for (final item in items)
        if (!chooseItems ||
            item['confirmed'] == true ||
            item['copy_answer'] is bool ||
            item['planned_identity'] != null)
          _preparationItemRow(group, item),
      if (!chooseItems && group.acceptedWays.length > 1 && onResolve != null)
        ListTile(
          dense: true,
          title: Text('Review alternative for ${group.name}'),
          trailing: const Icon(Icons.chevron_right, size: 20),
          onTap: saving ? null : () => onResolve!(group),
        ),
    ];
  }

  Widget _preparationItemRow(RoadmapPlanStep group, Map<String, dynamic> item) {
    final itemId = item['item_id'] as int;
    final prepared = item['confirmed'] == true;
    final type = item['type'];
    final id = item['${type}_id'];
    final hasAcquisition = group.suggestions.any(
      (option) =>
          option['way_id'] == group.selectedWayId &&
          (type == 'any_valid_id' && option['type'] == 'government_id' ||
              type == option['type'] && id == option['id']),
    );
    final action = prepared
        ? 'Prepared'
        : item['requestable_copy'] == true
        ? (item['copy_answer'] == false
              ? 'Required copy pending'
              : 'Confirm if you have the required copy')
        : item['acquisition_completed'] == true || item['can_confirm'] == true
        ? 'Confirm item to use'
        : item['planned_identity'] != null
        ? 'Acquisition planned'
        : hasAcquisition
        ? 'See Suggested Options'
        : 'View accepted evidence';
    final canOpen = onResolveItem != null || onResolve != null;
    return ListTile(
      key: ValueKey('roadmap-preparation-${group.identity}-$itemId'),
      dense: true,
      title: Text(item['name'] as String),
      subtitle: Text(action),
      leading: prepared ? const _PreparedCheck() : null,
      trailing: canOpen ? const Icon(Icons.chevron_right, size: 20) : null,
      onTap: saving || !canOpen
          ? null
          : () {
              if (onResolveItem case final open?) {
                open(group, itemId);
              } else {
                onResolve!(group);
              }
            },
    );
  }

  String _preparationAction(RoadmapPlanStep item) {
    if (item.preparationStatus == 'not_applicable') return 'Does not apply';
    if (_prepared(item)) return 'Prepared';
    if (item.conditionNeedsReview) return 'Check if this applies';
    if (item.decisionReason == 'alternative') return 'Choose an alternative';
    if (item.resolutionKind == 'path') return 'Choose application requirements';
    if (item.isManualPreparation && onComplete != null)
      return 'Mark as prepared';

    final accepted = item.acceptedWays
        .expand((way) => (way['items'] as List? ?? const []).whereType<Map>())
        .toList();
    if (accepted.any(
      (row) =>
          row['can_confirm'] == true &&
          row['confirmed'] != true &&
          (row['already_owned'] == true ||
              row['acquisition_completed'] == true ||
              (row['inventory_candidates'] as List?)?.isNotEmpty == true),
    )) {
      return 'Confirm item to use';
    }
    if (item.preparationStatus == 'planned') return 'Acquisition planned';
    if (item.suggestions.any((option) => option['type'] == 'government_id')) {
      return 'See Suggested Options';
    }
    if (item.suggestions.isNotEmpty ||
        accepted.length > 1 ||
        item.acceptedWays.length > 1) {
      return 'Review accepted options';
    }
    return 'View instructions';
  }

  Widget _requirementRow(RoadmapPlanStep item) {
    final prepared = _prepared(item);
    final choice = savedChoices
        .where((choice) => choice['key'] == item.identity)
        .firstOrNull;
    final action = item.isManualPreparation
        ? (prepared ? onUndo : onComplete)
        : onResolve;
    return ListTile(
      key: ValueKey('roadmap-requirement-${item.identity}'),
      dense: true,
      title: Text(item.name),
      subtitle: Text(
        item.preparationItems.length > 1
            ? '${_preparationAction(item)} · ${item.preparedItemCount} of ${item.requiredItemCount} prepared'
            : _preparationAction(item),
      ),
      leading: prepared ? const _PreparedCheck() : null,
      trailing:
          choice != null &&
              onChangeChoice != null &&
              item.preparationStatus != 'not_applicable'
          ? PopupMenuButton<void>(
              enabled: !saving,
              tooltip: 'Options for ${item.name}',
              itemBuilder: (_) => [
                PopupMenuItem(
                  onTap: () => onChangeChoice!(choice),
                  child: const Text('Change choice'),
                ),
              ],
            )
          : action != null
          ? const Icon(Icons.chevron_right, size: 20)
          : null,
      onTap: saving || action == null ? null : () => action(item),
    );
  }

  void _openDetails(BuildContext context, RoadmapPlanStep step) {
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

  Widget _applicationSection(
    BuildContext context,
    RoadmapPlanStep step,
    int number,
    List<RoadmapPlanStep> requirements, {
    required bool current,
    required bool last,
  }) {
    final guide = step.applicationSteps;
    final guideDone = guide
        .where(
          (row) => completed.contains('${step.identity}:guide:${row['id']}'),
        )
        .length;
    final finished = completed.contains(step.identity);
    final isDocument = step.type == 'document';
    final canOpenApplication = onOpenApplication != null && step.isActionable;
    return _RoadmapSection(
      key: ValueKey('roadmap-application-${step.identity}'),
      number: number,
      title: step.isInformational ? step.name : 'Apply for ${step.name}',
      subtitle: finished
          ? 'Completed'
          : guide.isEmpty
          ? step.processingTime
          : onOpenApplication != null
          ? '$guideDone of ${guide.length} guide steps completed'
          : '${guide.length} application ${guide.length == 1 ? 'step' : 'steps'}',
      finished: finished,
      timeline: timeline,
      current: current,
      last: last,
      children: [
        if (requirements.isNotEmpty) ...[
          _sectionLabel(context, 'Requirements'),
          ..._preparationRows(context, requirements),
        ],
        for (final row in guide)
          ListTile(
            key: ValueKey('roadmap-guide-${step.identity}-${row['id']}'),
            dense: true,
            title: Text(row['title'] as String),
            leading: completed.contains('${step.identity}:guide:${row['id']}')
                ? const _PreparedCheck(label: 'Completed')
                : null,
            trailing: const Icon(Icons.chevron_right, size: 20),
            onTap: saving
                ? null
                : () {
                    final id = row['id'];
                    if (canOpenApplication &&
                        onOpenGuide != null &&
                        id is int) {
                      onOpenGuide!(step, id);
                      return;
                    }
                    if (canOpenApplication) {
                      onOpenApplication!(step);
                      return;
                    }
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => JourneyStepScreen(
                          step: step,
                          guideId: id is int ? id : null,
                        ),
                      ),
                    );
                  },
          ),
        if (isDocument || guide.isEmpty)
          ListTile(
            dense: true,
            title: Text(
              isDocument
                  ? 'View request guide'
                  : (step.isInformational
                        ? 'View information'
                        : 'View application details'),
            ),
            trailing: const Icon(Icons.chevron_right, size: 20),
            onTap: saving ? null : () => _openDetails(context, step),
          ),
        if (canOpenApplication)
          ListTile(
            dense: true,
            title: Text(
              finished
                  ? 'Review application milestone'
                  : 'Application milestone',
            ),
            trailing: const Icon(Icons.chevron_right, size: 20),
            onTap: saving ? null : () => onOpenApplication!(step),
          ),
        if (step.catalogNotice != null || step.issues.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: Text(step.catalogNotice ?? step.issues.join('\n')),
          ),
      ],
    );
  }
}

class _RoadmapSection extends StatelessWidget {
  const _RoadmapSection({
    super.key,
    required this.number,
    required this.title,
    required this.subtitle,
    required this.finished,
    required this.children,
    this.timeline = false,
    this.current = false,
    this.last = false,
  });

  final bool timeline, current, last;
  final int number;
  final String title;
  final String? subtitle;
  final bool finished;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final tile = RoadmapCard(
      child: ExpansionTile(
        initiallyExpanded: timeline && current,
        shape: const Border(),
        collapsedShape: const Border(),
        title: Text(title, style: Theme.of(context).textTheme.titleSmall),
        subtitle: timeline
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    finished
                        ? 'Completed'
                        : current
                        ? 'Current step'
                        : 'Upcoming',
                    style: TextStyle(
                      color: finished
                          ? Colors.green.shade700
                          : current
                          ? colors.primary
                          : colors.onSurfaceVariant,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (subtitle != null && subtitle != 'Completed')
                    Text(subtitle!),
                ],
              )
            : subtitle == null
            ? null
            : Text(subtitle!),
        leading: timeline
            ? null
            : CircleAvatar(
                radius: 14,
                backgroundColor: finished
                    ? (colors.brightness == Brightness.dark
                          ? const Color(0xFF81C995)
                          : const Color(0xFF237A3B))
                    : colors.primaryContainer,
                foregroundColor: finished
                    ? (colors.brightness == Brightness.dark
                          ? Colors.black
                          : Colors.white)
                    : colors.onPrimaryContainer,
                child: finished
                    ? const Icon(
                        Icons.check_rounded,
                        size: 16,
                        semanticLabel: 'Completed',
                      )
                    : Text('$number', semanticsLabel: 'Step $number'),
              ),
        children: timeline
            ? [
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 0, 10, 10),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      border: Border(
                        left: BorderSide(
                          color: colors.outlineVariant,
                          width: 2,
                        ),
                      ),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.only(left: 8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: children,
                      ),
                    ),
                  ),
                ),
              ]
            : children,
      ),
    );
    if (!timeline)
      return Padding(padding: const EdgeInsets.only(bottom: 10), child: tile);
    final markerColor = finished
        ? Colors.green.shade700
        : current
        ? colors.primary
        : colors.outline;
    return Stack(
      children: [
        if (!last)
          Positioned(
            left: 16,
            top: 26,
            bottom: 0,
            child: Container(
              width: 2,
              color: markerColor.withValues(alpha: .55),
            ),
          ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 34,
              child: Center(
                child: Container(
                  margin: const EdgeInsets.only(top: 15),
                  width: 20,
                  height: 20,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: finished || current ? markerColor : colors.surface,
                    border: Border.all(color: markerColor, width: 2),
                  ),
                  child: finished
                      ? const Icon(
                          Icons.check,
                          size: 14,
                          color: Colors.white,
                          semanticLabel: 'Completed',
                        )
                      : current
                      ? Center(
                          child: Container(
                            width: 8,
                            height: 8,
                            decoration: const BoxDecoration(
                              color: Colors.white,
                              shape: BoxShape.circle,
                            ),
                          ),
                        )
                      : null,
                ),
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: tile,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _PreparedCheck extends StatelessWidget {
  const _PreparedCheck({this.label = 'Prepared'});

  final String label;

  @override
  Widget build(BuildContext context) => Icon(
    Icons.check_circle_rounded,
    size: 22,
    color: Theme.of(context).brightness == Brightness.dark
        ? const Color(0xFF81C995)
        : const Color(0xFF237A3B),
    semanticLabel: label,
  );
}

/// The "Not sure what to apply for?" link to the ID Directory.
class RoadmapDirectoryCard extends StatelessWidget {
  const RoadmapDirectoryCard({super.key, required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return RoadmapCard(
      child: MotionInkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              const _DirectoryBadge(),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Not sure what to apply for?',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      'Open ID Directory',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: colors.primary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Icon(Icons.chevron_right_rounded, color: colors.onSurfaceVariant),
            ],
          ),
        ),
      ),
    );
  }
}

/// Home's ID Directory quick-action icon.
class _DirectoryBadge extends StatelessWidget {
  const _DirectoryBadge();

  @override
  Widget build(BuildContext context) {
    const tint = AppTheme.progressGold;
    final dark = Theme.of(context).colorScheme.brightness == Brightness.dark;
    return ExcludeSemantics(
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color.lerp(tint, Colors.white, .18)!, tint],
          ),
          boxShadow: [
            BoxShadow(
              color: tint.withValues(alpha: dark ? .2 : .28),
              blurRadius: 12,
              offset: const Offset(0, 5),
            ),
          ],
        ),
        child: const SizedBox.square(
          dimension: 50,
          child: Center(
            child: IdPlaceholderIcon(size: 26, color: Colors.white),
          ),
        ),
      ),
    );
  }
}

/// The navy heading card used on each step of building a roadmap.
class RoadmapStepHeader extends StatelessWidget {
  const RoadmapStepHeader({
    super.key,
    required this.step,
    required this.title,
    required this.subtitle,
    this.child,
  });

  final String step, title, subtitle;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    return RoadmapGradientCard(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              step,
              style: const TextStyle(
                color: Color(0xFFD5E7FA),
                fontSize: 10,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.1,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              title,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 23,
                fontWeight: FontWeight.w800,
                height: 1.15,
                letterSpacing: -.4,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              subtitle,
              style: const TextStyle(
                color: Color(0xFFD5E7FA),
                fontSize: 12.5,
                height: 1.4,
              ),
            ),
            if (child != null) ...[const SizedBox(height: 14), child!],
          ],
        ),
      ),
    );
  }
}

/// Stays on screen so the next step never has to be scrolled to.
class RoadmapBottomBar extends StatelessWidget {
  const RoadmapBottomBar({super.key, this.note, required this.action});

  final Widget? note;
  final Widget action;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return FrostedSurface(
      opacity: .82,
      border: Border(top: BorderSide(color: AppTheme.cardBorder(colors))),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppTheme.pageGutter,
            12,
            AppTheme.pageGutter,
            12,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (note != null) ...[note!, const SizedBox(height: 8)],
              action,
            ],
          ),
        ),
      ),
    );
  }
}

ButtonStyle roadmapPrimaryButtonStyle(BuildContext context) {
  final colors = Theme.of(context).colorScheme;
  return ElevatedButton.styleFrom(
    minimumSize: const Size.fromHeight(48),
    elevation: 0,
    backgroundColor: AppTheme.primaryBlue,
    foregroundColor: Colors.white,
    disabledBackgroundColor: colors.surfaceContainerHigh,
    disabledForegroundColor: colors.onSurfaceVariant,
    textStyle: const TextStyle(
      fontFamily: 'Google Sans',
      fontSize: 14,
      fontWeight: FontWeight.w700,
    ),
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppTheme.controlRadius),
    ),
  );
}

/// Shared journey heading and status switch for empty and populated states.
class JourneyHeader extends StatelessWidget {
  const JourneyHeader({
    super.key,
    required this.showCompleted,
    required this.onChanged,
    this.inProgress = 0,
    this.completed = 0,
    this.illustrated = false,
    this.edgeToEdge = false,
  });
  final bool illustrated;
  final bool edgeToEdge;
  final bool showCompleted;
  final ValueChanged<bool> onChanged;
  final int inProgress, completed;

  @override
  Widget build(BuildContext context) => Container(
    clipBehavior: Clip.antiAlias,
    decoration: BoxDecoration(
      gradient: const LinearGradient(
        colors: [Color(0xFF12376D), Color(0xFF1D4F86)],
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
      ),
      borderRadius: BorderRadius.circular(edgeToEdge ? 0 : 24),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(
            edgeToEdge ? 20 : 24,
            22,
            edgeToEdge ? 20 : 24,
            0,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'My ID Journey',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 25,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                'Track your progress and get to the IDs you need.',
                style: TextStyle(
                  color: Color(0xFFE2EEFF),
                  fontSize: 14,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 16),
              JourneyStatusTabs(
                showCompleted: showCompleted,
                inProgress: inProgress,
                completed: completed,
                onChanged: onChanged,
                onBlue: true,
              ),
            ],
          ),
        ),
        if (illustrated)
          const _JourneyIllustration()
        else
          const SizedBox(height: 20),
      ],
    ),
  );
}

class _JourneyIllustration extends StatelessWidget {
  const _JourneyIllustration();
  @override
  Widget build(BuildContext context) => SizedBox(
    height: 125,
    child: Stack(
      children: [
        Positioned.fill(
          child: CustomPaint(
            painter: _JourneyCurve(Theme.of(context).scaffoldBackgroundColor),
          ),
        ),
        Positioned(
          left: 75,
          bottom: 12,
          child: Transform.rotate(
            angle: -.04,
            child: Container(
              width: 108,
              height: 68,
              decoration: BoxDecoration(
                color: const Color(0xFF77A8E0),
                borderRadius: BorderRadius.circular(12),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: .18),
                    blurRadius: 12,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
            ),
          ),
        ),
        Positioned(
          left: 94,
          bottom: 27,
          child: Transform.rotate(
            angle: -.04,
            child: Container(
              width: 110,
              height: 70,
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFFE7F2FF), Color(0xFFB5D1F5)],
                ),
                borderRadius: BorderRadius.circular(10),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: .18),
                    blurRadius: 8,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: const Row(
                children: [
                  SizedBox(width: 7),
                  Icon(
                    Icons.account_circle_rounded,
                    size: 37,
                    color: Color(0xFF77A6DC),
                  ),
                  SizedBox(width: 5),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _ArtLine(width: 43),
                        SizedBox(height: 6),
                        _ArtLine(width: 36),
                        SizedBox(height: 6),
                        _ArtLine(width: 24),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const Positioned(
          right: 49,
          bottom: 40,
          child: Icon(Icons.flag_rounded, size: 40, color: Color(0xFFFFBE32)),
        ),
        const Positioned(
          right: 82,
          bottom: 18,
          child: Icon(Icons.route_rounded, size: 45, color: Color(0xFF1766B6)),
        ),
      ],
    ),
  );
}

class _ArtLine extends StatelessWidget {
  const _ArtLine({required this.width});
  final double width;
  @override
  Widget build(BuildContext context) => Container(
    width: width,
    height: 5,
    decoration: BoxDecoration(
      color: const Color(0xFF8EB8E7),
      borderRadius: BorderRadius.circular(3),
    ),
  );
}

class _JourneyCurve extends CustomPainter {
  const _JourneyCurve(this.color);
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(0, size.height * .80)
      ..quadraticBezierTo(
        size.width * .5,
        -size.height * .20,
        size.width,
        size.height * .80,
      )
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_JourneyCurve oldDelegate) => oldDelegate.color != color;
}

/// Switches the journey log between ongoing and finished journeys.
class JourneyStatusTabs extends StatelessWidget {
  const JourneyStatusTabs({
    super.key,
    required this.showCompleted,
    required this.onChanged,
    this.inProgress = 0,
    this.completed = 0,
    this.onBlue = false,
  });

  final bool onBlue;
  final bool showCompleted;
  final ValueChanged<bool> onChanged;
  final int inProgress, completed;

  static String _label(String name, int count) =>
      count > 0 ? '$name ($count)' : name;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final dark = colors.brightness == Brightness.dark;
    return SegmentedButton<bool>(
      showSelectedIcon: false,
      segments: [
        ButtonSegment(
          value: false,
          label: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(_label('In Progress', inProgress)),
          ),
        ),
        ButtonSegment(
          value: true,
          label: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(_label('Completed', completed)),
          ),
        ),
      ],
      selected: {showCompleted},
      onSelectionChanged: (selection) => onChanged(selection.first),
      style: SegmentedButton.styleFrom(
        backgroundColor: onBlue
            ? const Color(0xFF2865A7)
            : (dark ? colors.surfaceContainer : Colors.white),
        foregroundColor: onBlue ? Colors.white : colors.onSurface,
        selectedBackgroundColor: onBlue
            ? Colors.white
            : colors.primaryContainer,
        selectedForegroundColor: onBlue
            ? const Color(0xFF123F80)
            : colors.onPrimaryContainer,
        side: BorderSide(
          color: onBlue ? Colors.white24 : AppTheme.cardBorder(colors),
        ),
      ),
    );
  }
}

/// Shown when a journey log tab has nothing in it.
class JourneyLogEmpty extends StatelessWidget {
  const JourneyLogEmpty({
    super.key,
    required this.title,
    required this.message,
  });

  final String title, message;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return RoadmapCard(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
        child: Column(
          children: [
            Icon(
              Icons.history_rounded,
              size: 40,
              color: colors.onSurfaceVariant,
            ),
            const SizedBox(height: 12),
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 6),
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                height: 1.4,
                color: colors.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Small rounded tile for a government ID or document.
class RoadmapRecordIcon extends StatelessWidget {
  const RoadmapRecordIcon({super.key, required this.document, this.size = 42});

  final bool document;
  final double size;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final tint = colors.primary;
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: tint.withValues(alpha: .09),
          borderRadius: BorderRadius.circular(size * .29),
        ),
        child: document
            ? Icon(Icons.description_rounded, color: tint, size: size * .52)
            : Center(
                child: IdPlaceholderIcon(color: tint, size: size * .52),
              ),
      ),
    );
  }
}

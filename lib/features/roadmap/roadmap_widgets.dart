import 'roadmap_dialog.dart';
import '../../core/widgets/id_placeholder_icon.dart';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/app_motion.dart';
import '../../core/widgets/frosted.dart';
import '../../core/widgets/page_header.dart';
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
      builder: (context) => RoadmapDialog(
        title: const Text('Change this choice?'),
        content: const Text(
          'Your ID Journey will be updated so you can choose again. Steps you already completed stay saved.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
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
  const RoadmapCard({super.key, required this.child, this.elevation = 0});

  final Widget child;
  final double elevation;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final dark = colors.brightness == Brightness.dark;
    return Material(
      color: dark ? colors.surfaceContainer : Colors.white,
      elevation: elevation,
      shadowColor: AppTheme.cardShadow,
      shape: AppTheme.cardShape(colors),
      clipBehavior: Clip.antiAlias,
      child: child,
    );
  }
}

class RoadmapRequirementInstructions extends StatelessWidget {
  const RoadmapRequirementInstructions({
    super.key,
    required this.item,
    this.labelFormat = true,
  });

  final Map<dynamic, dynamic> item;
  final bool labelFormat;

  static bool hasContent(Map<dynamic, dynamic> item) =>
      _text(item['submission_label']) != null ||
      _text(item['instructions']) != null;

  static String? _text(Object? value) =>
      value is String && value.trim().isNotEmpty ? value.trim() : null;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final format = _text(item['submission_label']);
    final instructions = _text(item['instructions']);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (format != null) ...[
          if (labelFormat) ...[
            Text('Submission format', style: theme.textTheme.labelLarge),
            const SizedBox(height: 2),
          ],
          Text(format, style: theme.textTheme.bodyMedium),
        ],
        if (instructions != null) ...[
          if (format != null) const SizedBox(height: 10),
          _RequirementInstructionsText(text: instructions),
        ],
      ],
    );
  }
}

class _RequirementInstructionsText extends StatefulWidget {
  const _RequirementInstructionsText({required this.text});

  final String text;

  @override
  State<_RequirementInstructionsText> createState() =>
      _RequirementInstructionsTextState();
}

class _RequirementInstructionsTextState
    extends State<_RequirementInstructionsText> {
  final _recognizers = <TapGestureRecognizer>[];
  static final _urlPattern = RegExp(r'https?://[^\s<>]+');

  void _clearRecognizers() {
    for (final recognizer in _recognizers) {
      recognizer.dispose();
    }
    _recognizers.clear();
  }

  @override
  void dispose() {
    _clearRecognizers();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _clearRecognizers();
    final theme = Theme.of(context);
    final text = widget.text;
    final spans = <InlineSpan>[];
    var position = 0;
    for (final match in _urlPattern.allMatches(text)) {
      final raw = match.group(0)!;
      final url = raw.replaceFirst(RegExp(r'[.,;:!?]+$'), '');
      if (!CatalogOfficialLink.isSafe(url)) continue;
      spans.add(TextSpan(text: text.substring(position, match.start)));
      final recognizer = TapGestureRecognizer()
        ..onTap = () => CatalogOfficialLink.open(context, url);
      _recognizers.add(recognizer);
      spans.add(
        TextSpan(
          text: url,
          style: TextStyle(
            color: theme.colorScheme.primary,
            decoration: TextDecoration.underline,
          ),
          recognizer: recognizer,
        ),
      );
      position = match.start + url.length;
    }
    spans.add(TextSpan(text: text.substring(position)));
    return Text.rich(
      TextSpan(children: spans),
      style: theme.textTheme.bodyMedium?.copyWith(
        color: theme.colorScheme.onSurface,
      ),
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
    this.preview = false,
    this.completed = const {},
    this.savedChoices = const [],
    this.onResolve,
    this.onResolveItem,
    this.onCheckItem,
    this.onToggleGuide,
    this.onChangeChoice,
    this.onComplete,
    this.onUndo,
    this.onOpenApplication,
    this.onOpenGuide,
    this.saving = false,
  });

  final List<RoadmapPlanStep> steps;
  final bool timeline, preview;
  final Set<String> targetKeys, completed;
  final List<Map<String, dynamic>> savedChoices;
  final ValueChanged<RoadmapPlanStep>? onResolve, onComplete, onUndo;
  final void Function(RoadmapPlanStep, int)? onResolveItem, onToggleGuide;
  final void Function(RoadmapPlanStep, int?)? onCheckItem;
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
    bool hasReceipt(RoadmapPlanStep step) =>
        timeline &&
        !preview &&
        onOpenApplication != null &&
        step.isActionable &&
        !step.isInformational;
    var nextNumber = targetRequirements.isEmpty ? 1 : 2;
    final applicationSections = <Widget>[];
    for (final (index, step) in applications.indexed) {
      final receipt = hasReceipt(step);
      final current =
          !preview &&
          (targetRequirements.isEmpty || prepFinished) &&
          index == firstPending;
      final guideDone = step.applicationSteps.every(
        (row) => completed.contains('${step.identity}:guide:${row['id']}'),
      );
      final ready = !step.explicitMilestone || guideDone;
      applicationSections.add(
        _applicationSection(
          context,
          step,
          nextNumber++,
          targetKeys.contains(step.identity) ? const [] : _requirements(step),
          current:
              current && (!receipt || !ready || step.applicationSteps.isEmpty),
          last: index == applications.length - 1 && !receipt,
          separateReceipt: receipt,
        ),
      );
      if (receipt) {
        applicationSections.add(
          _receiptSection(
            context,
            step,
            nextNumber++,
            ready: ready,
            current: current && ready,
            last: index == applications.length - 1,
          ),
        );
      }
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (targetRequirements.isNotEmpty)
          _RoadmapSection(
            key: const ValueKey('roadmap-preparation-section'),
            number: 1,
            title: 'Prepare your requirements',
            subtitle: _preparationProgress(preparation),
            icon: Icons.folder_open_outlined,
            showStatus: false,
            finished: prepFinished,
            timeline: timeline,
            current: !prepFinished && !preview,
            last: applications.isEmpty,
            children: [
              for (final entry in targetRequirements.entries) ...[
                if (targetRequirements.length > 1)
                  _sectionLabel(context, entry.key.name),
                ..._preparationRows(context, entry.value),
              ],
            ],
          ),
        ...applicationSections,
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

  Widget _sectionLabel(
    BuildContext context,
    String label, {
    bool conditional = false,
  }) => Padding(
    padding: EdgeInsets.fromLTRB(timeline && conditional ? 0 : 16, 12, 16, 4),
    child: Align(
      alignment: AlignmentDirectional.centerStart,
      child: timeline && conditional
          ? DecoratedBox(
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.primaryContainer,
                borderRadius: BorderRadius.circular(24),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 5,
                ),
                child: Text(
                  label,
                  style: Theme.of(context).textTheme.labelLarge?.copyWith(
                    color: Theme.of(context).colorScheme.onPrimaryContainer,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            )
          : Text(label, style: Theme.of(context).textTheme.labelLarge),
    ),
  );

  List<Widget> _preparationRows(
    BuildContext context,
    List<RoadmapPlanStep> items,
  ) => [
    for (final item in items.where((item) => !_conditional(item)))
      ..._requirementRows(context, item),
    if (items.any(_conditional)) ...[
      _sectionLabel(context, 'Conditional requirements', conditional: true),
      for (final item in items.where(_conditional))
        ..._requirementRows(context, item),
    ],
  ];

  List<Widget> _requirementRows(BuildContext context, RoadmapPlanStep group) {
    if (group.conditionNeedsReview ||
        group.preparationStatus == 'not_applicable' ||
        group.preparationItems.isEmpty) {
      return [_requirementRow(context, group)];
    }

    final items = group.preparationItems;
    final chooseItems =
        items.length > 1 &&
        !items.every((item) => item['required_in_combination'] == true);
    return [
      if (chooseItems) _requirementRow(context, group),
      for (final item in items)
        if (!chooseItems ||
            item['confirmed'] == true ||
            (item['requestable_copy'] == true && item['copy_answer'] is bool) ||
            item['planned_identity'] != null)
          _preparationItemRow(context, group, item),
      if (!chooseItems && group.acceptedWays.length > 1 && onResolve != null)
        ListTile(
          dense: true,
          title: Text('Review alternative for ${group.name}'),
          trailing: const Icon(Icons.chevron_right, size: 20),
          onTap: saving ? null : () => onResolve!(group),
        ),
    ];
  }

  Widget _preparationItemRow(
    BuildContext context,
    RoadmapPlanStep group,
    Map<String, dynamic> item,
  ) {
    final itemId = item['item_id'] as int;
    final prepared = item['confirmed'] == true;
    if (_canExpandPreparation(group, item)) {
      return _expandablePreparation(context, group, item, itemId, prepared);
    }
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
    final name = item['name'] as String;
    return _checklistSurface(
      context,
      ListTile(
        key: ValueKey('roadmap-preparation-${group.identity}-$itemId'),
        dense: true,
        minLeadingWidth: timeline ? 24 : null,
        horizontalTitleGap: timeline ? 6 : null,
        contentPadding: timeline
            ? const EdgeInsets.symmetric(horizontal: 8)
            : null,
        title: _requirementTitle(context, name),
        subtitle:
            timeline &&
                action != 'Required copy pending' &&
                action != 'Acquisition planned'
            ? null
            : Text(action),
        leading: _checkbox(
          name,
          prepared,
          onCheckItem == null ? null : () => onCheckItem!(group, itemId),
        ),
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
      ),
    );
  }

  bool _canExpandPreparation(RoadmapPlanStep group, Map<String, dynamic> item) {
    if (_conditional(group) ||
        group.resolutionReady ||
        group.suggestions.isNotEmpty ||
        group.acceptedWays.length != 1 ||
        item['type'] != 'custom' ||
        item['request_guide'] != null ||
        item['requestable_copy'] == true ||
        item['requires_validity_confirmation'] == true ||
        (item['inventory_candidates'] as List?)?.isNotEmpty == true ||
        !RoadmapRequirementInstructions.hasContent(item)) {
      return false;
    }
    final way = group.acceptedWays.single;
    return way['way_id'] == group.selectedWayId &&
        (way['items'] as List?)?.length == 1 &&
        way['qualification_label'] == null;
  }

  Widget _expandablePreparation(
    BuildContext context,
    RoadmapPlanStep group,
    Map<String, dynamic> item,
    int itemId,
    bool prepared,
  ) {
    final name = item['name'] as String;
    final check = onCheckItem;
    final VoidCallback? confirm = check != null && item['can_confirm'] == true
        ? () => check(group, itemId)
        : null;
    return _checklistSurface(
      context,
      _ExpandablePreparationTile(
        key: ValueKey('roadmap-preparation-${group.identity}-$itemId'),
        title: _requirementTitle(context, name),
        leading: _checkbox(name, prepared, confirm),
        children: [
          RoadmapRequirementInstructions(item: item),
          if (confirm != null) ...[
            const SizedBox(height: 12),
            FilledButton(
              onPressed: saving ? null : confirm,
              child: Text(prepared ? 'Undo preparation' : 'Mark as prepared'),
            ),
          ],
        ],
      ),
    );
  }

  Widget _checklistSurface(BuildContext context, Widget child) {
    if (!timeline) return child;
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Material(
        color: colors.brightness == Brightness.light
            ? Colors.white
            : colors.surfaceContainer,
        elevation: colors.brightness == Brightness.light ? 1 : 0,
        shadowColor: colors.primary.withValues(alpha: .16),
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          side: BorderSide(color: _roadmapBorder(colors, .19)),
          borderRadius: BorderRadius.circular(14),
        ),
        clipBehavior: Clip.antiAlias,
        child: ListTileTheme.merge(
          titleAlignment: ListTileTitleAlignment.center,
          minLeadingWidth: 24,
          horizontalTitleGap: 6,
          child: IconTheme.merge(
            data: const IconThemeData(size: 20),
            child: child,
          ),
        ),
      ),
    );
  }

  Widget _requirementTitle(BuildContext context, String title) => Text(
    title,
    style: timeline
        ? Theme.of(context).textTheme.titleSmall
              ?.copyWith(fontWeight: FontWeight.w600)
        : null,
  );

  Widget? _checkbox(
    String name,
    bool checked,
    VoidCallback? action, {
    String completedLabel = 'Prepared',
  }) {
    if (!timeline || action == null) {
      return checked ? _PreparedCheck(label: completedLabel) : null;
    }
    return Semantics(
      label: checked ? 'Undo $name' : 'Check $name',
      child: Checkbox(
        value: checked,
        onChanged: saving ? null : (_) => action(),
      ),
    );
  }

  String _preparationAction(RoadmapPlanStep item) {
    if (item.preparationStatus == 'not_applicable') return 'Does not apply';
    if (_prepared(item)) return 'Prepared';
    if (item.conditionNeedsReview) return 'Check if this applies';
    if (item.decisionReason == 'alternative') return 'Choose an alternative';
    if (item.resolutionKind == 'path') return 'Choose application requirements';
    if (item.isManualPreparation && onComplete != null) {
      return 'Mark as prepared';
    }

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

  Widget _requirementRow(BuildContext context, RoadmapPlanStep item) {
    final prepared = _prepared(item);
    final choice = savedChoices
        .where((choice) => choice['key'] == item.identity)
        .firstOrNull;
    final action = item.isManualPreparation
        ? (prepared ? onUndo : onComplete)
        : onResolve;
    final check = item.isManualPreparation
        ? (action == null ? null : () => action(item))
        : onCheckItem != null &&
              item.resolutionKind != 'path' &&
              item.preparationStatus != 'not_applicable'
        ? () => onCheckItem!(item, null)
        : null;
    return _checklistSurface(
      context,
      ListTile(
        key: ValueKey('roadmap-requirement-${item.identity}'),
        dense: true,
        minLeadingWidth: timeline ? 24 : null,
        horizontalTitleGap: timeline ? 6 : null,
        contentPadding: timeline
            ? const EdgeInsets.symmetric(horizontal: 8)
            : null,
        title: _requirementTitle(context, item.name),
        subtitle:
            timeline &&
                item.preparationStatus != 'not_applicable' &&
                item.preparationItems.length <= 1
            ? null
            : Text(
                item.preparationItems.length > 1
                    ? '${_preparationAction(item)} · ${item.preparedItemCount} of ${item.requiredItemCount} prepared'
                    : _preparationAction(item),
              ),
        leading: item.preparationStatus == 'not_applicable'
            ? null
            : _checkbox(item.name, prepared, check),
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
      ),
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

  Widget _guideRow(
    BuildContext context,
    RoadmapPlanStep step,
    Map<String, dynamic> row,
  ) {
    final canOpenApplication = onOpenApplication != null && step.isActionable;
    return ListTile(
      key: ValueKey('roadmap-guide-${step.identity}-${row['id']}'),
      dense: true,
      minLeadingWidth: timeline ? 24 : null,
      horizontalTitleGap: timeline ? 6 : null,
      contentPadding: timeline
          ? const EdgeInsets.symmetric(horizontal: 8)
          : null,
      title: Text(
        row['title'] as String,
        style: timeline
            ? Theme.of(context).textTheme.titleSmall
                  ?.copyWith(fontWeight: FontWeight.w600)
            : null,
      ),
      leading: _checkbox(
        row['title'] as String,
        completed.contains('${step.identity}:guide:${row['id']}'),
        onToggleGuide != null && step.isActionable && row['id'] is int
            ? () => onToggleGuide!(step, row['id'] as int)
            : null,
        completedLabel: 'Completed',
      ),
      trailing: const Icon(Icons.chevron_right, size: 20),
      onTap: saving
          ? null
          : () {
              final id = row['id'];
              if (canOpenApplication && onOpenGuide != null && id is int) {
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
    );
  }

  Widget _applicationSection(
    BuildContext context,
    RoadmapPlanStep step,
    int number,
    List<RoadmapPlanStep> requirements, {
    required bool current,
    required bool last,
    required bool separateReceipt,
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
      useLogo: true,
      showStatus: !preview,
      title: step.isInformational ? step.name : 'Apply for ${step.name}',
      subtitle: finished
          ? 'Completed'
          : guide.isEmpty
          ? step.processingTime
          : onOpenApplication != null
          ? '$guideDone of ${guide.length} guide steps completed'
          : '${guide.length} application ${guide.length == 1 ? 'step' : 'steps'}',
      finished:
          finished ||
          (separateReceipt &&
              step.explicitMilestone &&
              guide.isNotEmpty &&
              guideDone == guide.length),
      timeline: timeline,
      current: current,
      last: last,
      children: [
        if (requirements.isNotEmpty) ...[
          _sectionLabel(context, 'Requirements'),
          ..._preparationRows(context, requirements),
        ],
        for (final row in guide)
          _checklistSurface(context, _guideRow(context, step, row)),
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
        if (canOpenApplication && !step.isInformational && !separateReceipt)
          _checklistSurface(
            context,
            ListTile(
              dense: true,
              minLeadingWidth: timeline ? 24 : null,
              horizontalTitleGap: timeline ? 6 : null,
              contentPadding: timeline
                  ? const EdgeInsets.symmetric(horizontal: 8)
                  : null,
              leading: _checkbox(
                'receipt of ${step.name}',
                finished,
                finished
                    ? (onUndo == null ? null : () => onUndo!(step))
                    : (onComplete == null ||
                              (step.explicitMilestone &&
                                  guideDone < guide.length)
                          ? null
                          : () => onComplete!(step)),
                completedLabel: 'Completed',
              ),
              title: Text('Confirm you received ${step.name}'),
              subtitle:
                  !finished &&
                      step.explicitMilestone &&
                      guideDone < guide.length
                  ? const Text('Complete the guide steps first')
                  : null,
              onTap: saving
                  ? null
                  : finished
                  ? (onUndo == null ? null : () => onUndo!(step))
                  : (onComplete == null ||
                            (step.explicitMilestone && guideDone < guide.length)
                        ? null
                        : () => onComplete!(step)),
            ),
          ),
        if (step.catalogNotice != null || step.issues.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: Text(step.catalogNotice ?? step.issues.join('\n')),
          ),
      ],
    );
  }

  Widget _receiptSection(
    BuildContext context,
    RoadmapPlanStep step,
    int number, {
    required bool ready,
    required bool current,
    required bool last,
  }) {
    final colors = Theme.of(context).colorScheme;
    final finished = completed.contains(step.identity);
    final green = colors.brightness == Brightness.dark
        ? const Color(0xFF81C995)
        : const Color(0xFF237A3B);
    final accent = finished ? green : colors.primary;
    return _RoadmapTimelineEntry(
      number: number,
      current: current,
      finished: finished,
      last: last,
      child: _RoadmapTimelineCard(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: .13),
                      borderRadius: BorderRadius.circular(13),
                    ),
                    child: Icon(
                      finished ? Icons.verified_rounded : Icons.badge_outlined,
                      color: accent,
                      size: 23,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Receive ${step.name}',
                          style: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          finished
                              ? 'Received'
                              : ready
                              ? 'Ready to confirm'
                              : 'Final step',
                          style: Theme.of(context).textTheme.labelMedium
                              ?.copyWith(
                                color: finished || ready
                                    ? accent
                                    : colors.onSurfaceVariant,
                                fontWeight: FontWeight.w700,
                              ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              if (finished) ...[
                Text(
                  '${step.name} received',
                  style: TextStyle(color: green, fontWeight: FontWeight.w700),
                ),
                if (onUndo != null)
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: TextButton(
                      onPressed: saving ? null : () => onUndo!(step),
                      child: const Text('Undo'),
                    ),
                  ),
              ] else ...[
                Text(
                  ready
                      ? 'Have you received ${step.name}?'
                      : 'Complete the guide steps first.',
                  style: TextStyle(color: colors.onSurfaceVariant),
                ),
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: saving || !ready || onComplete == null
                      ? null
                      : () => onComplete!(step),
                  icon: const Icon(Icons.check_rounded),
                  label: Text('Confirm you received ${step.name}'),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(48),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 12,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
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
    this.icon = Icons.edit_note_rounded,
    this.useLogo = false,
    this.showStatus = true,
  }) : showIcon = true;

  final bool timeline, current, last, showStatus, showIcon;
  final IconData icon;
  final bool useLogo;
  final int number;
  final String title;
  final String? subtitle;
  final bool finished;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final tile = ListTileTheme.merge(
      titleAlignment: ListTileTitleAlignment.top,
      child: ExpansionTile(
        initiallyExpanded: timeline && current,
        backgroundColor: Colors.transparent,
        collapsedBackgroundColor: Colors.transparent,
        shape: const Border(),
        collapsedShape: const Border(),
        tilePadding: timeline
            ? const EdgeInsetsDirectional.fromSTEB(12, 4, 12, 4)
            : null,
        childrenPadding: timeline
            ? const EdgeInsets.fromLTRB(10, 0, 10, 10)
            : null,
        title: Text(
          title,
          style: timeline
              ? Theme.of(context).textTheme.titleMedium
                    ?.copyWith(fontWeight: FontWeight.w700)
              : Theme.of(context).textTheme.titleSmall,
        ),
        subtitle: timeline && showStatus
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
                          ? AppTheme.completedGreen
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
            ? (showIcon
                  ? Transform.translate(
                      offset: Offset(0, showStatus ? 0 : 6),
                      child: _RoadmapIcon(
                        icon: icon,
                        size: 40,
                        highlighted: true,
                        useLogo: useLogo,
                      ),
                    )
                  : null)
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
        children: children,
      ),
    );
    if (!timeline) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: RoadmapCard(child: tile),
      );
    }
    return _RoadmapTimelineEntry(
      number: number,
      current: current,
      finished: finished,
      last: last,
      child: _RoadmapTimelineCard(child: tile),
    );
  }
}

Color _roadmapBorder(ColorScheme colors, double alpha) => Color.alphaBlend(
  colors.primary.withValues(alpha: alpha),
  colors.surfaceContainerLow,
);

class _RoadmapTimelineCard extends StatelessWidget {
  const _RoadmapTimelineCard({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Material(
      color: dark ? const Color(0xFF203146) : Colors.white,
      elevation: dark ? 2 : 3,
      shadowColor: dark ? Colors.black54 : const Color(0x33405B7A),
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        side: BorderSide(
          color: dark ? const Color(0xFF425267) : const Color(0xFFDCE5EF),
        ),
        borderRadius: BorderRadius.circular(22),
      ),
      clipBehavior: Clip.antiAlias,
      child: child,
    );
  }
}

class _ExpandablePreparationTile extends StatefulWidget {
  const _ExpandablePreparationTile({
    super.key,
    required this.title,
    required this.leading,
    required this.children,
  });

  final Widget title;
  final Widget? leading;
  final List<Widget> children;

  @override
  State<_ExpandablePreparationTile> createState() =>
      _ExpandablePreparationTileState();
}

class _ExpandablePreparationTileState
    extends State<_ExpandablePreparationTile> {
  bool expanded = false;

  @override
  Widget build(BuildContext context) => ExpansionTile(
    dense: true,
    tilePadding: const EdgeInsets.symmetric(horizontal: 8),
    shape: const Border(),
    collapsedShape: const Border(),
    title: widget.title,
    leading: widget.leading,
    trailing: Icon(
      expanded ? Icons.keyboard_arrow_down : Icons.chevron_right,
      size: 20,
    ),
    onExpansionChanged: (value) => setState(() => expanded = value),
    childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
    expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
    children: widget.children,
  );
}

class _RoadmapIcon extends StatelessWidget {
  const _RoadmapIcon({
    required this.icon,
    required this.size,
    this.highlighted = false,
    this.useLogo = false,
  });

  final IconData icon;
  final double size;
  final bool highlighted;
  final bool useLogo;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: highlighted ? AppTheme.primaryBlue : _roadmapBorder(colors, .24),
        borderRadius: BorderRadius.circular(10),
      ),
      child: useLogo
          ? Center(
              child: SvgPicture.asset(
                'assets/idireksyon-logo.svg',
                width: size * .6,
                colorFilter: const ColorFilter.mode(
                  Colors.white,
                  BlendMode.srcIn,
                ),
              ),
            )
          : Icon(
              icon,
              size: size * .6,
              color: highlighted ? Colors.white : colors.onSurface,
            ),
    );
  }
}

class _RoadmapTimelineEntry extends StatelessWidget {
  const _RoadmapTimelineEntry({
    required this.number,
    required this.current,
    required this.finished,
    required this.last,
    required this.child,
  });

  final int number;
  final bool current, finished, last;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final green = AppTheme.completedGreen;
    return Stack(
      children: [
        PositionedDirectional(
          start: 15,
          top: number == 1 ? 29 : 0,
          bottom: last ? null : 0,
          height: last ? (number == 1 ? 0 : 29) : null,
          child: ColoredBox(
            color: colors.primary.withValues(alpha: .65),
            child: const SizedBox(width: 2),
          ),
        ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsetsDirectional.only(top: 13, end: 12),
              child: Container(
                width: 32,
                height: 32,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: finished
                      ? Color.alphaBlend(
                          green.withValues(alpha: .15),
                          Colors.white,
                        )
                      : current
                      ? colors.primary
                      : colors.primaryContainer,
                  border: Border.all(
                    color: finished ? green : _roadmapBorder(colors, .5),
                    width: 1.5,
                  ),
                ),
                child: finished
                    ? Icon(
                        Icons.check_rounded,
                        size: 20,
                        color: green,
                        semanticLabel: 'Completed',
                      )
                    : Text(
                        '$number',
                        semanticsLabel: 'Step $number',
                        style: Theme.of(context).textTheme.labelLarge?.copyWith(
                          color: current
                              ? colors.onPrimary
                              : colors.onPrimaryContainer,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: child,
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
                      'Open Directory',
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
      fontFamily: AppTheme.fontFamily,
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
    this.showTabs = true,
  });
  final bool illustrated;
  final bool edgeToEdge;
  final bool showTabs;
  final bool showCompleted;
  final ValueChanged<bool> onChanged;
  final int inProgress, completed;

  @override
  Widget build(BuildContext context) => Container(
    clipBehavior: Clip.antiAlias,
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(edgeToEdge ? 0 : 24),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(
            edgeToEdge ? AppTheme.pageGutter : 24,
            edgeToEdge ? AppTheme.pageTop : 22,
            edgeToEdge ? AppTheme.pageGutter : 24,
            0,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const PageHeader('My Journey'),
              if (showTabs) ...[
                const SizedBox(height: 16),
                JourneyStatusTabs(
                  showCompleted: showCompleted,
                  inProgress: inProgress,
                  completed: completed,
                  onChanged: onChanged,
                ),
              ],
            ],
          ),
        ),
        if (illustrated)
          const _JourneyIllustration()
        else
          SizedBox(height: AppTheme.sectionGap),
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
    return Container(
      decoration: BoxDecoration(
        color: onBlue
            ? const Color(0xFF2865A7)
            : dark
            ? colors.surfaceContainerHighest
            : const Color(0xFFE3ECF9),
        borderRadius: BorderRadius.circular(36),
        border: dark ? null : Border.all(color: const Color(0xFFCFDDF0)),
      ),
      child: Stack(
        children: [
          Positioned.fill(
            child: AnimatedAlign(
              duration: const Duration(milliseconds: 240),
              curve: Curves.easeInOutCubic,
              alignment: showCompleted
                  ? Alignment.centerRight
                  : Alignment.centerLeft,
              child: FractionallySizedBox(
                widthFactor: .5,
                child: Container(
                  height: 40,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(36),
                    color: onBlue ? Colors.white : AppTheme.primaryBlue,
                    boxShadow: [
                      BoxShadow(
                        color: AppTheme.primaryBlue.withValues(alpha: .2),
                        blurRadius: 8,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Row(
            children: [
              for (final completedTab in [false, true])
                Expanded(
                  child: Semantics(
                    button: true,
                    selected: showCompleted == completedTab,
                    child: Material(
                      color: Colors.transparent,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(36),
                        onTap: () => onChanged(completedTab),
                        child: SizedBox(
                          height: 40,
                          child: Center(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                completedTab
                                    ? _label('Completed', completed)
                                    : _label('In Progress', inProgress),
                                style: TextStyle(
                                  color: showCompleted == completedTab
                                      ? (onBlue
                                            ? const Color(0xFF123F80)
                                            : Colors.white)
                                      : onBlue
                                      ? Colors.white
                                      : dark
                                      ? colors.onSurface
                                      : const Color(0xFF101C3D),
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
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

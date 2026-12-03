import '../../core/widgets/app_dialog.dart';
import '../../core/widgets/app_error_dialog.dart';

import 'dart:async';

import 'package:flutter/material.dart';

import 'id_details_screen.dart';
import 'inventory_readiness_card.dart' show PreparationSummaryCard;
import '../../models/government_id.dart';
import '../../core/theme/app_theme.dart';
import '../../core/auth/auth_service.dart';
import '../../services/application_preparation.dart';
import '../../services/requirement_readiness.dart';

Color _accent(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark
    ? const Color(0xFFA8CCFA)
    : AppTheme.primaryBlue;

class RequirementsTab extends StatefulWidget {
  final GovernmentIdDetails governmentId;
  final Future<Map<String, dynamic>> Function()? loadInventory;
  final Future<Map<String, dynamic>> Function()? loadPreparation;
  final Future<Map<String, dynamic>> Function(int itemId, bool prepared)?
  savePreparation;
  const RequirementsTab({
    super.key,
    required this.governmentId,
    this.loadInventory,
    this.loadPreparation,
    this.savePreparation,
  });
  @override
  State<RequirementsTab> createState() => _RequirementsTabState();
}

/// Assistance remains explanatory content, outside the saved application checklist.
class AssistanceRequirements extends StatelessWidget {
  final GovernmentIdDetails record;
  const AssistanceRequirements({super.key, required this.record});
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      for (final set in record.requirementSets)
        for (final group in set.groups)
          _RequirementSection(group: group, checklist: false),
    ],
  );
}

class _RequirementsTabState extends State<RequirementsTab> {
  late final AuthService _auth = AuthService.instance;
  RequirementReadiness? _inventory;
  ApplicationPreparation? _preparation;
  bool _loading = false,
      _saving = false,
      _loadError = false,
      _inventoryError = false;
  int _generation = 0, _revision = -1, _inventoryRevision = -1;
  String? _session;

  @override
  void initState() {
    super.initState();
    _session = _auth.token;
    _revision = _auth.preparationRevision;
    _inventoryRevision = _auth.inventoryRevision;
    _auth.addListener(_authChanged);
    unawaited(_load());
  }

  void _authChanged() {
    if (_session == _auth.token &&
        _revision == _auth.preparationRevision &&
        _inventoryRevision == _auth.inventoryRevision) {
      return;
    }
    final changedSession = _session != _auth.token;
    _session = _auth.token;
    _revision = _auth.preparationRevision;
    _inventoryRevision = _auth.inventoryRevision;
    if (!_saving || changedSession) {
      unawaited(_load());
    }
  }

  @override
  void didUpdateWidget(covariant RequirementsTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.governmentId.id != widget.governmentId.id ||
        oldWidget.governmentId.recordType != widget.governmentId.recordType) {
      unawaited(_load());
    }
  }

  @override
  void dispose() {
    _generation++;
    _auth.removeListener(_authChanged);
    super.dispose();
  }

  Future<void> _load() async {
    final generation = ++_generation;
    final record = widget.governmentId;
    final canLoad = widget.loadPreparation != null || _auth.token != null;
    setState(() {
      _preparation = null;
      _inventory = null;
      _loading = canLoad;
      _saving = false;
      _loadError = false;
      _inventoryError = false;
    });
    await Future.wait([
      if (canLoad)
        (() async {
          try {
            final data =
                await (widget.loadPreparation?.call() ??
                    _auth.getRequirementPreparation(
                      record.recordType,
                      record.id,
                    ));
            final parsed = ApplicationPreparation.fromJson(data);
            if (mounted && generation == _generation) {
              setState(() => _preparation = parsed);
            }
          } catch (_) {
            if (mounted && generation == _generation) {
              setState(() => _loadError = true);
            }
          }
        })(),
      if (widget.loadInventory != null || _auth.token != null)
        (() async {
          try {
            final data =
                await (widget.loadInventory?.call() ?? _auth.getInventory());
            final parsed = RequirementReadiness.fromInventory(data);
            if (mounted && generation == _generation) {
              setState(() => _inventory = parsed);
            }
          } catch (_) {
            if (mounted && generation == _generation) {
              setState(() => _inventoryError = true);
            }
          }
        })(),
    ]);
    if (mounted && generation == _generation) setState(() => _loading = false);
  }

  Future<void> _toggle(RequirementItem item) async {
    final before = _preparation;
    if (_saving || before == null || item.id == null) return;
    final generation = _generation;
    final prepared = before.owns(item);
    final linked =
        (item.type == 'government_id' && item.governmentIdId != null) ||
        (item.type == 'document' && item.documentId != null);
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AppDialog(
        title: Text(
          prepared ? 'Remove from checklist?' : 'Confirm requirement',
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              prepared
                  ? 'This requirement will no longer count toward your readiness for this application.'
                  : 'Are you sure you already have this requirement and want to mark it as prepared for this application?',
            ),
            if (prepared && _inventory?.owns(item) == true) ...[
              const SizedBox(height: 12),
              const Text(
                'This requirement is already added to My IDs & Docs. Unchecking it only removes it from this application’s checklist.',
                style: TextStyle(
                  fontFamily: AppTheme.fontFamily,
                  fontSize: 12,
                  height: 1.4,
                  color: AppTheme.primaryBlue,
                ),
              ),
            ],
            const SizedBox(height: 12),
            Text(
              'This updates preparation in your checklist and ID Journeys for this application. Items already in My IDs & Docs stay saved.',
              style: const TextStyle(
                fontFamily: AppTheme.fontFamily,
                fontSize: 12,
                height: 1.4,
                color: Color(0xFF607089),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(
              prepared ? 'Remove from checklist' : 'Yes, mark as prepared',
            ),
          ),
        ],
      ),
    );
    if (confirm != true || !mounted || generation != _generation) return;
    var addToInventory = false;
    if (!prepared &&
        linked &&
        _inventory?.owns(item) != true &&
        widget.savePreparation == null) {
      final choice = await showDialog<bool>(
        context: context,
        builder: (context) => AppDialog(
          title: const Text('Add to My IDs & Docs?'),
          content: Text(
            'Would you also like to add ${item.name} to My IDs & Docs? Your requirement will be marked as prepared either way.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('No, just mark prepared'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Yes, add it'),
            ),
          ],
        ),
      );
      if (choice == null || !mounted || generation != _generation) return;
      addToInventory = choice;
    }
    final record = widget.governmentId;
    setState(() {
      _preparation = before.withItem(item.id!, !prepared);
      _saving = true;
    });
    try {
      final data =
          await (widget.savePreparation?.call(item.id!, !prepared) ??
              _auth.saveRequirementPreparation(
                record.recordType,
                record.id,
                item.id!,
                !prepared,
                addToInventory: addToInventory,
              ));
      final saved = ApplicationPreparation.fromJson(data);
      if (saved.owns(item) != !prepared) {
        throw const FormatException('Unsaved selection');
      }
      if (mounted && generation == _generation) {
        setState(() => _preparation = saved);
        if (data['inventory_updated'] == true) await _load();
      }
    } catch (_) {
      if (mounted && generation == _generation) {
        setState(() => _preparation = before);
        showAppError(
          context,
          'Could not save your checklist. Your previous selection was restored. Please try again.',
        );
      }
    } finally {
      if (mounted && generation == _generation) setState(() => _saving = false);
    }
  }

  List<Widget> _sections(
    Iterable<RequirementGroup> groups,
    ApplicationPreparation? preparation,
    bool canSave,
  ) {
    final colors = Theme.of(context).colorScheme;
    return [
      for (final group in groups)
        Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Material(
            color: colors.surface,
            elevation: colors.brightness == Brightness.dark ? 0 : 1,
            shadowColor: Colors.black.withValues(alpha: .08),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(color: AppTheme.cardBorder(colors)),
            ),
            clipBehavior: Clip.antiAlias,
            child: _checklistGroup(group, preparation, canSave),
          ),
        ),
    ];
  }

  Widget _checklistGroup(
    RequirementGroup group,
    ApplicationPreparation? preparation,
    bool canSave,
  ) {
    final single =
        group.ways.length == 1 &&
        group.ways.single.items.length == 1 &&
        group.displayName == group.ways.single.items.single.name;
    if (single && group.conditionType == 'always') {
      final item = group.ways.single.items.single;
      final checked = preparation?.owns(item) == true;
      return _ChecklistCard(
        key: ObjectKey(group),
        title: item.name,
        subtitle: [
          if (item.submission != null) item.submission!,
          if (item.quantity != null) 'Quantity: ${item.quantity}',
        ].join(' · '),
        leading: Checkbox(
          key: ValueKey('prepare-item-${item.id}'),
          value: checked,
          activeColor: _accent(context),
          semanticLabel: '${checked ? 'Unprepare' : 'Prepare'} ${item.name}',
          onChanged: canSave && item.id != null ? (_) => _toggle(item) : null,
        ),
        children: [
          _ItemView(
            item: item,
            inventory: _inventory,
            preparation: preparation,
            checklist: false,
            detailsOnly: true,
          ),
        ],
      );
    }
    final colors = Theme.of(context).colorScheme;
    final progress = preparation?.group(group) ?? 0;
    final prepared = preparation != null && progress == 1;
    final best = group.ways.fold<RequirementWay?>(
      null,
      (best, way) =>
          best == null ||
              (preparation?.way(way) ?? 0) > (preparation?.way(best) ?? 0)
          ? way
          : best,
    );
    final count = best == null ? 0 : (progress * best.requiredCount).round();
    return _ChecklistCard(
      key: ObjectKey(group),
      title: group.displayName,
      subtitle: prepared
          ? 'Prepared'
          : count > 0
          ? '$count of ${best!.requiredCount} prepared'
          : group.conditionType != 'always'
          ? group.condition ?? 'If needed'
          : group.ways.length > 1
          ? 'Choose an option'
          : group.ways.singleOrNull?.instruction ?? 'To prepare',
      leading: Icon(
        prepared ? Icons.check_box : Icons.check_box_outline_blank,
        color: prepared ? _accent(context) : colors.onSurfaceVariant,
        semanticLabel: prepared ? 'Prepared' : 'Review required items',
      ),
      children: [
        _RequirementSection(
          group: group,
          preparation: preparation,
          inventory: _inventory,
          onToggle: canSave ? _toggle : null,
          compact: true,
          hideHeading: true,
        ),
      ],
    );
  }

  Widget _sectionHeading(String title) => Text(
    title,
    style: TextStyle(
      fontSize: 15,
      fontWeight: FontWeight.w700,
      color: Theme.of(context).colorScheme.onSurface,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final record = widget.governmentId;
    final sets = record.requirementSets;
    final colors = Theme.of(context).colorScheme;
    if (sets.isEmpty) {
      return ListView(
        padding: const EdgeInsets.all(18),
        children: [
          Text(record.requirements ?? 'Requirements are not available yet.'),
        ],
      );
    }
    final selected = sets.first;
    final preparation = _preparation;
    final summary = preparation == null
        ? null
        : preparationSummary(selected, preparation);
    final required = selected.groups.where(
      (group) => group.conditionType == 'always',
    );
    final conditional = selected.groups.where(
      (group) => group.conditionType != 'always',
    );
    final canSave =
        preparation != null &&
        !_saving &&
        (widget.savePreparation != null || _auth.token != null);
    return ListView(
      key: ValueKey((record.recordType, record.id)),
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
      children: [
        if (summary != null && summary.total > 0)
          PreparationSummaryCard(
            key: const ValueKey('checklist-progress'),
            summary: summary,
            saving: _saving,
          ),
        if (_loading)
          const Padding(
            padding: EdgeInsets.only(top: 8),
            child: Text(
              'Loading saved checklist…',
              style: TextStyle(fontSize: 12),
            ),
          ),
        if (_loadError)
          TextButton(
            onPressed: _load,
            child: const Text('Could not load your checklist. Retry'),
          ),
        if (_inventoryError)
          TextButton(
            onPressed: _load,
            child: const Text(
              'Could not load My IDs & Docs availability. Retry',
            ),
          ),
        if (_auth.token == null && widget.loadPreparation == null)
          const Padding(
            padding: EdgeInsets.only(top: 8),
            child: Text(
              'Sign in to save your checklist.',
              style: TextStyle(fontSize: 12),
            ),
          ),
        if (selected.groups.isEmpty)
          const Padding(
            padding: EdgeInsets.only(top: 16),
            child: Text(
              'Requirements for this application are not available yet.',
            ),
          ),
        if (required.isNotEmpty) ...[
          SizedBox(height: summary != null && summary.total > 0 ? 16 : 0),
          _sectionHeading('Required items'),
          ..._sections(required, preparation, canSave),
        ],
        if (conditional.isNotEmpty) ...[
          SizedBox(
            height:
                required.isNotEmpty || (summary != null && summary.total > 0)
                ? 24
                : 0,
          ),
          _sectionHeading('If applicable'),
          const SizedBox(height: 4),
          Text(
            'Check whether these apply to you.',
            style: TextStyle(fontSize: 13, color: colors.onSurfaceVariant),
          ),
          ..._sections(conditional, preparation, canSave),
        ],
        const SizedBox(height: 12),
        Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(12),
          clipBehavior: Clip.antiAlias,
          child: ExpansionTile(
            key: const ValueKey('readiness-explanation'),
            tilePadding: const EdgeInsets.symmetric(horizontal: 8),
            dense: true,
            minTileHeight: 44,
            backgroundColor: Colors.transparent,
            collapsedBackgroundColor: Colors.transparent,
            childrenPadding: const EdgeInsets.symmetric(horizontal: 8),
            shape: const Border(),
            collapsedShape: const Border(),
            iconColor: colors.onSurfaceVariant,
            collapsedIconColor: colors.onSurfaceVariant,
            title: Text(
              'About this checklist',
              style: TextStyle(fontSize: 13, color: colors.onSurfaceVariant),
            ),
            children: [
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(
                  'Tick an item when it is prepared for this application. You can also choose to add linked IDs and documents to My IDs & Docs. Preparation is shared with your ID Journeys. Some requirements still need an applicability or validity review in your journey. The issuing office checks your documents.',
                  style: TextStyle(
                    fontSize: 13,
                    height: 1.45,
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _RequirementSection extends StatelessWidget {
  final RequirementGroup group;
  final RequirementReadiness? inventory;
  final ApplicationPreparation? preparation;
  final Future<void> Function(RequirementItem)? onToggle;
  final bool checklist;
  final bool compact;
  final bool hideHeading;
  const _RequirementSection({
    required this.group,
    this.inventory,
    this.preparation,
    this.onToggle,
    this.checklist = true,
    this.compact = false,
    this.hideHeading = false,
  });

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final progress = preparation?.group(group) ?? 0;
    final best = group.ways.fold<RequirementWay?>(
      null,
      (best, way) =>
          best == null ||
              (preparation?.way(way) ?? 0) > (preparation?.way(best) ?? 0)
          ? way
          : best,
    );
    final met = preparation != null && progress == 1;
    final count = best == null ? 0 : (progress * best.requiredCount).round();
    final status = met
        ? 'Prepared'
        : count > 0
        ? '$count of ${best!.requiredCount} prepared'
        : group.conditionType != 'always'
        ? 'If needed'
        : 'To prepare';
    final statusColor = met
        ? (colors.brightness == Brightness.dark
              ? const Color(0xFF81C784)
              : AppTheme.completedGreen)
        : colors.onSurfaceVariant;
    final single =
        group.ways.length == 1 &&
        group.ways.single.items.length == 1 &&
        group.displayName == group.ways.single.items.single.name;
    return Container(
      margin: compact ? EdgeInsets.zero : const EdgeInsets.only(top: 12),
      padding: compact
          ? const EdgeInsets.symmetric(vertical: 4)
          : const EdgeInsets.all(16),
      decoration: compact
          ? null
          : BoxDecoration(
              color: colors.brightness == Brightness.dark
                  ? colors.surfaceContainer
                  : Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: colors.outlineVariant.withValues(alpha: .35),
              ),
            ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!single && !hideHeading)
            Text(
              group.displayName,
              style: TextStyle(
                fontSize: 15,
                height: 1.35,
                fontWeight: FontWeight.w700,
                color: _accent(context),
              ),
            ),
          if (checklist && !hideHeading && !single)
            Padding(
              padding: EdgeInsets.only(top: single ? 0 : 4, bottom: 6),
              child: Row(
                children: [
                  Flexible(
                    child: Text(
                      status,
                      style: TextStyle(
                        fontSize: 12,
                        height: 1.35,
                        fontWeight: FontWeight.w600,
                        color: statusColor,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          if (group.conditionType != 'always')
            Text(
              group.condition == null
                  ? 'Ask the issuing office whether this applies to you.'
                  : group.condition!,
              style: TextStyle(
                fontSize: 13,
                height: 1.45,
                color: colors.onSurfaceVariant,
              ),
            ),
          if (group.ways.length > 1)
            Text(
              'Complete any one option.',
              style: TextStyle(
                fontSize: 13,
                height: 1.45,
                color: colors.onSurfaceVariant,
              ),
            ),
          for (var i = 0; i < group.ways.length; i++) ...[
            if (i > 0)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Row(
                  children: [
                    Expanded(child: Divider(color: colors.outlineVariant)),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      child: Text(
                        'OR',
                        style: TextStyle(
                          fontSize: 11,
                          letterSpacing: .5,
                          fontWeight: FontWeight.w800,
                          color: _accent(context),
                        ),
                      ),
                    ),
                    Expanded(child: Divider(color: colors.outlineVariant)),
                  ],
                ),
              ),
            if (group.ways.length > 1)
              Text(
                'Option ${i + 1}',
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
            _WayView(
              key: ValueKey((group.ways[i].id, i)),
              way: group.ways[i],
              alternative: group.ways.length > 1,
              inventory: inventory,
              preparation: preparation,
              onToggle: onToggle,
              checklist: checklist,
            ),
          ],
        ],
      ),
    );
  }
}

class _WayView extends StatelessWidget {
  final RequirementWay way;
  final bool alternative, checklist;
  final RequirementReadiness? inventory;
  final ApplicationPreparation? preparation;
  final Future<void> Function(RequirementItem)? onToggle;
  const _WayView({
    super.key,
    required this.way,
    required this.alternative,
    required this.checklist,
    this.inventory,
    this.preparation,
    this.onToggle,
  });

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final choice = way.items.length > 1 && way.requiredCount < way.items.length;
    final preparedNames = [
      for (final item in way.items)
        if (preparation?.owns(item) == true) item.name,
    ];
    // Partition within this way only, preserving CMS order in each partition.
    final orderedItems = [
      ...way.items.where((item) => preparation?.owns(item) == true),
      ...way.items.where((item) => preparation?.owns(item) != true),
    ];
    final items = [
      for (final item in orderedItems)
        _ItemView(
          item: item,
          inventory: inventory,
          preparation: preparation,
          checklist: checklist,
          onToggle: onToggle,
        ),
    ];
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (way.items.length != 1 || alternative)
          Padding(
            padding: const EdgeInsets.only(top: 3),
            child: Text(
              way.instruction,
              style: TextStyle(
                fontSize: 13,
                height: 1.35,
                fontWeight: FontWeight.w600,
                color: _accent(context),
              ),
            ),
          ),
        if (way.qualification != null)
          Padding(
            padding: const EdgeInsets.only(top: 3),
            child: Text(
              way.qualification!,
              style: TextStyle(
                fontSize: 13,
                height: 1.35,
                color: colors.onSurfaceVariant,
              ),
            ),
          ),
        if (choice || way.items.length > 3)
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            childrenPadding: const EdgeInsets.only(bottom: 4),
            dense: true,
            visualDensity: VisualDensity.compact,
            shape: const Border(),
            collapsedShape: const Border(),
            iconColor: _accent(context),
            collapsedIconColor: _accent(context),
            title: Text(
              choice
                  ? 'View ${way.items.length} accepted items'
                  : 'View all ${way.items.length} required items',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: _accent(context),
              ),
            ),
            subtitle: preparedNames.isNotEmpty
                ? Text(
                    'Prepared: ${preparedNames.join(', ')}',
                    style: TextStyle(
                      fontSize: 12,
                      color: colors.onSurfaceVariant,
                    ),
                  )
                : null,
            children: items,
          )
        else
          ...items,
      ],
    );
    return alternative
        ? Container(
            margin: const EdgeInsets.only(top: 6),
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
            decoration: BoxDecoration(
              color: colors.primary.withValues(
                alpha: colors.brightness == Brightness.dark ? .08 : .045,
              ),
              borderRadius: BorderRadius.circular(12),
            ),
            child: content,
          )
        : content;
  }
}

class _ItemView extends StatelessWidget {
  final RequirementItem item;
  final RequirementReadiness? inventory;
  final ApplicationPreparation? preparation;
  final bool checklist;
  final bool detailsOnly;
  final Future<void> Function(RequirementItem)? onToggle;
  const _ItemView({
    required this.item,
    this.inventory,
    this.preparation,
    required this.checklist,
    this.detailsOnly = false,
    this.onToggle,
  });

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final checked = preparation?.owns(item) == true;
    final style = TextStyle(
      fontSize: 13,
      height: 1.45,
      color: colors.onSurfaceVariant,
    );
    final linked =
        (item.type == 'document' && item.documentId != null) ||
        (item.type == 'government_id' && item.governmentIdId != null);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (checklist)
            SizedBox(
              width: 44,
              height: 44,
              child: Checkbox(
                key: ValueKey('prepare-item-${item.id}'),
                value: checked,
                activeColor: _accent(context),
                checkColor: colors.surface,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(5),
                ),
                side: BorderSide(color: colors.onSurfaceVariant, width: 1.5),
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                semanticLabel:
                    '${checked ? 'Unprepare' : 'Prepare'} ${item.name}',
                onChanged: onToggle == null || item.id == null
                    ? null
                    : (_) => onToggle!(item),
              ),
            ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (!detailsOnly)
                  Padding(
                    padding: EdgeInsets.only(
                      top: checklist ? 11 : 4,
                      bottom: 4,
                    ),
                    child: Text(
                      item.name,
                      style: TextStyle(
                        fontSize: 14,
                        height: 1.3,
                        fontWeight: FontWeight.w600,
                        color: colors.onSurface,
                      ),
                    ),
                  ),
                if (!detailsOnly && item.quantity != null)
                  Text('Quantity: ${item.quantity}', style: style),
                if (!detailsOnly && item.submission != null)
                  Container(
                    margin: const EdgeInsets.symmetric(vertical: 4),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: colors.surfaceContainerHighest.withValues(
                        alpha: .5,
                      ),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      item.submission!,
                      style: style.copyWith(fontWeight: FontWeight.w600),
                    ),
                  ),
                if (item.instructions != null)
                  Text(item.instructions!, style: style),
                if (linked)
                  TextButton.icon(
                    style: TextButton.styleFrom(
                      padding: EdgeInsets.zero,
                      minimumSize: const Size(0, 32),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      textStyle: Theme.of(context).textTheme.labelLarge
                          ?.copyWith(fontSize: 12, fontWeight: FontWeight.w600),
                    ),
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => IdDetailsScreen(
                          idName: item.name,
                          recordType: item.type,
                          governmentId: item.type == 'document'
                              ? item.documentId
                              : item.governmentIdId,
                        ),
                      ),
                    ),
                    icon: const Icon(Icons.arrow_forward_rounded, size: 14),
                    iconAlignment: IconAlignment.end,
                    label: Text(
                      item.type == 'document' ? 'View document' : 'View ID',
                      semanticsLabel: 'View ${item.name}',
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The row opens information; only its checkbox changes preparation.
class _ChecklistCard extends StatefulWidget {
  const _ChecklistCard({
    super.key,
    required this.title,
    required this.subtitle,
    required this.leading,
    required this.children,
  });
  final String title, subtitle;
  final Widget leading;
  final List<Widget> children;
  @override
  State<_ChecklistCard> createState() => _ChecklistCardState();
}

class _ChecklistCardState extends State<_ChecklistCard> {
  bool expanded = false;
  @override
  Widget build(BuildContext context) => ListTileTheme.merge(
    minLeadingWidth: 32,
    horizontalTitleGap: 8,
    minVerticalPadding: 6,
    titleAlignment: ListTileTitleAlignment.center,
    child: ExpansionTile(
      dense: true,
      minTileHeight: 64,
      tilePadding: const EdgeInsets.symmetric(horizontal: 12),
      childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      shape: const Border(),
      collapsedShape: const Border(),
      leading: SizedBox(
        width: 32,
        height: 48,
        child: Center(child: widget.leading),
      ),
      title: Text(
        widget.title,
        style: const TextStyle(
          fontSize: 14,
          height: 1.25,
          fontWeight: FontWeight.w700,
        ),
      ),
      subtitle: widget.subtitle.isEmpty
          ? null
          : Text(
              widget.subtitle,
              style: TextStyle(
                fontSize: 12,
                height: 1.25,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
      trailing: Icon(
        expanded ? Icons.keyboard_arrow_down : Icons.chevron_right,
        size: 22,
      ),
      onExpansionChanged: (value) => setState(() => expanded = value),
      children: widget.children,
    ),
  );
}

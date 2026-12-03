import 'roadmap_dialog.dart';
import '../../core/widgets/id_placeholder_icon.dart';

import 'package:flutter/material.dart';

import '../../core/api_config.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/catalog_image.dart';
import '../../models/government_id.dart';
import '../../models/roadmap_plan.dart';
import '../../services/api_service.dart';
import '../ids/id_details_screen.dart';
import '../profile/manage_inventory_screen.dart';
import 'roadmap_widgets.dart';

/// Full-page chooser for one unresolved requirement, such as the accepted ID a
/// Passport still needs. Pops with the chosen option; the caller confirms and
/// saves it.
class SuggestedOptionsScreen extends StatefulWidget {
  const SuggestedOptionsScreen({
    super.key,
    required this.plan,
    required this.step,
    this.preparationItemId,
  });

  final RoadmapPlan plan;
  final RoadmapPlanStep step;
  final int? preparationItemId;

  @override
  State<SuggestedOptionsScreen> createState() => _SuggestedOptionsScreenState();
}

class _SuggestedOptionsScreenState extends State<SuggestedOptionsScreen> {
  var _showOtherOptions = false;
  var _showPossibleIds = false;
  bool? _applies;
  bool _reviewCondition = false;
  bool _changeAlternative = false;
  int? _selectedItemId;
  Map<String, dynamic>? _selectedOption;
  Map<String, dynamic>? _selectedWay;
  Map? _selectedItem;

  bool get _singleChoice {
    if (_conditional ||
        _chooseAlternative ||
        widget.preparationItemId != null ||
        step.preparationFinished ||
        step.acceptedWays.length != 1)
      return false;
    final way = step.acceptedWays.single;
    final items = (way['items'] as List? ?? const []).whereType<Map>().toList();
    return way['required_count'] == 1 &&
        items.length > 1 &&
        items.every(
          (item) =>
              item['item_id'] is int &&
              item['type'] != 'any_valid_id' &&
              item['requestable_copy'] != true &&
              item['confirmed'] != true &&
              (item['inventory_candidates'] as List? ?? const []).isEmpty,
        );
  }

  bool get _notApplicable => step.preparationStatus == 'not_applicable';
  bool get _conditional =>
      step.conditionNeedsReview || _reviewCondition || _notApplicable;
  bool get _chooseAlternative =>
      widget.plan.journeyVersion >= 3 &&
      step.acceptedWays.length > 1 &&
      (!step.alternativeSelected || _changeAlternative);

  final _documents = <int, Future<GovernmentIdDetails>>{};
  final Map<String, String> _images = {};

  @override
  void initState() {
    super.initState();
    if (_notApplicable) _applies = false;
    final types = widget.step.acceptedWays
        .expand((way) => (way['items'] as List? ?? const []).whereType<Map>())
        .map((item) => item['type'])
        .toSet();
    for (final type in ['government_id', 'document']) {
      if (!types.contains(type)) continue;
      final request = type == 'document'
          ? ApiService.getDocuments()
          : ApiService.getGovernmentIds();
      request
          .then((records) {
            if (!mounted) return;
            setState(() {
              for (final record in records) {
                if (record.imageUrl != null) {
                  _images['$type:${record.raw['id']}'] = record.imageUrl!;
                }
              }
            });
          })
          .catchError((_) {});
    }
  }

  RoadmapPlanStep get step => widget.step;
  bool get _path => step.resolutionKind == 'path';

  /// "ID", "document" or "option", depending on what is being offered.
  ({String one, String many}) get _noun {
    final types = step.suggestions.map((option) => option['type']).toSet();
    if (types.length == 1 && types.first == 'government_id') {
      return (one: 'ID', many: 'IDs');
    }
    if (types.length == 1 && types.first == 'document') {
      return (one: 'document', many: 'Documents');
    }
    return (one: 'option', many: 'Options');
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final ownerKey =
        step.ownerKey ?? step.resolutionKey?.split(':').take(2).join(':');
    final owner = widget.plan.steps
        .where((item) => item.identity == ownerKey)
        .firstOrNull;
    final journey = owner == null
        ? 'your journey'
        : 'your ${owner.name} journey';
    final noun = _noun;
    final manualIdOption = step.suggestions
        .where((option) => option['manual_confirmation'] == true)
        .firstOrNull;
    final possibleIds = step.suggestions
        .where((option) => option['manual_confirmation'] != true)
        .toList();
    final exampleNames = possibleIds
        .where((option) => option['type'] == 'government_id')
        .map((option) => option['name'])
        .whereType<String>()
        .where((name) => name.trim().isNotEmpty)
        .take(2)
        .toList();
    final flagged = step.suggestions
        .where((option) => option['recommended'] == true)
        .take(3)
        .toList();
    // Recommended first, then alternatives, so up to three show without
    // tapping "View other accepted options".
    final shortlist = manualIdOption != null
        ? possibleIds.take(3).toList()
        : _path
        ? step.suggestions
        : [
            ...step.suggestions.where(
              (option) => option['manual_confirmation'] == true,
            ),
            ...flagged,
            ...step.suggestions.where(
              (option) =>
                  !flagged.contains(option) &&
                  option['manual_confirmation'] != true,
            ),
          ].take(flagged.length > 3 ? flagged.length : 3).toList();
    final otherOptions = possibleIds
        .where((option) => !shortlist.contains(option))
        .toList();
    final conditional = _conditional;
    final selectedWay = step.acceptedWays
        .where((way) => way['way_id'] == step.selectedWayId)
        .firstOrNull;
    final focused = conditional || _chooseAlternative
        ? null
        : step.preparationItems
              .where((item) => item['item_id'] == widget.preparationItemId)
              .firstOrNull;
    final title =
        focused?['name'] as String? ??
        (manualIdOption != null
            ? 'One more ID for ${owner?.name ?? 'this application'}'
            : _path
            ? 'Choose Application Requirements'
            : step.acceptedWays.isNotEmpty || conditional
            ? step.name
            : 'Suggested ${noun.many} for ${owner?.name ?? 'this target'}');
    final subtitle = manualIdOption != null
        ? 'Your birth certificate needs to be paired with one government-issued ID.'
        : _path
        ? 'Choose the applicant checklist that fits you for $journey.'
        : step.acceptedWays.isNotEmpty || conditional
        ? (step.preparationFinished
              ? 'Review what you prepared.'
              : step.message ?? '')
        : step.remainingCount > 1
        ? 'You still need ${step.remainingCount} accepted ${noun.one == 'ID' ? 'IDs' : '${noun.one}s'} from one accepted combination before continuing $journey.'
        : 'You still need an accepted ${noun.one} before continuing $journey.';

    final single =
        step.acceptedWays.length == 1 &&
        (step.acceptedWays.first['items'] as List? ?? const []).length == 1;
    final singleWay = focused != null
        ? selectedWay
        : (single ? step.acceptedWays.first : null);
    final singleItem =
        focused ?? (single ? (singleWay!['items'] as List).first as Map : null);
    final copy = !conditional && singleItem?['requestable_copy'] == true;
    final copyDocument =
        (copy || conditional) && singleItem?['type'] == 'document'
        ? singleItem!['document_id'] as int?
        : null;
    final copyActions =
        copy && copyDocument == null && singleItem!['confirmed'] != true;
    final manual = singleItem != null && _isManualTask(singleWay!, singleItem);

    return Scaffold(
      bottomNavigationBar: _singleChoice
          ? SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
                child: FilledButton(
                  onPressed: _selectedItem == null
                      ? null
                      : () {
                          if (_selectedItem!['can_confirm'] == true ||
                              (_selectedItem!['type'] == 'custom' &&
                                  !_selectedItem!.containsKey('can_confirm'))) {
                            _confirmItem(_selectedWay!, _selectedItem!);
                          } else if (_selectedOption != null) {
                            _confirm(_selectedOption!);
                          } else {
                            _reviewInventory();
                          }
                        },
                  child: Text(
                    _selectedItem == null
                        ? 'Choose an option'
                        : (_selectedItem!['can_confirm'] == true ||
                              (_selectedItem!['type'] == 'custom' &&
                                  !_selectedItem!.containsKey('can_confirm')))
                        ? 'Use selected item'
                        : _selectedOption != null
                        ? 'Add to Journey'
                        : 'Review My IDs & Docs',
                  ),
                ),
              ),
            )
          : copyDocument != null
          ? _documentActions(copyDocument, singleWay!, singleItem!)
          : conditional || copyActions || (manual && !step.preparationFinished)
          ? SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
                child: SizedBox(
                  width: double.infinity,
                  child: copyActions
                      ? _copyActions(singleWay!, singleItem)
                      : FilledButton(
                          onPressed: conditional
                              ? (_applies == null ||
                                        (_notApplicable && _applies == false) ||
                                        (_reviewCondition && _applies == true)
                                    ? null
                                    : () => Navigator.pop(context, {
                                        'applies': _applies,
                                      }))
                              : () => _confirmItem(singleWay!, singleItem!),
                          child: Text(
                            conditional ? 'Continue' : 'Mark as prepared',
                          ),
                        ),
                ),
              ),
            )
          : null,
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        toolbarHeight: 48,
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        leading: IconButton(
          tooltip: 'Back',
          onPressed: () => Navigator.pop(context),
          icon: Icon(Icons.arrow_back_rounded, color: colors.primary),
        ),
      ),
      body: SafeArea(
        top: false,
        child: SingleChildScrollView(
          key: const ValueKey('roadmap-options-scroll'),
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 880),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (conditional) ...[
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: colors.primaryContainer,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          'Conditional Requirement',
                          style: Theme.of(context).textTheme.labelLarge?.copyWith(
                            color: colors.onPrimaryContainer,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                  ],
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 28,
                      height: 1.15,
                      letterSpacing: -.4,
                      fontWeight: FontWeight.w800,
                      color: colors.onSurface,
                    ),
                  ),
                  if (!single && !conditional && step.acceptedWays.isEmpty) ...[
                    const SizedBox(height: 10),
                    Text(
                      subtitle,
                      style: TextStyle(
                        fontSize: 14,
                        height: 1.4,
                        color: colors.onSurface,
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),
                  if (copyDocument == null &&
                      step.conditionLabel?.trim().isNotEmpty == true) ...[
                    Text(
                      'Why this is conditional',
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'This requirement applies when: ${step.conditionLabel!.trim()}',
                    ),
                    const SizedBox(height: 16),
                  ] else if (conditional && copyDocument == null) ...[
                    const Text(
                      'This requirement applies only in certain circumstances. The specific condition is not available; check with the issuing office before answering.',
                    ),
                    const SizedBox(height: 16),
                  ],
                  if (copyDocument != null)
                    _documentPreparation(copyDocument, singleWay!, singleItem!)
                  else if (!conditional && _chooseAlternative) ...[
                    Text(
                      'Choose one way to meet this requirement.',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 12),
                    for (final (index, way) in step.acceptedWays.indexed)
                      _alternative(way, index),
                  ] else if (focused != null && selectedWay != null) ...[
                    _acceptedWay(
                      selectedWay,
                      step.acceptedWays.indexOf(selectedWay),
                      focus: focused,
                    ),
                  ] else
                    for (final (index, way) in step.acceptedWays.indexed)
                      if (conditional ||
                          widget.plan.journeyVersion < 3 ||
                          selectedWay == null ||
                          way == selectedWay)
                        _acceptedWay(way, index),
                  if (!conditional &&
                      !_chooseAlternative &&
                      widget.plan.journeyVersion >= 3 &&
                      step.acceptedWays.length > 1)
                    TextButton(
                      onPressed: () =>
                          setState(() => _changeAlternative = true),
                      child: const Text('Change alternative'),
                    ),
                  if (!conditional && step.conditionLabel != null)
                    TextButton(
                      onPressed: () => setState(() {
                        _reviewCondition = true;
                        _applies = true;
                      }),
                      child: const Text('Change applicability answer'),
                    ),
                  if (conditional && copyDocument == null) ...[
                    const SizedBox(height: 20),
                    Text(
                      'Does this apply to you?',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    RadioListTile<bool>(
                      title: const Text('Yes, this applies to me.'),
                      value: true,
                      groupValue: _applies,
                      onChanged: (value) => setState(() => _applies = value),
                    ),
                    RadioListTile<bool>(
                      title: const Text('No, this does not apply.'),
                      value: false,
                      groupValue: _applies,
                      onChanged: (value) => setState(() => _applies = value),
                    ),
                  ],
                  if (!_path &&
                      step.acceptedWays.isEmpty &&
                      !conditional &&
                      step.suggestions.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: Text(
                        'Suggested acquisitions',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                  if (step.acceptedWays.isEmpty && manualIdOption != null) ...[
                    _manualIdChoice(manualIdOption, exampleNames),
                    if (_showPossibleIds) ...[
                      const SizedBox(height: 16),
                      Text(
                        'Possible IDs to get',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'These are IDs you can explore. Check the ID’s printed details and confirm acceptance with the issuing agency.',
                        style: TextStyle(color: colors.onSurfaceVariant),
                      ),
                      const SizedBox(height: 12),
                    ],
                  ],
                  if (step.acceptedWays.isEmpty &&
                      !conditional &&
                      (manualIdOption == null || _showPossibleIds))
                    for (final option in shortlist)
                      _card(option, possibleId: manualIdOption != null),
                  if (step.acceptedWays.isEmpty &&
                      !conditional &&
                      (manualIdOption == null || _showPossibleIds) &&
                      otherOptions.isNotEmpty) ...[
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        onPressed: () => setState(
                          () => _showOtherOptions = !_showOtherOptions,
                        ),
                        icon: Icon(
                          _showOtherOptions
                              ? Icons.expand_less
                              : Icons.expand_more,
                          size: 18,
                        ),
                        label: Text(
                          _showOtherOptions
                              ? step.acceptedWays.isEmpty
                                    ? 'Hide other accepted options'
                                    : 'Hide more acquisitions'
                              : step.acceptedWays.isEmpty
                              ? 'View other accepted options'
                              : 'View more acquisitions',
                          style: const TextStyle(fontSize: 13),
                        ),
                      ),
                    ),
                    if (_showOtherOptions)
                      for (final option in otherOptions)
                        _card(option, possibleId: manualIdOption != null),
                  ],
                  const SizedBox(height: 12),
                  if (!single && !conditional) const RoadmapSuggestionNotice(),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _alternative(Map<String, dynamic> way, int index) {
    final items = (way['items'] as List).whereType<Map>().toList();
    final count = way['required_count'] as int;
    final wayId = way['way_id'];
    final selected = wayId == step.selectedWayId;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: RoadmapCard(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Option ${index + 1}',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              if (wayId == step.recommendedWayId)
                const Text('Recommended for your journey'),
              for (final item in items) Text(item['name'] as String),
              if (items.length > 1)
                Text(
                  count >= items.length
                      ? 'All items in this option are required.'
                      : 'Prepare $count of these items.',
                ),
              if (way['qualification_label'] case final String qualification)
                Text(qualification),
              const SizedBox(height: 8),
              FilledButton(
                onPressed: selected
                    ? null
                    : () => Navigator.pop(context, {
                        'choose_way': true,
                        'way_id': wayId,
                      }),
                child: Text(
                  selected ? 'Selected' : 'Choose option ${index + 1}',
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _copyActions(Map<String, dynamic> way, Map item) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      FilledButton(
        onPressed: () => _confirmItem(way, item, requiredCopy: true),
        child: const Text('Yes, I have the required copy'),
      ),
      if (item['copy_answer'] != false) ...[
        const SizedBox(height: 6),
        OutlinedButton(
          onPressed: () => Navigator.pop(context, {
            'item_id': item['item_id'],
            'way_id': way['way_id'],
            'has_required_copy': false,
          }),
          child: const Text('No, I need to request a copy'),
        ),
      ],
    ],
  );

  Widget _acceptedWay(Map<String, dynamic> way, int index, {Map? focus}) {
    final multiple = step.acceptedWays.length > 1;
    final count = way['required_count'] as int;
    final items = focus == null ? (way['items'] as List? ?? const []) : [focus];
    final single =
        focus != null || (step.acceptedWays.length == 1 && items.length == 1);
    final label = count >= items.length
        ? 'Prepare all ${items.length} items'
        : 'Choose $count ${count == 1 ? 'item' : 'items'} to use';
    final ordered = items.whereType<Map>().toList();
    Map<String, dynamic>? suggestion(Map item) {
      if (item['requestable_copy'] == true || _conditional) return null;
      final type = item['type'];
      final id = type == 'government_id'
          ? item['government_id_id']
          : item['document_id'];
      return step.suggestions
          .where(
            (option) =>
                option['way_id'] == way['way_id'] &&
                option['type'] == type &&
                id != null &&
                option['id'] == id,
          )
          .firstOrNull;
    }

    int rank(Map item) {
      if (item['already_owned'] == true || item['confirmed'] == true) return 0;
      if (suggestion(item)?['recommended'] == true) return 1;
      return 2;
    }

    final indexed = ordered.indexed.toList()
      ..sort((a, b) {
        final order = rank(a.$2).compareTo(rank(b.$2));
        return order == 0 ? a.$1.compareTo(b.$1) : order;
      });
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!single && items.length > 1)
          Padding(
            padding: const EdgeInsets.only(top: 4, bottom: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (multiple) ...[
                  Text(
                    'Option ${index + 1}',
                    style: Theme.of(context).textTheme.labelLarge,
                  ),
                  const SizedBox(height: 6),
                ],
                Text(
                  label,
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  count >= items.length
                      ? 'Use all the items in this combination to meet this requirement.'
                      : count == 1
                      ? 'Select one accepted ID or document for this requirement.'
                      : 'Select $count accepted items from this list for this requirement.',
                ),
                const SizedBox(height: 12),
                Text(
                  '${items.length} accepted options',
                  style: Theme.of(context).textTheme.labelLarge?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        if (way['qualification_label'] case final String qualification)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(qualification),
          ),
        for (final (_, item) in indexed) ...[
          _unifiedItem(way, item, suggestion(item), single: single),
          if (single &&
              item['type'] == 'document' &&
              item['document_id'] is int)
            _requestMethods(item['document_id'] as int),
          if (item['type'] == 'any_valid_id' && !_conditional)
            for (final option in step.suggestions.where(
              (option) =>
                  option['way_id'] == way['way_id'] &&
                  option['type'] == 'government_id',
            ))
              _genericAcquisition(option),
        ],
      ],
    );
  }

  Future<GovernmentIdDetails> _document(int id) =>
      _documents.putIfAbsent(id, () => ApiService.getDocument(id));

  Widget _documentPreparation(int id, Map<String, dynamic> way, Map item) =>
      FutureBuilder<GovernmentIdDetails>(
        future: _document(id),
        builder: (context, snapshot) {
          final theme = Theme.of(context);
          final record = snapshot.data;
          final description = record?.description?.trim() ?? '';
          final hasInstructions = RoadmapRequirementInstructions.hasContent(
            item,
          );
          final qualification = way['qualification_label'] as String?;
          final methods = _documentMethods(record);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (!_conditional && description.isNotEmpty) ...[
                Text(description, style: theme.textTheme.bodyMedium),
                const SizedBox(height: 16),
              ],
              if (hasInstructions || qualification != null) ...[
                Material(
                  color: Color.alphaBlend(
                    AppTheme.accentGold.withValues(
                      alpha: theme.brightness == Brightness.dark ? .12 : .18,
                    ),
                    theme.colorScheme.surface,
                  ),
                  shape: AppTheme.cardShape(theme.colorScheme),
                  clipBehavior: Clip.antiAlias,
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          Icons.description_outlined,
                          size: 22,
                          color: theme.brightness == Brightness.dark
                              ? AppTheme.accentGold
                              : const Color(0xFF805600),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (hasInstructions)
                                RoadmapRequirementInstructions(item: item),
                              if (qualification != null) ...[
                                if (hasInstructions) const SizedBox(height: 6),
                                Text(qualification),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
              ],
              if (methods.isNotEmpty)
                RoadmapCard(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          'Ways to Request',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'You can request a copy through any of the methods below.',
                          style: theme.textTheme.bodyMedium,
                        ),
                        const SizedBox(height: 12),
                        for (final method in methods)
                          RequestMethodCard(
                            record: record!,
                            method: method,
                            compact: true,
                          ),
                      ],
                    ),
                  ),
                ),
            ],
          );
        },
      );

  Widget _documentActions(int id, Map<String, dynamic> way, Map item) {
    final name = item['name'] as String;
    final confirmed = item['confirmed'] == true;
    return Material(
      color: Theme.of(context).scaffoldBackgroundColor,
      child: SafeArea(
        top: false,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * .45,
          ),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (_conditional) ...[
                  Text(
                    'Does this apply to you?',
                    style: Theme.of(context).textTheme.titleSmall
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  if (step.conditionLabel?.trim().isNotEmpty == true)
                    Text(step.conditionLabel!.trim())
                  else
                    const Text(
                      'Check with the issuing office to see if this requirement applies.',
                    ),
                  RadioListTile<bool>(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    title: const Text('Yes, this applies to me.'),
                    value: true,
                    groupValue: _applies,
                    onChanged: (value) => setState(() => _applies = value),
                  ),
                  RadioListTile<bool>(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    title: const Text('No, this does not apply.'),
                    value: false,
                    groupValue: _applies,
                    onChanged: (value) => setState(() => _applies = value),
                  ),
                  FilledButton(
                    onPressed:
                        _applies == null ||
                            (_notApplicable && _applies == false) ||
                            (_reviewCondition && _applies == true)
                        ? null
                        : () => Navigator.pop(context, {'applies': _applies}),
                    child: const Text('Continue'),
                  ),
                ] else ...[
                  Text(
                    confirmed
                        ? 'Required copy confirmed'
                        : 'Do you already have the required copy of $name?',
                    style: Theme.of(context).textTheme.titleSmall
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 12),
                  if (confirmed)
                    OutlinedButton(
                      onPressed: () => Navigator.pop(context, {
                        'item_id': item['item_id'],
                        'way_id': way['way_id'],
                        'has_required_copy': false,
                      }),
                      child: const Text('Undo'),
                    )
                  else
                    _copyActions(way, item),
                ],
                const SizedBox(height: 8),
                TextButton.icon(
                  onPressed: () => _openDirectory(id, 'document', name),
                  icon: const Icon(Icons.open_in_new_rounded, size: 18),
                  label: const Text('View Details in Directory'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  List<Map<String, dynamic>> _documentMethods(GovernmentIdDetails? record) =>
      record?.requestMethods
          .where(
            (method) =>
                method['label'] is String &&
                (method['label'] as String).trim().isNotEmpty,
          )
          .toList() ??
      const [];

  Widget _requestMethods(int documentId) => FutureBuilder<GovernmentIdDetails>(
    future: _document(documentId),
    builder: (context, snapshot) {
      final record = snapshot.data;
      final methods = _documentMethods(record);
      if (methods.isEmpty) return const SizedBox.shrink();
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 8, bottom: 10),
            child: Text(
              'Ways to Request',
              style: Theme.of(context).textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
          ),
          for (final method in methods)
            RequestMethodCard(record: record!, method: method),
        ],
      );
    },
  );

  void _openDirectory(int id, String type, String name) =>
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) =>
              IdDetailsScreen(governmentId: id, recordType: type, idName: name),
        ),
      );

  Widget _genericAcquisition(Map<String, dynamic> option) => _unifiedItem(
    {'way_id': option['way_id']},
    {
      'type': 'government_id',
      'government_id_id': option['id'],
      'name': option['name'],
    },
    option,
    single: false,
  );

  Widget _unifiedItem(
    Map<String, dynamic> way,
    Map item,
    Map<String, dynamic>? option, {
    required bool single,
  }) {
    if (_singleChoice) return _selectableAcceptedItem(way, item, option);
    final owned = item['already_owned'] == true;
    final acquired = item['acquisition_completed'] == true;
    final confirmed = item['confirmed'] == true;
    final canConfirm =
        item['can_confirm'] == true ||
        (item['type'] == 'custom' && !item.containsKey('can_confirm'));
    final document = item['type'] == 'document';
    final recordId = document ? item['document_id'] : item['government_id_id'];
    final linked =
        recordId is int && ['government_id', 'document'].contains(item['type']);
    final imagePath =
        option?['image_url'] as String? ?? _images['${item['type']}:$recordId'];
    final time = _meaningfulOptionTime(option?['processing_time'] as String?);
    final cost = _knownOptionCost(option?['known_cost']);
    final copy = item['requestable_copy'] == true;
    final hasDetails =
        RoadmapRequirementInstructions.hasContent(item) ||
        owned ||
        acquired ||
        confirmed ||
        option != null ||
        time != null ||
        cost != null;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: Theme.of(context).colorScheme.brightness == Brightness.dark
            ? Theme.of(context).colorScheme.surfaceContainer
            : const Color(0xFFF9FBFE),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(
            color: AppTheme.cardBorder(Theme.of(context).colorScheme),
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: linked
              ? () => _openDirectory(
                  recordId,
                  item['type'] as String,
                  item['name'] as String,
                )
              : null,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (imagePath != null && imagePath.trim().isNotEmpty) ...[
                      SizedBox(
                        width: 76,
                        height: 64,
                        child: Image.network(
                          Uri.parse(ApiConfig.baseUrl)
                              .resolve(imagePath)
                              .toString(),
                          fit: BoxFit.contain,
                          errorBuilder: (_, _, _) => const SizedBox.shrink(),
                        ),
                      ),
                      const SizedBox(width: 12),
                    ],
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (!single || item['name'] != step.name)
                            Text(
                              '${item['name']}',
                              style: Theme.of(context).textTheme.titleSmall
                                  ?.copyWith(fontWeight: FontWeight.w700),
                            ),
                          if (RoadmapRequirementInstructions.hasContent(item))
                            RoadmapRequirementInstructions(
                              item: item,
                              labelFormat: single,
                            ),
                          if (owned ||
                              acquired ||
                              option != null ||
                              confirmed) ...[
                            const SizedBox(height: 4),
                            Text(
                              owned
                                  ? 'In My IDs & Docs'
                                  : confirmed
                                  ? 'Confirmed'
                                  : acquired
                                  ? 'Acquisition completed'
                                  : option?['in_journey'] == true
                                  ? 'In your journey'
                                  : 'Guided acquisition available',
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(
                                    color: Theme.of(context)
                                        .colorScheme
                                        .onSurfaceVariant,
                                  ),
                            ),
                          ],
                          if (time != null)
                            Text(
                              time,
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          if (cost != null)
                            Text(
                              cost,
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
                if (!hasDetails && !linked)
                  const Text(
                    'No additional instructions are available. Check with the issuing office for details.',
                  ),
                if (linked)
                  TextButton.icon(
                    onPressed: () => _openDirectory(
                      recordId,
                      item['type'] as String,
                      item['name'] as String,
                    ),
                    icon: const Icon(Icons.info_outline_rounded, size: 18),
                    label: const Text('View Details in Directory'),
                  ),
                const SizedBox(height: 6),
                if (!_conditional && copy && !confirmed) ...[
                  Text(
                    item['copy_answer'] == false
                        ? 'Required copy still pending.'
                        : 'Do you already have the required copy of ${item['name']}?',
                  ),
                  if (!single) _copyActions(way, item),
                ],
                if (!_conditional && confirmed)
                  TextButton(
                    onPressed: () => Navigator.pop(context, {
                      'item_id': item['item_id'],
                      'way_id': way['way_id'],
                      if (copy)
                        'has_required_copy': false
                      else
                        'unconfirm': true,
                    }),
                    child: const Text('Undo'),
                  )
                else if (!_conditional &&
                    !copy &&
                    canConfirm &&
                    !step.preparationFinished &&
                    !(single && _isManualTask(way, item)))
                  FilledButton(
                    onPressed: () => _confirmItem(way, item),
                    child: Text(
                      owned || acquired
                          ? (document ? 'Use this document' : 'Use this ID')
                          : 'I have this',
                    ),
                  )
                else if (!_conditional && option != null)
                  FilledButton(
                    onPressed: () => _confirm(option),
                    child: Text(
                      option['in_journey'] == true
                          ? 'Use this option'
                          : 'Add to Journey',
                    ),
                  ),
                if (!_conditional &&
                    !copy &&
                    linked &&
                    !confirmed &&
                    !canConfirm &&
                    !step.preparationFinished)
                  FilledButton.tonal(
                    onPressed: _reviewInventory,
                    child: Text(document ? 'Use this document' : 'Use this ID'),
                  ),
                if (!_conditional && !confirmed && !step.preparationFinished)
                  for (final candidate
                      in (item['inventory_candidates'] as List? ?? const [])
                          .whereType<Map>())
                    TextButton(
                      onPressed: () =>
                          _confirmItem(way, item, evidence: candidate),
                      child: Text('Use ${candidate['name']}'),
                    ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _selectableAcceptedItem(
    Map<String, dynamic> way,
    Map item,
    Map<String, dynamic>? option,
  ) {
    final colors = Theme.of(context).colorScheme;
    final type = item['type'];
    final id = type == 'document'
        ? item['document_id']
        : item['government_id_id'];
    final linked = id is int && (type == 'document' || type == 'government_id');
    final imagePath = option?['image_url'] as String? ?? _images['$type:$id'];
    final selected = _selectedItemId == item['item_id'];
    final time = _meaningfulOptionTime(option?['processing_time'] as String?);
    final owned = item['already_owned'] == true;
    final acquired = item['acquisition_completed'] == true;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: colors.brightness == Brightness.dark
            ? colors.surfaceContainer
            : Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(
            color: selected ? colors.primary : AppTheme.cardBorder(colors),
            width: selected ? 1.5 : 1,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            InkWell(
              onTap: () => setState(() {
                _selectedItemId = item['item_id'] as int;
                _selectedItem = item;
                _selectedWay = way;
                _selectedOption = option;
              }),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Row(
                  children: [
                    if (imagePath != null && imagePath.trim().isNotEmpty) ...[
                      SizedBox(
                        width: 76,
                        height: 64,
                        child: Image.network(
                          Uri.parse(ApiConfig.baseUrl)
                              .resolve(imagePath)
                              .toString(),
                          fit: BoxFit.contain,
                          errorBuilder: (_, _, _) => const SizedBox.shrink(),
                        ),
                      ),
                      const SizedBox(width: 12),
                    ],
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${item['name']}',
                            style: Theme.of(context).textTheme.titleSmall
                                ?.copyWith(fontWeight: FontWeight.w700),
                          ),
                          if (RoadmapRequirementInstructions.hasContent(item))
                            RoadmapRequirementInstructions(
                              item: item,
                              labelFormat: false,
                            ),
                          if (owned || acquired || option != null)
                            Text(
                              owned
                                  ? 'In My IDs & Docs'
                                  : acquired
                                  ? 'Acquisition completed'
                                  : option?['in_journey'] == true
                                  ? 'In your journey'
                                  : 'Guided acquisition available',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          if (time != null)
                            Text(
                              time,
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                        ],
                      ),
                    ),
                    Radio<bool>(
                      value: true,
                      groupValue: selected,
                      onChanged: (_) => setState(() {
                        _selectedItemId = item['item_id'] as int;
                        _selectedItem = item;
                        _selectedWay = way;
                        _selectedOption = option;
                      }),
                    ),
                  ],
                ),
              ),
            ),
            if (linked) ...[
              Divider(height: 1, color: colors.outlineVariant),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton.icon(
                  onPressed: () => _openDirectory(
                    id,
                    type as String,
                    item['name'] as String,
                  ),
                  icon: const Icon(Icons.open_in_new_rounded, size: 18),
                  label: const Text('View Details in Directory'),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _reviewInventory() async {
    final review = await showDialog<bool>(
      context: context,
      builder: (context) => RoadmapDialog(
        title: const Text('Review My IDs & Docs'),
        content: const Text(
          'Record the ID or document you already have in My IDs & Docs, then return here to confirm its use for this requirement.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Review My IDs & Docs'),
          ),
        ],
      ),
    );
    if (review != true || !mounted) return;
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => const ManageInventoryScreen()),
    );
    if (saved == true && mounted) {
      Navigator.pop(context, <String, dynamic>{'refresh_inventory': true});
    }
  }

  bool _isManualTask(Map<String, dynamic> way, Map item) =>
      item['type'] == 'custom' &&
      item['can_confirm'] == true &&
      step.suggestions.isEmpty &&
      step.acceptedWays.length == 1 &&
      (way['items'] as List?)?.length == 1;

  Future<void> _confirmItem(
    Map<String, dynamic> way,
    Map item, {
    Map? evidence,
    bool requiredCopy = false,
  }) async {
    final manualTask = _isManualTask(way, item);
    final qualification = way['qualification_label'] as String?;
    final validity = item['requires_validity_confirmation'] == true;
    final mayNotQualify =
        !validity &&
        qualification != null &&
        way['qualification_scope'] == 'at_least_one';
    if (requiredCopy && qualification == null && !validity) {
      Navigator.pop(context, {
        'item_id': item['item_id'],
        'way_id': way['way_id'],
        'has_required_copy': true,
      });
      return;
    }
    final qualifies = await showDialog<bool>(
      context: context,
      builder: (context) => RoadmapDialog(
        title: Text(
          manualTask
              ? 'Mark as prepared?'
              : 'Use ${evidence?['name'] ?? item['name']}?',
        ),
        content: Text(
          [
            manualTask
                ? 'Confirm you have prepared ${item['name']}.'
                : 'Confirm that you have this item and intend to use it for ${step.name}.',
            if (validity) 'Confirm that this is a valid government-issued ID.',
            ?qualification,
            'Preparation also updates the Requirements checklist for this application.',
          ].join('\n\n'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          if (mayNotQualify)
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Use without qualification'),
            ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(
              qualification != null || validity
                  ? 'Confirm it qualifies'
                  : 'Confirm',
            ),
          ),
        ],
      ),
    );
    if (qualifies == null || !mounted) return;
    Navigator.pop(context, <String, dynamic>{
      if (item.containsKey('can_confirm'))
        'item_id': item['item_id']
      else ...{
        'type': 'manual',
        'id': item['item_id'],
      },
      'way_id': way['way_id'],
      if (evidence != null) 'evidence_id': evidence['id'],
      if (requiredCopy) 'has_required_copy': true,
      if (qualification != null || validity) 'qualifies': qualifies,
    });
  }

  String? get _ownerName {
    final ownerKey =
        step.ownerKey ?? step.resolutionKey?.split(':').take(2).join(':');
    return widget.plan.steps
        .where((item) => item.identity == ownerKey)
        .firstOrNull
        ?.name;
  }

  /// Asks over this page, so Cancel keeps the resident here to pick again.
  Future<void> _confirm(Map<String, dynamic> option) async {
    if (option['manual_confirmation'] == true) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) =>
            _ManualIdConfirmationDialog(name: option['name'] as String),
      );
      if (confirmed == true && mounted) Navigator.pop(context, option);
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => _AddOptionDialog(
        option: option,
        path: _path,
        ownerName: _ownerName,
        remaining: option['remaining_count'] as int? ?? step.remainingCount,
      ),
    );
    if (confirmed == true && mounted) Navigator.pop(context, option);
  }

  Widget _manualIdChoice(
    Map<String, dynamic> option,
    List<String> examples,
  ) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: RoadmapCard(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Your ID must show:',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            const Text(
              '• Your full name\n• A front-facing photo\n• Your signature or thumbmark',
            ),
            if (examples.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(
                'You can check IDs such as ${examples.join(' or ')}. Check the actual card for all the details above.',
              ),
            ],
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () => _confirm(option),
              child: const Text('I already have an ID like this'),
            ),
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: () =>
                  setState(() => _showPossibleIds = !_showPossibleIds),
              child: Text(
                _showPossibleIds ? 'Hide possible IDs' : 'I need to get an ID',
              ),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _card(Map<String, dynamic> option, {bool possibleId = false}) {
    final owned = option['already_owned'] == true;
    final inJourney = option['in_journey'] == true;
    final imagePath = option['image_url'] as String?;
    return SuggestedOptionCard(
      name: option['name'] as String,
      document: option['type'] == 'document',
      imageUrl: imagePath == null || imagePath.trim().isEmpty
          ? null
          : Uri.parse(ApiConfig.baseUrl).resolve(imagePath).toString(),
      processingTime: _meaningfulOptionTime(
        option['processing_time'] as String?,
      ),
      inJourney: inJourney,
      owned: owned,
      path: _path,
      needsReview: option['needs_review'] == true,
      remainingCount: option['remaining_count'] as int? ?? step.remainingCount,
      recommended: !_path && option['recommended'] == true,
      possibleId: possibleId,
      reasons: _path || possibleId
          ? const []
          : (option['recommendation_reasons'] as List? ?? const [])
                .whereType<String>()
                .toList(),
      knownCost: _path ? null : _knownOptionCost(option['known_cost']),
      unresolvedChoices: option['unresolved_choices'] as int? ?? 0,
      manualReviewSteps: option['manual_review_steps'] as int? ?? 0,
      actionLabel: _path
          ? 'Use This Checklist'
          : inJourney || owned
          ? 'Use This Option'
          : 'Add to Journey',
      onSelect: () => _confirm(option),
    );
  }
}

class _ManualIdConfirmationDialog extends StatefulWidget {
  const _ManualIdConfirmationDialog({required this.name});
  final String name;

  @override
  State<_ManualIdConfirmationDialog> createState() =>
      _ManualIdConfirmationDialogState();
}

class _ManualIdConfirmationDialogState
    extends State<_ManualIdConfirmationDialog> {
  bool checked = false;

  @override
  Widget build(BuildContext context) => RoadmapDialog(
    title: const Text('Check your actual ID'),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(widget.name),
        const SizedBox(height: 12),
        CheckboxListTile(
          value: checked,
          onChanged: (value) => setState(() => checked = value ?? false),
          title: const Text(
            'I have an ID with all these details, and it is valid for this application.',
          ),
          controlAffinity: ListTileControlAffinity.leading,
          contentPadding: EdgeInsets.zero,
        ),
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context, false),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: checked ? () => Navigator.pop(context, true) : null,
        child: const Text('Confirm ID'),
      ),
    ],
  );
}

String? _meaningfulOptionTime(String? text) {
  final value = displayProcessingTime(text);
  if (value == null) return null;
  return RegExp(
        r'\b(same[- ]day|on[- ]the[- ]spot)\b|\d+\s*(?:[-–—]\s*\d+)?\s*(?:(?:calendar|working|business)\s+)?(?:hours?|days?|weeks?|months?|years?)\b',
        caseSensitive: false,
      ).hasMatch(value)
      ? value
      : null;
}

String? _knownOptionCost(dynamic value) {
  if (value is! Map ||
      value['min'] is! num ||
      value['max'] is! num ||
      value['currency'] is! String) {
    return null;
  }
  final minimum = (value['min'] as num).toDouble();
  final maximum = (value['max'] as num).toDouble();
  final currency = (value['currency'] as String).trim();
  if (!minimum.isFinite ||
      !maximum.isFinite ||
      minimum < 0 ||
      maximum < minimum ||
      currency.isEmpty) {
    return null;
  }
  final prefix = currency == 'PHP' ? '₱' : '$currency ';
  final amount = minimum == maximum
      ? minimum.toStringAsFixed(2)
      : '${minimum.toStringAsFixed(2)}–${maximum.toStringAsFixed(2)}';
  return '$prefix$amount';
}

/// One accepted option: picture, name, Recommended/Alternative badge, why it
/// is suggested, and a full-width action.
class SuggestedOptionCard extends StatelessWidget {
  const SuggestedOptionCard({
    super.key,
    required this.name,
    required this.document,
    required this.imageUrl,
    required this.processingTime,
    required this.inJourney,
    required this.owned,
    required this.path,
    required this.remainingCount,
    required this.needsReview,
    required this.recommended,
    this.possibleId = false,
    required this.reasons,
    required this.knownCost,
    required this.unresolvedChoices,
    required this.manualReviewSteps,
    required this.actionLabel,
    required this.onSelect,
  });

  final String name, actionLabel;
  final int remainingCount, unresolvedChoices, manualReviewSteps;
  final String? imageUrl, processingTime, knownCost;
  final List<String> reasons;
  final bool document,
      inJourney,
      owned,
      path,
      needsReview,
      recommended,
      possibleId;
  final VoidCallback onSelect;

  Widget _rankBadge(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final dark = colors.brightness == Brightness.dark;
    final tint = recommended
        ? (dark ? const Color(0xFF81C784) : AppTheme.completedGreen)
        : colors.primary;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: tint.withValues(alpha: dark ? .16 : .09),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        possibleId
            ? 'Possible ID'
            : recommended
            ? 'Recommended'
            : 'Alternative',
        style: TextStyle(
          fontSize: 12,
          height: 1.2,
          fontWeight: FontWeight.w700,
          color: tint,
        ),
      ),
    );
  }

  Widget _statusBadge(BuildContext context, IconData icon, String label) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
      decoration: BoxDecoration(
        color: colors.onSurface.withValues(alpha: .04),
        borderRadius: BorderRadius.circular(7),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: colors.onSurfaceVariant),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 11,
                height: 1.25,
                color: colors.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final body = TextStyle(fontSize: 13, height: 1.4, color: colors.onSurface);
    final muted = TextStyle(
      fontSize: 12,
      height: 1.35,
      color: colors.onSurfaceVariant,
    );
    final facts = <String>[
      if (!owned && processingTime != null) processingTime!,
      if (!owned && knownCost != null) 'Additional fees: $knownCost',
    ];
    final notes = <String>[
      if (!path && unresolvedChoices > 0) 'Another requirement needs a choice.',
      if (!path && manualReviewSteps > 0) 'Some requirements need review.',
      if (!path && remainingCount > 1)
        'This accepted combination still needs $remainingCount items.',
      if (needsReview) 'Confirm this applicant path applies to you.',
    ];
    final nameText = Text(
      name,
      style: const TextStyle(
        fontSize: 16,
        height: 1.3,
        fontWeight: FontWeight.w700,
      ),
    );

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: RoadmapCard(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  CatalogImage(
                    url: imageUrl,
                    size: 72,
                    radius: 12,
                    fallback: RoadmapRecordIcon(document: document, size: 72),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (path)
                          nameText
                        else
                          // Badge sits beside the name when there is room,
                          // and under it on narrow screens or large text.
                          LayoutBuilder(
                            builder: (context, constraints) =>
                                constraints.maxWidth >=
                                    MediaQuery.textScalerOf(context).scale(230)
                                ? Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Expanded(child: nameText),
                                      const SizedBox(width: 8),
                                      _rankBadge(context),
                                    ],
                                  )
                                : Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      nameText,
                                      const SizedBox(height: 6),
                                      _rankBadge(context),
                                    ],
                                  ),
                          ),
                        if (!path && (owned || inJourney)) ...[
                          const SizedBox(height: 6),
                          _statusBadge(
                            context,
                            owned
                                ? Icons.check_circle_outline
                                : Icons.route_rounded,
                            owned
                                ? 'Already in My IDs & Docs'
                                : 'Already in your ID Journey',
                          ),
                        ],
                        for (final reason in reasons.take(2))
                          Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Text(reason, style: body),
                          ),
                        for (final note in notes)
                          Padding(
                            padding: const EdgeInsets.only(top: 5),
                            child: Text(note, style: muted),
                          ),
                        if (facts.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Wrap(
                              spacing: 10,
                              runSpacing: 3,
                              children: [
                                for (final fact in facts)
                                  Text(fact, style: muted),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              OutlinedButton(
                onPressed: onSelect,
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(48),
                  foregroundColor: colors.primary,
                  side: BorderSide(color: colors.primary, width: 1.3),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  textStyle: const TextStyle(
                    fontFamily: 'Google Sans',
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                child: Text(actionLabel),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// "Add PhilSys ID to Journey?": icon, what will happen, why it is suggested,
/// then Cancel or the action.
class _AddOptionDialog extends StatelessWidget {
  const _AddOptionDialog({
    required this.option,
    required this.path,
    required this.ownerName,
    required this.remaining,
  });

  final Map<String, dynamic> option;
  final bool path;
  final String? ownerName;
  final int remaining;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final dark = colors.brightness == Brightness.dark;
    final name = option['name'] as String;
    final owned = option['already_owned'] == true;
    final planned = option['in_journey'] == true;
    final document = option['type'] == 'document';
    final reason = path
        ? null
        : (option['recommendation_reasons'] as List? ?? const [])
              .whereType<String>()
              .firstOrNull;
    final title = path || planned || owned
        ? 'Use $name?'
        : 'Add $name to Journey?';
    final before = ownerName == null ? 'your target' : 'your $ownerName step';
    final message = path
        ? 'IDireksyon will use this application checklist and recalculate your ID journey.'
        : remaining > 1
        ? 'IDireksyon will use this option and recalculate your ID Journey. This accepted combination still needs ${remaining - 1} additional item${remaining == 2 ? '' : 's'}.'
        : owned
        ? 'This is already in My IDs & Docs. No new acquisition is needed.'
        : planned
        ? 'This is already in your ID journey. It will be scheduled before what needs it.'
        : 'IDireksyon will add $name before $before and recalculate the most efficient sequence based on your current documents.';
    // Named apart from the card's button behind this dialog.
    final action = path || planned || owned
        ? 'Use and Recalculate'
        : 'Add and Recalculate';
    final green = dark ? const Color(0xFF81C784) : AppTheme.completedGreen;
    final buttonShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(12),
    );
    const buttonText = TextStyle(
      fontFamily: 'Google Sans',
      fontSize: 15,
      fontWeight: FontWeight.w600,
    );

    return Dialog(
      backgroundColor: colors.surface,
      surfaceTintColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(22, 26, 22, 22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: ExcludeSemantics(
                  child: SizedBox.square(
                    dimension: 72,
                    child: Stack(
                      children: [
                        Container(
                          decoration: BoxDecoration(
                            color: colors.primary.withValues(alpha: .08),
                            shape: BoxShape.circle,
                          ),
                          alignment: Alignment.center,
                          child: document
                              ? Icon(
                                  Icons.description_outlined,
                                  color: colors.primary,
                                  size: 38,
                                )
                              : Center(
                                  child: IdPlaceholderIcon(
                                    color: colors.primary,
                                    size: 38,
                                  ),
                                ),
                        ),
                        if (!path && !owned && !planned)
                          Positioned(
                            right: 6,
                            bottom: 8,
                            child: Container(
                              decoration: BoxDecoration(
                                color: green,
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: colors.surface,
                                  width: 2,
                                ),
                              ),
                              child: Icon(
                                Icons.add_rounded,
                                size: 16,
                                color: colors.surface,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                title,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 21,
                  height: 1.2,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                message,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13.5,
                  height: 1.4,
                  color: colors.onSurface,
                ),
              ),
              if (reason != null) ...[
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  decoration: BoxDecoration(
                    color: colors.primary.withValues(alpha: .06),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: colors.primary.withValues(alpha: .12),
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.verified_user_outlined,
                        size: 30,
                        color: colors.primary,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text.rich(
                          TextSpan(
                            children: [
                              TextSpan(
                                text: 'Reason: ',
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  color: colors.primary,
                                ),
                              ),
                              TextSpan(text: reason),
                            ],
                          ),
                          style: TextStyle(
                            fontSize: 13,
                            height: 1.35,
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(
                    flex: 4,
                    child: OutlinedButton(
                      onPressed: () => Navigator.pop(context, false),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(48),
                        foregroundColor: colors.primary,
                        side: BorderSide(color: colors.primary, width: 1.3),
                        shape: buttonShape,
                        textStyle: buttonText,
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                      ),
                      child: const Text('Cancel'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 7,
                    child: ElevatedButton(
                      onPressed: () => Navigator.pop(context, true),
                      style: ElevatedButton.styleFrom(
                        minimumSize: const Size.fromHeight(48),
                        elevation: 0,
                        backgroundColor: AppTheme.primaryBlue,
                        foregroundColor: Colors.white,
                        shape: buttonShape,
                        textStyle: buttonText,
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                      ),
                      child: Text(action, textAlign: TextAlign.center),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

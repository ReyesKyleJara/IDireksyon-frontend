import '../../core/widgets/page_skeleton.dart';

import 'package:flutter/material.dart';

import '../../core/auth/auth_service.dart';
import '../../models/government_id.dart';
import '../../services/api_service.dart';
import '../profile/manage_inventory_screen.dart';
import 'roadmap_widgets.dart';
import 'suggested_roadmap_screen.dart';
import 'id_journey.dart';

class ConfirmDocumentsScreen extends StatefulWidget {
  const ConfirmDocumentsScreen({
    super.key,
    this.targetIds = const ['Passport ID'],
    this.targetCatalogIds = const [],
    this.targetDocumentIds = const [],
    this.existingJourneys = const [],
    this.loadTarget,
  });
  final List<String> targetIds;
  final List<int> targetCatalogIds;
  final List<int> targetDocumentIds;
  final List<IdJourney> existingJourneys;
  final Future<GovernmentIdDetails> Function()? loadTarget;
  @override
  State<ConfirmDocumentsScreen> createState() => _ConfirmDocumentsScreenState();
}

class _ConfirmDocumentsScreenState extends State<ConfirmDocumentsScreen> {
  List<({String type, int id, String name})> _owned = [];
  bool _loading = true;
  String? _error;
  GovernmentIdDetails? _targetDetails;
  List<Map<String, dynamic>> _requestMethods = [];
  bool _loadingRequirements = false;
  bool _requirementsUnavailable = false;
  final Map<(String, int), bool> _answers = {};
  bool _savingAnswers = false;

  @override
  void initState() {
    super.initState();
    _load();
    _loadRequirements();
  }

  Future<void> _loadRequirements() async {
    if (widget.targetCatalogIds.length + widget.targetDocumentIds.length != 1) return;
    setState(() { _loadingRequirements = true; _requirementsUnavailable = false; });
    try {
      final details = widget.loadTarget != null ? await widget.loadTarget!() : widget.targetCatalogIds.isNotEmpty
          ? await ApiService.getGovernmentId(widget.targetCatalogIds.single)
          : await ApiService.getDocument(widget.targetDocumentIds.single);
      if (mounted) setState(() { _targetDetails = details.generalDetails; _requestMethods = details.requestMethods; });
    } catch (_) {
      if (mounted) setState(() => _requirementsUnavailable = true);
    } finally {
      if (mounted) setState(() => _loadingRequirements = false);
    }
  }

  Widget _methods() {
    if (_requestMethods.isEmpty) return const SizedBox.shrink();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const SizedBox(height: 14),
      Text('Ways to request', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
      const Text('Available options for reference. You do not need to choose one now.'),
      for (final method in _requestMethods)
        ExpansionTile(
          title: Text('${method['label'] ?? 'Request method'}'),
          children: [
            for (final step in (method['guide'] as List? ?? const []).whereType<Map>())
              if (step['title'] is String)
                ListTile(title: Text(step['title'] as String), subtitle: step['short_description'] is String ? Text(step['short_description'] as String) : null),
            if ((method['guide'] as List? ?? const []).isEmpty)
              const ListTile(title: Text('No method-specific guide is available yet.')),
          ],
        ),
    ]);
  }

  Widget _requirements() {
    final sets = _targetDetails?.requirementSets ?? const <RequirementSet>[];
    if (_loadingRequirements) return const Center(child: CircularProgressIndicator());
    if (_requirementsUnavailable) {
      return Column(children: [
      const Text('Requirements could not be loaded. Please try again or check the issuing agency.'),
      TextButton(onPressed: _loadRequirements, child: const Text('Try again')),
      ]);
    }
    if (_targetDetails == null) return const SizedBox.shrink();
    if (sets.isEmpty || sets.every((set) => set.groups.isEmpty)) {
      return const Text('No general requirements are available here yet. Check the issuing agency for the latest information.');
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (final set in sets) ...[
        if (sets.length > 1) Text(set.label, style: Theme.of(context).textTheme.titleMedium),
        for (final group in set.groups)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: RoadmapCard(child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(group.displayName, style: const TextStyle(fontWeight: FontWeight.w700)),
                if (group.condition != null) Text('If applicable: ${group.condition}'),
                for (final (index, way) in group.ways.indexed) ...[
                  if (index > 0) const Padding(padding: EdgeInsets.symmetric(vertical: 6), child: Text('OR')),
                  Text(way.instruction),
                  for (final item in way.items) ...[
                    Text('• ${item.name}'),
                    if (item.submission != null) Text(item.submission!),
                    if (item.instructions != null) Text(item.instructions!),
                    if ((item.type == 'government_id' && item.governmentIdId != null) ||
                        (item.type == 'document' && item.documentId != null))
                      _ownershipQuestion(item),
                    if (item.type == 'any_valid_id') ...[
                      const Text('Check whether you already have an accepted ID. If not, you can explore options on the next screen.'),
                      TextButton.icon(onPressed: _savingAnswers ? null : _openInventory, icon: const Icon(Icons.inventory_2_outlined), label: const Text('Check IDs in Inventory')),
                    ],
                  ],
                  if (way.qualification != null) Text(way.qualification!),
                ],
              ]),
            )),
          ),
      ],
    ]);
  }

  Widget _ownershipQuestion(RequirementItem item) {
    final id = item.type == 'government_id' ? item.governmentIdId! : item.documentId!;
    final key = (item.type, id);
    final answer = _answers[key];
    final marked = _owned.any((row) => row.type == item.type && row.id == id);
    return Padding(
      padding: const EdgeInsets.only(top: 6, bottom: 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(marked ? 'Marked in Inventory. Do you have this item?' : 'Do you have this item?'),
        Wrap(spacing: 8, children: [
          ChoiceChip(label: const Text('Yes'), selected: answer == true, onSelected: (_) => setState(() => _answers[key] = true)),
          ChoiceChip(label: const Text('No'), selected: answer == false, onSelected: (_) => setState(() => _answers[key] = false)),
        ]),
      ]),
    );
  }

  Future<bool> _saveAnswers() async {
    if (_answers.isEmpty) return true;
    final ids = _owned.where((item) => item.type == 'government_id').map((item) => item.id).toSet();
    final documents = _owned.where((item) => item.type == 'document').map((item) => item.id).toSet();
    for (final entry in _answers.entries) {
      final target = entry.key.$1 == 'government_id' ? ids : documents;
      if (entry.value) { target.add(entry.key.$2); } else { target.remove(entry.key.$2); }
    }
    setState(() { _savingAnswers = true; _error = null; });
    try {
      await AuthService.instance.saveInventory(governmentIdIds: ids.toList()..sort(), documentIds: documents.toList()..sort());
      _answers.clear();
      await _load();
      return mounted && _error == null;
    } catch (error) {
      if (mounted) setState(() => _error = error is AuthException ? error.message : 'Unable to save your answers. Please try again.');
      return false;
    } finally {
      if (mounted) setState(() => _savingAnswers = false);
    }
  }

  Future<void> _openInventory() async {
    if (!await _saveAnswers() || !mounted) return;
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ManageInventoryScreen()));
    if (mounted) await _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
      _owned = [];
    });
    try {
      final data = await AuthService.instance.getInventory();
      final owned = <({String type, int id, String name})>[];
      for (final type in ['government_id', 'document']) {
        final rows =
            data[type == 'government_id' ? 'government_ids' : 'documents'];
        if (rows is! List) throw const FormatException('Invalid Inventory');
        for (final row in rows) {
          if (row is! Map ||
              row['id'] is! int ||
              row['name'] is! String ||
              row['owned'] is! bool) {
            throw const FormatException('Invalid Inventory item');
          }
          if (row['owned'] == true) {
            owned.add((
              type: type,
              id: row['id'] as int,
              name: row['name'] as String,
            ));
          }
        }
      }
      if (mounted) {
        setState(() {
          _owned = owned;
          _loading = false;
        });
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = error is AuthException
              ? error.message
              : 'Unable to load saved Inventory.';
        });
      }
    }
  }

  Future<void> _continue() async {
    if (!await _saveAnswers() || !mounted) return;
    Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) => SuggestedRoadmapScreen(
        targetIds: widget.targetIds,
        targetCatalogIds: widget.targetCatalogIds,
        targetDocumentIds: widget.targetDocumentIds,
        ownedItems: _owned.map((item) => item.name).toList(),
        existingJourneys: widget.existingJourneys,
      ),
    ),
    );
  }

  Widget _section(String title, String type) {
    final colors = Theme.of(context).colorScheme;
    final items = _owned.where((item) => item.type == type).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(
            title,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w800,
              color: colors.onSurfaceVariant,
            ),
          ),
        ),
        const SizedBox(height: 8),
        RoadmapCard(
          child: items.isEmpty
              ? Padding(
                  padding: const EdgeInsets.all(14),
                  child: Text(
                    'No saved items.',
                    style: TextStyle(
                      fontSize: 13,
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                )
              : Column(
                  children: [
                    for (final (index, item) in items.indexed) ...[
                      if (index > 0)
                        Divider(
                          height: 1,
                          color: colors.outlineVariant.withValues(alpha: .35),
                        ),
                      Padding(
                        key: ValueKey((item.type, item.id)),
                        padding: const EdgeInsets.all(12),
                        child: Row(
                          children: [
                            RoadmapRecordIcon(
                              document: type == 'document',
                              size: 36,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                item.name,
                                style: const TextStyle(
                                  fontSize: 14,
                                  height: 1.3,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 48,
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        surfaceTintColor: Colors.transparent,
        scrolledUnderElevation: 0,
      ),
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const RoadmapStepHeader(
                      step: 'STEP 2 OF 3',
                      title: 'Check your requirements',
                      subtitle: 'Check what you already have and what you still need before we build your roadmap.',
                    ),
                    const SizedBox(height: 16),
                    Text.rich(
                      TextSpan(
                        children: [
                          const TextSpan(text: 'Your roadmap will cover: '),
                          TextSpan(
                            text: widget.targetIds.join(', '),
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              color: colors.onSurface,
                            ),
                          ),
                        ],
                      ),
                      style: TextStyle(
                        fontSize: 13,
                        height: 1.4,
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 18),
                    const Text('Your answers update your Inventory when you continue. Check that each item meets the listed conditions and format.'),
                    const SizedBox(height: 12),
                    _requirements(),
                    _methods(),
                    const SizedBox(height: 16),
                    if (_loading)
                      const PageSkeleton(
                        label: 'Loading saved Inventory',
                        layout: SkeletonLayout.confirmation,
                        scrollable: false,
                        padding: EdgeInsets.symmetric(vertical: 12),
                      ),
                    if (_error != null) ...[
                      Text(_error!, textAlign: TextAlign.center),
                      TextButton(
                        onPressed: _load,
                        child: const Text('Retry Inventory'),
                      ),
                    ],
                    if (!_loading && _error == null) ...[
                      _section('Owned IDs', 'government_id'),
                      const SizedBox(height: 16),
                      _section('Owned Documents', 'document'),
                      const SizedBox(height: 16),
                    ],
                    OutlinedButton.icon(
                      onPressed: _savingAnswers ? null : _openInventory,
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(46),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      icon: const Icon(Icons.edit_outlined, size: 18),
                      label: const Text('Manage Inventory'),
                    ),
                  ],
                ),
              ),
            ),
            RoadmapBottomBar(
              action: ElevatedButton(
                onPressed: _loading || _savingAnswers || _error != null ? null : _continue,
                style: roadmapPrimaryButtonStyle(context),
                child: const Text('Continue'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

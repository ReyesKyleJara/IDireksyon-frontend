import '../../core/widgets/page_skeleton.dart';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../core/auth/auth_service.dart';
import '../../models/roadmap_plan.dart';
import '../../services/api_service.dart';
import '../ids/id_details_screen.dart';
import '../profile/manage_inventory_screen.dart';
import 'suggested_journey_view.dart';
import 'active_journey_view.dart';
import 'roadmap_widgets.dart';
import 'suggested_options_dialog.dart';

/// Fresh Inventory-backed plan, shared by suggested and active journeys.
class RoadmapPlanPanel extends StatefulWidget {
  const RoadmapPlanPanel({
    super.key,
    required this.targetIds,
    this.targetDocumentIds = const [],
    this.onPlan,
    this.guidedPresentation = false,
    this.startFresh = false,
    this.activeJourneyTitle,
    this.completedStepIdentities = const {},
  });
  final List<int> targetIds;
  final List<int> targetDocumentIds;
  final bool guidedPresentation;
  final bool startFresh;
  final String? activeJourneyTitle;
  final Set<String> completedStepIdentities;
  final ValueChanged<RoadmapPlan?>? onPlan;
  @override
  State<RoadmapPlanPanel> createState() => _RoadmapPlanPanelState();
}

class _RoadmapPlanPanelState extends State<RoadmapPlanPanel> {
  RoadmapPlan? _plan;
  String? _error;
  bool _loading = true;
  int _generation = 0;
  late final AuthService _auth = AuthService.instance;
  late int _revision;
  late int _preparationRevision;

  @override
  void initState() {
    super.initState();
    _revision = _auth.inventoryRevision;
    _preparationRevision = _auth.preparationRevision;
    _auth.addListener(_inventoryChanged);
    Future.microtask(() => _reload(startFresh: widget.startFresh));
  }

  void _inventoryChanged() {
    if (_revision == _auth.inventoryRevision &&
        _preparationRevision == _auth.preparationRevision) {
      return;
    }
    _revision = _auth.inventoryRevision;
    _preparationRevision = _auth.preparationRevision;
    // The in-flight resolution already returns the updated plan.
    if (_loading) return;
    _reload();
  }

  @override
  void didUpdateWidget(covariant RoadmapPlanPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!listEquals(oldWidget.targetIds, widget.targetIds) ||
        !listEquals(oldWidget.targetDocumentIds, widget.targetDocumentIds)) {
      Future.microtask(_reload);
    }
  }

  @override
  void dispose() {
    _auth.removeListener(_inventoryChanged);
    super.dispose();
  }

  Future<void> _reload({
    Map<String, dynamic>? resolution,
    bool startFresh = false,
  }) async {
    if (!mounted) return;
    final generation = ++_generation;
    setState(() {
      _loading = true;
      _error = null;
      _plan = null;
    });
    widget.onPlan?.call(null);
    try {
      var plan = await _auth.roadmapPlan(
        widget.targetIds,
        documentTargets: widget.targetDocumentIds,
        resolution: resolution,
        startFresh: startFresh,
      );
      if (!mounted || generation != _generation) return;
      // Older deployed APIs ignore start_fresh. Clear their saved draft choices
      // with the existing reset action before showing a new build.
      if (startFresh && plan.journeyVersion < 2) {
        final initialCount = plan.savedChoices.length;
        for (var i = 0; i < initialCount && plan.savedChoices.isNotEmpty; i++) {
          final key = plan.savedChoices.first['key'];
          if (key is! String) {
            throw const FormatException('Invalid Journey choice');
          }
          plan = await _auth.roadmapPlan(
            widget.targetIds,
            documentTargets: widget.targetDocumentIds,
            resolution: {'key': key, 'reset': true},
          );
          if (!mounted || generation != _generation) return;
        }
        if (plan.savedChoices.isNotEmpty) {
          throw const FormatException(
            'Unable to clear previous ID journey choices',
          );
        }
      }
      if (widget.guidedPresentation && plan.journeyVersion < 2) {
        await Future.wait(
          plan.steps
              .where(
                (step) =>
                    !step.isUnresolved &&
                    !step.alreadyOwned &&
                    (step.type == 'document' || step.applicationSteps.isEmpty),
              )
              .map((step) async {
                try {
                  final detail = step.type == 'document'
                      ? await ApiService.getDocument(step.id)
                      : await ApiService.getGovernmentId(step.id);
                  if (!mounted || generation != _generation) return;
                  if (step.type == 'document') {
                    step.hasRequestMethods = detail.requestMethods.isNotEmpty;
                  }
                  final paths = detail.requestPaths;
                  if (step.applicationSteps.isNotEmpty) return;
                  final chosen = plan.savedChoices
                      .where(
                        (choice) =>
                            choice['kind'] == 'path' &&
                            choice['owner_key'] == step.identity,
                      )
                      .firstOrNull;
                  final setId = chosen?['set_id'];
                  final path = setId != null
                      ? paths.where((row) => row['id'] == setId).firstOrNull
                      : (paths.length == 1 ? paths.first : null);
                  if (path == null) return;
                  step.previewApplicationSteps =
                      (path['guide'] as List? ?? const [])
                          .whereType<Map>()
                          .map((row) => Map<String, dynamic>.from(row))
                          .where(
                            (row) =>
                                row['title'] is String &&
                                (row['title'] as String).trim().isNotEmpty,
                          )
                          .toList();
                } catch (_) {
                  // Keep the roadmap visible if a catalog detail is unavailable.
                }
              }),
        );
        if (!mounted || generation != _generation) return;
      }
      setState(() {
        _plan = plan;
        _loading = false;
      });
      widget.onPlan?.call(plan);
    } catch (error) {
      if (!mounted || generation != _generation) return;
      setState(() {
        _loading = false;
        _error = error is AuthException
            ? error.message
            : (widget.guidedPresentation || widget.activeJourneyTitle != null)
            ? 'Unable to load your ID journey.'
            : 'Unable to load the prerequisite plan.';
      });
    }
  }

  Future<void> _showOptions(
    RoadmapPlanStep step, [
    int? itemId,
    bool fromCheckbox = false,
  ]) async {
    final plan = _plan;
    if (plan == null) return;
    final resolution = await showSuggestedRoadmapOptions(
      context,
      plan: plan,
      step: step,
      preparationItemId: itemId,
      fromCheckbox: fromCheckbox,
    );
    if (resolution == null || !mounted) return;
    await _reload(
      resolution: resolution['refresh_inventory'] == true ? null : resolution,
    );
  }

  void _confirmPreparation(RoadmapPlanStep step, int? itemId) =>
      _showOptions(step, itemId, true);

  Future<void> _changeChoice(Map<String, dynamic> choice) async {
    if (!await confirmChangeChoice(context) || !mounted) return;
    await _reload(resolution: {'key': choice['key'], 'reset': true});
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (_loading)
        const PageSkeleton(
          label: 'Loading ID journey',
          layout: SkeletonLayout.roadmap,
          scrollable: false,
          padding: EdgeInsets.symmetric(vertical: 12),
        ),
      if (_error != null) ...[
        Text(_error!),
        TextButton(
          onPressed: _reload,
          child: Text(
            (widget.guidedPresentation || widget.activeJourneyTitle != null)
                ? 'Try again'
                : 'Retry prerequisite check',
          ),
        ),
      ],
      if (_plan != null)
        if (widget.activeJourneyTitle != null)
          ActiveJourneyView(
            title: widget.activeJourneyTitle!,
            structured: _plan!.journeyVersion >= 2,
            savedChoices: _plan!.savedChoices,
            onChangeChoice: _changeChoice,
            steps: _plan!.steps,
            completedStepIdentities: widget.completedStepIdentities,
            onResolve: _showOptions,
            onResolveItem: _showOptions,
            onCheckItem: _confirmPreparation,
          )
        else if (widget.guidedPresentation || _plan!.journeyVersion >= 2)
          SuggestedJourneyView(
            plan: _plan!,
            onResolve: _showOptions,
            onResolveItem: _showOptions,
            onCheckItem: _confirmPreparation,
            onChangeChoice: _changeChoice,
          )
        else
          RoadmapPlanView(plan: _plan!, onResolve: _showOptions),
      if (widget.activeJourneyTitle == null)
        TextButton(
          onPressed: () async {
            await Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const ManageInventoryScreen()),
            );
            if (mounted) await _reload();
          },
          child: const Text('Manage My IDs & Docs'),
        ),
    ],
  );
}

class RoadmapPlanView extends StatelessWidget {
  const RoadmapPlanView({super.key, required this.plan, this.onResolve});
  final RoadmapPlan plan;
  final ValueChanged<RoadmapPlanStep>? onResolve;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (plan.blocked)
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 8),
          child: Text(
            'Prerequisite path blocked. Review the notices below before proceeding.',
          ),
        ),
      for (var i = 0; i < plan.steps.length; i++)
        if (plan.steps[i].isUnresolved)
          JourneyResolutionCard(
            key: ValueKey(plan.steps[i].identity),
            step: plan.steps[i],
            onOptions: onResolve == null
                ? null
                : () => onResolve!(plan.steps[i]),
          )
        else
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    plan.steps[i].isInformational
                        ? 'Informational Record'
                        : 'STEP ${i + 1} • ${plan.steps[i].type == 'document' ? 'Document' : 'Government ID'}',
                  ),
                  Text(
                    plan.steps[i].name,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (!plan.steps[i].isInformational)
                    Text(
                      plan.steps[i].selected
                          ? 'Selected target'
                          : 'Required prerequisite — obtain first',
                    ),
                  for (final issue in plan.steps[i].issues)
                    Text('Blocked: $issue'),
                  const SizedBox(height: 8),
                  if (!plan.steps[i].isInformational)
                    Text(
                      'Prerequisite Readiness: ${plan.steps[i].readiness['satisfied']} of ${plan.steps[i].readiness['total']} verified'
                      '${plan.steps[i].readiness['percentage'] == null ? ' — no automatically verifiable prerequisites' : ' — ${plan.steps[i].readiness['percentage']}%'}',
                    ),
                  if (!plan.steps[i].isInformational)
                    for (final row in plan.steps[i].prerequisites)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text(
                          '${row['name']}: ${row['status'] == 'missing' && row['resolution'] == 'reference_only' ? 'Not in My IDs & Docs — reference prerequisite. ${row['message']}' : switch (row['status']) {
                                  'satisfied' => 'Already in My IDs & Docs',
                                  'missing' => 'Missing — must come first',
                                  _ => 'Needs manual confirmation',
                                }}${row['condition'] == null ? '' : '\nApplies when: ${row['condition']}'}',
                        ),
                      ),
                  if ([
                    'government_id',
                    'document',
                  ].contains(plan.steps[i].type))
                    TextButton(
                      onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => IdDetailsScreen(
                            governmentId: plan.steps[i].id,
                            recordType: plan.steps[i].type,
                            idName: plan.steps[i].name,
                          ),
                        ),
                      ),
                      child: Text(
                        plan.steps[i].isInformational
                            ? 'View information'
                            : 'Preview Guide',
                      ),
                    ),
                ],
              ),
            ),
          ),
    ],
  );
}

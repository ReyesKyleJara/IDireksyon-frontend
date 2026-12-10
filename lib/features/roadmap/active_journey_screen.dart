import 'journey_route_art.dart';
import 'roadmap_dialog.dart';
import '../../core/widgets/app_error_dialog.dart';
import '../../core/widgets/page_header.dart';
import '../../core/theme/app_theme.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../loading/loading_screen.dart';
import 'active_journey_view.dart';
import '../../core/auth/auth_service.dart';
import '../../models/roadmap_plan.dart';
import '../shell/resident_app_shell.dart';
import 'build_roadmap_screen.dart';
import 'id_journey.dart';
import 'journey_step_screen.dart';
import 'roadmap_plan_panel.dart';
import 'roadmap_widgets.dart';
import 'suggested_options_dialog.dart';
import 'journey_tutorial.dart';

class JourneyLoadingScreen extends StatelessWidget {
  const JourneyLoadingScreen({
    super.key,
    this.journey,
    this.existingJourneys = const [],
  });
  final IdJourney? journey;
  final List<IdJourney> existingJourneys;

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: false,
    child: LoadingScreen(
      onComplete: (context) {
        final confirmedJourney = journey ?? IdJourney();
        for (final existing in existingJourneys) {
          existing.minimized = true;
        }
        Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(
            builder: (_) => ResidentAppShell(
              initialIndex: 1,
              journeys: [...existingJourneys, confirmedJourney],
              initialJourney: confirmedJourney,
            ),
          ),
          (_) => false,
        );
      },
    ),
  );
}

class ActiveJourneyScreen extends StatefulWidget {
  const ActiveJourneyScreen({
    super.key,
    this.journeys = const [],
    this.initialJourney,
    this.onJourneyChanged,
    this.offlineUpdated,
    this.onReviewSync,
    this.tutorial,
    this.onDetailVisibilityChanged,
    this.handleDetailBack = false,
  });
  final List<IdJourney> journeys;
  final IdJourney? initialJourney;
  final VoidCallback? onJourneyChanged;
  final DateTime? offlineUpdated;
  final VoidCallback? onReviewSync;
  final JourneyTutorial? tutorial;
  final ValueChanged<bool>? onDetailVisibilityChanged;
  final bool handleDetailBack;

  @override
  State<ActiveJourneyScreen> createState() => _ActiveJourneyScreenState();
}

class _ActiveJourneyScreenState extends State<ActiveJourneyScreen> {
  late bool _showList =
      widget.initialJourney == null && widget.tutorial?.active != true;
  late final List<IdJourney> _journeys = widget.journeys.isEmpty
      ? [IdJourney()]
      : widget.journeys;
  late IdJourney _openJourney =
      widget.initialJourney != null && _journeys.contains(widget.initialJourney)
      ? widget.initialJourney!
      : _journeys.lastWhere(
          (journey) => !journey.minimized,
          orElse: () => _journeys.last,
        );

  late bool _showCompleted =
      widget.initialJourney?.isCompleted ??
      _journeys.every((journey) => journey.isCompleted);

  bool _saving = false;
  String? _savingStep;
  bool _confirming = false;

  @override
  void initState() {
    super.initState();
    if (widget.onDetailVisibilityChanged != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) widget.onDetailVisibilityChanged?.call(!_showList);
      });
    }
  }

  List<IdJourney> get _inProgress =>
      _journeys.where((journey) => !journey.isCompleted).toList();

  /// Finished journeys, the most recently finished first.
  List<IdJourney> get _completed =>
      _journeys.where((journey) => journey.isCompleted).toList()..sort((a, b) {
        final first = a.completedAt, second = b.completedAt;
        return first != null && second != null
            ? second.compareTo(first)
            : (b.id ?? 0).compareTo(a.id ?? 0);
      });

  /// Shows a journey in its new tab right after its last step is finished.
  void _applySaved(IdJourney journey, IdJourney saved) {
    final wasCompleted = journey.isCompleted;
    setState(() {
      journey.applyCompletion(saved);
      if (wasCompleted != journey.isCompleted) {
        _showCompleted = journey.isCompleted;
        _openJourney = journey;
      }
    });
  }

  Future<void> _reviewInventoryItem(
    IdJourney journey,
    String identity,
    bool acquired,
  ) async {
    if (_saving || journey.id == null) return;
    setState(() => _saving = true);
    try {
      final saved = IdJourney.fromJson(
        await AuthService.instance.reviewJourneyInventory(
          journey.id!,
          identity,
          acquired: acquired,
        ),
      );
      if (!mounted) return;
      _applySaved(journey, saved);
      widget.onJourneyChanged?.call();
    } on AuthException catch (error) {
      if (mounted) showAppError(context, error.message);
    } on FormatException {
      if (mounted) {
        showAppError(
          context,
          'Unable to update this journey. Please try again.',
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _openStep(
    IdJourney journey,
    RoadmapPlanStep step, {
    int? guideId,
  }) async {
    if (_saving || journey.id == null) return;
    await openSavedJourneyStep(
      context,
      journey: journey,
      step: step,
      guideId: guideId,
      isOffline: () => widget.offlineUpdated != null,
      onSaved: (saved) {
        if (!mounted) return;
        _applySaved(journey, saved);
        widget.onJourneyChanged?.call();
      },
    );
    if (mounted &&
        widget.tutorial?.active == true &&
        widget.tutorial?.step == 1) {
      widget.tutorial!.next();
    }
  }

  Future<Set<String>> _saveGuideProgress(
    IdJourney journey,
    String identity,
    bool done,
    String? session, {
    required bool acknowledgeOrder,
  }) async {
    final auth = AuthService.instance;
    if (auth.token != session) throw StateError('Session changed');
    final result = await _saveCompletion(
      journey.id!,
      identity,
      completed: done,
      acknowledgeOrder: acknowledgeOrder,
    );
    if (!mounted || auth.token != session) throw StateError('Session changed');
    final saved = IdJourney.fromJson(result);
    _applySaved(journey, saved);
    widget.onJourneyChanged?.call();
    return saved.completedStepIdentities;
  }

  Future<Map<String, dynamic>> _saveCompletion(
    int journeyId,
    String identity, {
    required bool completed,
    bool acknowledgeOrder = false,
    bool? addToInventory,
  }) async {
    return _saveJourneyCompletion(
      journeyId,
      identity,
      completed: completed,
      isOffline: widget.offlineUpdated != null,
      acknowledgeOrder: acknowledgeOrder,
      addToInventory: addToInventory,
    );
  }

  Future<void> _toggleGuide(
    IdJourney journey,
    RoadmapPlanStep step,
    int guideId,
  ) async {
    if (_saving || _confirming || journey.id == null) {
      return;
    }
    final auth = AuthService.instance;
    final session = auth.token;
    final identity = '${step.identity}:guide:$guideId';
    final done = !journey.completedStepIdentities.contains(identity);
    final name = step.applicationSteps.firstWhere(
      (row) => row['id'] == guideId,
    )['title'];
    final waiting = done
        ? waitingOnSteps(
            step,
            journey.confirmedPlan?.steps ?? const [],
            journey.completedStepIdentities,
          )
        : <RoadmapPlanStep>[];
    _confirming = true;
    try {
      final accepted = await _ask(
        done ? 'Mark as done?' : 'Undo completion?',
        [
          done ? 'Mark “$name” as done?' : 'Reopen “$name”?',
          if (waiting.isNotEmpty)
            'Earlier tasks are still pending. Suggested first: ${waiting.map((row) => row.name).join(', ')}.',
          if (done &&
              !step.explicitMilestone &&
              step.applicationSteps.every(
                (row) =>
                    row['id'] == guideId ||
                    journey.completedStepIdentities.contains(
                      '${step.identity}:guide:${row['id']}',
                    ),
              ))
            'This is the last guide step. Confirm that you received ${step.name} so it can be added to My IDs & Docs.',
        ].join('\n\n'),
        done ? 'Mark as done' : 'Undo',
      );
      if (!accepted || !mounted || auth.token != session) return;
      setState(() => _saving = true);
      await _saveGuideProgress(
        journey,
        identity,
        done,
        session,
        acknowledgeOrder: waiting.isNotEmpty,
      );
    } on AuthException catch (error) {
      if (mounted) showAppError(context, error.message);
    } on FormatException {
      if (mounted) showAppError(context, 'Unable to read saved progress.');
    } on StateError {
      if (mounted) {
        showAppError(context, 'Your session changed. Please reload.');
      }
    } finally {
      _confirming = false;
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _complete(IdJourney journey, RoadmapPlanStep step) async {
    if (_saving || _confirming || journey.id == null) return;
    _confirming = true;
    final session = AuthService.instance.token;
    final waiting = waitingOnSteps(
      step,
      journey.confirmedPlan?.steps ?? const [],
      journey.completedStepIdentities,
    );
    final outOfOrder = waiting.isEmpty
        ? ''
        : 'The suggested order is to finish ${waiting.map((item) => item.name).join(', ')} first. If this already happened, you can still record it.\n\n';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => RoadmapDialog(
        title: Text(
          step.needsConfirmation
              ? 'Confirm ${step.name}?'
              : 'Complete ${step.name}?',
        ),
        content: Text(
          step.needsConfirmation
              ? '$outOfOrder${step.message} This is saved to this ID Journey only. It does not change My IDs & Docs or checklist, and it is not an official verification.'
              : step.isManualPreparation
              ? '${outOfOrder}Mark ${step.name} as prepared? This updates your journey progress.'
              : '${outOfOrder}Confirm that you received ${step.name}?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Mark as Completed'),
          ),
        ],
      ),
    );
    if (confirmed != true ||
        !mounted ||
        _saving ||
        AuthService.instance.token != session) {
      _confirming = false;
      return;
    }
    bool? addToInventory;
    if (step.type == 'government_id' || step.type == 'document') {
      addToInventory = await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (dialogContext) => PopScope(
          canPop: false,
          child: RoadmapDialog(
            title: const Text('Add to My IDs & Docs?'),
            content: Text(
              'Save ${step.name} in My IDs & Docs? Your Journey can be completed either way. If offline, the item will be added after syncing.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('Not now'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(dialogContext, true),
                child: const Text('Add'),
              ),
            ],
          ),
        ),
      );
    }
    _confirming = false;
    if (!mounted || AuthService.instance.token != session) return;
    setState(() {
      _saving = true;
      _savingStep = step.identity;
    });
    try {
      final result = await _saveCompletion(
        journey.id!,
        step.identity,
        completed: true,
        acknowledgeOrder: waiting.isNotEmpty,
        addToInventory: addToInventory,
      );
      final saved = IdJourney.fromJson(result);
      if (!mounted) return;
      _applySaved(journey, saved);
      if (journey.isCompleted) {
        _returnToJourneyList(showCompleted: true);
      }
      widget.onJourneyChanged?.call();
    } on AuthException catch (error) {
      if (mounted) {
        showAppError(context, error.message);
      }
    } on FormatException {
      if (mounted) {
        showAppError(
          context,
          'Unable to read saved progress. Please reload your journeys.',
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _saving = false;
          _savingStep = null;
        });
      }
    }
  }

  Future<void> _resolve(
    IdJourney journey,
    RoadmapPlanStep requested, [
    int? itemId,
    bool fromCheckbox = false,
  ]) async {
    if (_saving || _confirming || journey.id == null) return;
    if (widget.offlineUpdated != null && fromCheckbox) {
      await _prepareLocally(journey, requested, itemId);
      return;
    }
    _confirming = true;
    final auth = AuthService.instance;
    final session = auth.token;
    try {
      // Review the current account-owned choice, including legacy snapshots
      // and choices that another device may already have resolved.
      late List<Map<String, dynamic>> rows;
      try {
        rows = await auth.getJourneys();
      } on AuthException catch (error) {
        if (!error.connectionFailure || !fromCheckbox) rethrow;
        _confirming = false;
        await _prepareLocally(journey, requested, itemId);
        return;
      }
      final row = rows.where((item) => item['id'] == journey.id).firstOrNull;
      if (row == null) {
        throw const AuthException('Please reload your journeys.');
      }
      if (!mounted || auth.token != session) return;
      setState(() => journey.applyCompletion(IdJourney.fromJson(row)));
      final plan = journey.confirmedPlan;
      final step = plan?.steps
          .expand((item) => [item, ...item.confirmedPreparation])
          .where((item) => item.identity == requested.identity)
          .firstOrNull;
      if (step == null || step.isManualPreparation || plan == null) return;
      if (!mounted || auth.token != session) return;
      final resolution = await showSuggestedRoadmapOptions(
        context,
        plan: plan,
        step: step,
        preparationItemId: itemId,
        fromCheckbox: fromCheckbox,
      );
      if (resolution == null || !mounted || auth.token != session) return;
      setState(() {
        _saving = true;
        _savingStep = step.identity;
      });
      final saved = IdJourney.fromJson(
        resolution['refresh_inventory'] == true
            ? await auth.refreshJourney(journey.id!)
            : await auth.resolveJourneyStep(journey.id!, resolution),
      );
      if (!mounted || auth.token != session) return;
      _applySaved(journey, saved);
      widget.onJourneyChanged?.call();
    } on AuthException catch (error) {
      if (mounted) {
        showAppError(context, error.message);
      }
    } on FormatException {
      if (mounted) {
        showAppError(
          context,
          'Unable to read the updated journey. Please reload your journeys.',
        );
      }
    } finally {
      _confirming = false;
      if (mounted) {
        setState(() {
          _saving = false;
          _savingStep = null;
        });
      }
    }
  }

  Future<void> _prepareLocally(
    IdJourney journey,
    RoadmapPlanStep step,
    int? itemId,
  ) async {
    final auth = AuthService.instance;
    final session = auth.token;
    final way =
        step.acceptedWays
            .where((way) => way['way_id'] == step.selectedWayId)
            .firstOrNull ??
        (step.acceptedWays.length == 1 ? step.acceptedWays.single : null);
    final items = step.preparationItems;
    final item = itemId == null
        ? (items.length == 1 ? items.single : null)
        : items.where((item) => item['item_id'] == itemId).firstOrNull;
    if (way == null ||
        item == null ||
        step.conditionNeedsReview ||
        way['qualification_label'] != null ||
        item['requires_validity_confirmation'] == true ||
        item['can_confirm'] != true) {
      showAppError(
        context,
        'Connect to review the required choices or qualifications first.',
      );
      return;
    }
    final prepared = item['confirmed'] == true;
    _confirming = true;
    try {
      final accepted = await _ask(
        prepared ? 'Undo preparation?' : 'Mark as prepared?',
        prepared
            ? 'Mark ${item['name']} as pending again?'
            : 'Confirm you have ${item['name']} ready${item['submission_label'] == null ? '' : ' (${item['submission_label']})'}.',
        prepared ? 'Undo' : 'Mark as prepared',
      );
      if (!accepted || !mounted || auth.token != session) return;
      setState(() => _saving = true);
      final saved = await auth.prepareJourneyLocally(journey.id!, {
        'key': step.resolutionKey,
        'way_id': way['way_id'],
        'item_id': item['item_id'],
        if (prepared) 'unconfirm': true,
        if (!prepared && item['requestable_copy'] == true)
          'has_required_copy': true,
      });
      if (!mounted || auth.token != session) return;
      _applySaved(journey, IdJourney.fromJson(saved));
      widget.onJourneyChanged?.call();
    } catch (_) {
      if (mounted) {
        showAppError(
          context,
          'Could not save this preparation. Connect and review the requirement.',
        );
      }
    } finally {
      _confirming = false;
      if (mounted) setState(() => _saving = false);
    }
  }

  /// Saves one resident action and keeps earlier state if it fails.
  Future<void> _save(
    IdJourney journey,
    Future<Map<String, dynamic>> Function() request,
  ) async {
    if (_saving || _confirming) return;
    setState(() => _saving = true);
    try {
      final saved = IdJourney.fromJson(await request());
      if (!mounted) return;
      _applySaved(journey, saved);
      widget.onJourneyChanged?.call();
    } on AuthException catch (error) {
      if (mounted) {
        showAppError(context, error.message);
      }
    } on FormatException {
      if (mounted) {
        showAppError(
          context,
          'Unable to read your ID Journey. Please reload it.',
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<bool> _ask(String title, String message, String action) =>
      _askJourney(context, title, message, action);

  Future<void> _undo(IdJourney journey, RoadmapPlanStep step) async {
    if (!await _ask(
          'Undo ${step.name}?',
          'This step will be marked as not completed. Your My IDs & Docs and checklist will not change.',
          'Undo',
        ) ||
        !mounted) {
      return;
    }
    await _save(
      journey,
      () => _saveCompletion(journey.id!, step.identity, completed: false),
    );
  }

  Future<void> _changeChoice(
    IdJourney journey,
    Map<String, dynamic> choice,
  ) async {
    if (!await confirmChangeChoice(context) || !mounted) return;
    await _save(
      journey,
      () => AuthService.instance.resolveJourneyStep(journey.id!, {
        'key': choice['key'],
        'reset': true,
      }),
    );
  }

  Future<void> _remove(IdJourney journey) async {
    if (_saving || _confirming) return;
    if (!await _ask(
          'Remove this ID Journey?',
          'This permanently removes ${journey.title}, its progress and its saved choices. Your My IDs & Docs and application checklists stay the same.',
          'Remove',
        ) ||
        !mounted) {
      return;
    }
    setState(() => _saving = true);
    try {
      await AuthService.instance.removeJourney(journey.id!);
      if (!mounted) return;
      setState(() => _journeys.remove(journey));
      _returnToJourneyList();
      widget.onJourneyChanged?.call();
    } on AuthException catch (error) {
      if (mounted) {
        showAppError(context, error.message);
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _open(IdJourney journey) {
    setState(() {
      _openJourney = journey;
      _showList = false;
      for (final item in _journeys) {
        item.minimized = item != journey;
      }
    });
    widget.onDetailVisibilityChanged?.call(true);
  }

  void _returnToJourneyList({bool? showCompleted}) {
    setState(() {
      _showList = true;
      if (showCompleted != null) _showCompleted = showCompleted;
    });
    widget.onDetailVisibilityChanged?.call(false);
  }

  Widget _journeyList(List<IdJourney> inProgress, List<IdJourney> completed) {
    final shown = _showCompleted ? completed : inProgress;
    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(
          AppTheme.pageGutter,
          AppTheme.pageTop,
          AppTheme.pageGutter,
          AppTheme.sectionGap,
        ),
        children: [
          const PageHeader('My Journey'),
          const SizedBox(height: AppTheme.sectionGap),
          if (_journeys.any((journey) => journey.pendingSync) &&
              widget.onReviewSync != null) ...[
            TextButton(
              onPressed: widget.onReviewSync,
              child: const Text('Review sync issue'),
            ),
            const SizedBox(height: 12),
          ],
          if (widget.offlineUpdated == null) ...[
            _AddJourneyBanner(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) =>
                      BuildRoadmapScreen(existingJourneys: _journeys),
                ),
              ),
            ),
            const SizedBox(height: 16),
          ],
          JourneyStatusTabs(
            showCompleted: _showCompleted,
            inProgress: inProgress.length,
            completed: completed.length,
            onChanged: (value) => setState(() => _showCompleted = value),
          ),
          Padding(
            padding: const EdgeInsets.only(top: AppTheme.sectionGap),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (shown.isEmpty)
                  JourneyLogEmpty(
                    title: _showCompleted
                        ? 'No completed journeys yet'
                        : 'No journeys in progress',
                    message: _showCompleted
                        ? 'Journeys you finish will be saved here.'
                        : 'Start a new journey whenever you need another ID or document.',
                  ),
                for (final journey in shown) ...[
                  if (_showCompleted && journey.completedDateLabel != null) ...[
                    Text('Completed ${journey.completedDateLabel}'),
                    const SizedBox(height: 8),
                  ],
                  ActiveJourneyView(
                    key: ObjectKey(journey),
                    heroLayout: true,
                    expanded: false,
                    title: journey.title,
                    steps: journey.confirmedPlan?.steps ?? const [],
                    fallbackTitles: journey.targetIds,
                    completedSteps: journey.completedSteps,
                    totalSteps: journey.totalSteps,
                    onOpen: () => _open(journey),
                  ),
                  const SizedBox(height: 14),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final inProgress = _inProgress;
    final completed = _completed;
    if (_showList) return _journeyList(inProgress, completed);
    final shown = _showCompleted ? completed : inProgress;
    // The log opens collapsed; In Progress always has one journey open.
    final open = shown.contains(_openJourney)
        ? _openJourney
        : _showCompleted
        ? null
        : inProgress.lastOrNull;
    final ordered = open == null ? <IdJourney>[] : [open];
    final tutorial = widget.tutorial;
    final completedOnly = inProgress.isEmpty;
    final hasGuide =
        open?.id != null &&
        (open?.confirmedPlan?.steps.any(
              (step) =>
                  !step.isUnresolved &&
                  (step.hasJourneyContent || step.applicationSteps.isNotEmpty),
            ) ??
            false);
    final hasOptions = open?.id != null && widget.offlineUpdated == null;
    String tutorialMessage() {
      if (completedOnly) {
        return tutorial!.step == 0
            ? 'Your completed journeys are listed here. Open one to review what you finished.'
            : 'To plan another ID, switch to In Progress and use Add another journey.';
      }
      switch (tutorial!.step) {
        case 0:
          return 'This card shows your goal and journey progress: completed steps out of the total. Tap Got it to continue.';
        case 1:
          return hasGuide
              ? 'Open an application or guide step to see its instructions, then return here.'
              : 'No step guide is available to open here right now. You can review available details when they become available.';
        case 2:
          return 'The journey marks completed, current, and upcoming steps so you can see what to prepare next.';
        case 3:
          return widget.offlineUpdated != null
              ? 'When you are online, reopen your journey to load the latest requirements.'
              : 'Tap the journey options to see how you can remove this journey. You can dismiss the menu without making changes.';
        default:
          return 'When you actually receive an ID or document, use the received action to update your journey and My IDs & Docs. You do not need to mark it received for this tutorial.';
      }
    }

    final detail = AnnotatedRegion<SystemUiOverlayStyle>(
      value: AppTheme.statusBarFor(Theme.of(context).brightness).copyWith(
        statusBarIconBrightness: Brightness.light,
        statusBarBrightness: Brightness.dark,
      ),
      child: Stack(
        children: [
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: MediaQuery.paddingOf(context).top,
            child: const ColoredBox(color: Color(0xFF1D4F86)),
          ),
          SafeArea(
            child: ListView(
              padding: EdgeInsets.zero,
              children: [
                Container(
                  color: const Color(0xFF1D4F86),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      PageBackButton(
                        tooltip: 'All journeys',
                        onPressed: _returnToJourneyList,
                        color: Colors.white,
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(
                          AppTheme.pageGutter,
                          8,
                          AppTheme.pageGutter,
                          16,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'My Journey',
                              style: Theme.of(context).textTheme.headlineSmall
                                  ?.copyWith(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w700,
                                  ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Track your progress toward your ID.',
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(color: Colors.white70),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                Stack(
                  children: [
                    Positioned(
                      top: 0,
                      left: 0,
                      right: 0,
                      height: 60,
                      child: Container(
                        decoration: const BoxDecoration(
                          color: Color(0xFF1D4F86),
                          borderRadius: BorderRadius.vertical(
                            bottom: Radius.circular(18),
                          ),
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(
                        AppTheme.pageGutter,
                        0,
                        AppTheme.pageGutter,
                        24,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (tutorial?.active == true) ...[
                            JourneyTutorialBanner(
                              tutorial: tutorial!,
                              message: tutorialMessage(),
                              onGotIt: completedOnly
                                  ? (tutorial.step == 0
                                        ? tutorial.next
                                        : tutorial.finish)
                                  : tutorial.step == 1 && hasGuide
                                  ? null
                                  : tutorial.step == 3 && hasOptions
                                  ? null
                                  : tutorial.step >= 4
                                  ? tutorial.finish
                                  : tutorial.next,
                            ),
                            const SizedBox(height: 12),
                          ],
                          if (shown.isEmpty) ...[
                            JourneyLogEmpty(
                              title: _showCompleted
                                  ? 'No completed journeys yet'
                                  : 'No journeys in progress',
                              message: _showCompleted
                                  ? 'Journeys you finish will be saved here.'
                                  : 'Start a new journey whenever you need another ID or document.',
                            ),
                            const SizedBox(height: 18),
                          ],
                          for (final journey in ordered) ...[
                            if (journey.pendingSync &&
                                widget.onReviewSync != null)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 12),
                                child: TextButton(
                                  onPressed: widget.onReviewSync,
                                  child: const Text('Review sync issue'),
                                ),
                              ),
                            if (widget.offlineUpdated == null)
                              for (final identity
                                  in journey.inventoryReviewPending)
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 12),
                                  child: Card(
                                    child: Padding(
                                      padding: const EdgeInsets.all(16),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            'Have you received ${journey.confirmedPlan?.steps.where((step) => step.identity == identity).firstOrNull?.name ?? 'this ID or document'}?',
                                            style: Theme.of(context)
                                                .textTheme
                                                .titleSmall,
                                          ),
                                          const SizedBox(height: 6),
                                          const Text(
                                            'Confirm to add it to My IDs & Docs. If not yet, you can continue this journey later.',
                                          ),
                                          const SizedBox(height: 8),
                                          Wrap(
                                            spacing: 8,
                                            children: [
                                              FilledButton(
                                                onPressed: _saving
                                                    ? null
                                                    : () =>
                                                          _reviewInventoryItem(
                                                            journey,
                                                            identity,
                                                            true,
                                                          ),
                                                child: const Text(
                                                  'Yes, add to My IDs & Docs',
                                                ),
                                              ),
                                              TextButton(
                                                onPressed: _saving
                                                    ? null
                                                    : () =>
                                                          _reviewInventoryItem(
                                                            journey,
                                                            identity,
                                                            false,
                                                          ),
                                                child: const Text('Not yet'),
                                              ),
                                            ],
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                            if (_showCompleted &&
                                journey.completedDateLabel != null)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 6),
                                child: Text(
                                  'Completed ${journey.completedDateLabel}',
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                    color: Theme.of(context)
                                        .colorScheme
                                        .onSurfaceVariant,
                                  ),
                                ),
                              ),
                            if (journey.confirmedPlan != null ||
                                (journey.targetCatalogIds.isEmpty &&
                                    journey.targetDocumentIds.isEmpty))
                              ActiveJourneyView(
                                key: ObjectKey(journey),
                                heroLayout: true,
                                onOptionsOpened:
                                    journey == open &&
                                        tutorial?.active == true &&
                                        tutorial?.step == 3
                                    ? tutorial!.next
                                    : null,
                                structured:
                                    (journey.confirmedPlan?.journeyVersion ??
                                        0) >=
                                    2,
                                completedSteps: journey.completedSteps,
                                totalSteps: journey.totalSteps,
                                title: journey.title,
                                steps: journey.confirmedPlan?.steps ?? const [],
                                fallbackTitles: journey.targetIds,
                                completedStepIdentities:
                                    journey.completedStepIdentities,
                                expanded: journey == open,
                                onOpen: () => _open(journey),
                                onOpenStep: journey.id == null
                                    ? null
                                    : (step) => _openStep(journey, step),
                                onOpenGuide: journey.id == null
                                    ? null
                                    : (step, id) =>
                                          _openStep(journey, step, guideId: id),
                                onResolve:
                                    journey.id == null ||
                                        widget.offlineUpdated != null
                                    ? null
                                    : (step) => _resolve(journey, step),
                                onResolveItem:
                                    journey.id == null ||
                                        widget.offlineUpdated != null
                                    ? null
                                    : (step, itemId) =>
                                          _resolve(journey, step, itemId),
                                onCheckItem: journey.id == null
                                    ? null
                                    : (step, itemId) =>
                                          _resolve(journey, step, itemId, true),
                                onToggleGuide: journey.id == null
                                    ? null
                                    : (step, id) =>
                                          _toggleGuide(journey, step, id),
                                saving: _saving,
                                savingStep: _savingStep,
                                onComplete: journey.id == null
                                    ? null
                                    : (step) => _complete(journey, step),
                                onUndo: journey.id == null
                                    ? null
                                    : (step) => _undo(journey, step),
                                savedChoices:
                                    journey.confirmedPlan?.savedChoices ??
                                    const [],
                                onChangeChoice:
                                    journey.id == null ||
                                        widget.offlineUpdated != null
                                    ? null
                                    : (choice) =>
                                          _changeChoice(journey, choice),
                                onRemove:
                                    journey.id == null ||
                                        widget.offlineUpdated != null
                                    ? null
                                    : () => _remove(journey),
                              )
                            else if (journey == open)
                              RoadmapPlanPanel(
                                key: ObjectKey(journey),
                                targetIds: journey.targetCatalogIds,
                                targetDocumentIds: journey.targetDocumentIds,
                                activeJourneyTitle: journey.title,
                                completedStepIdentities:
                                    journey.completedStepIdentities,
                              )
                            else
                              TextButton.icon(
                                onPressed: () => _open(journey),
                                icon: const Icon(
                                  Icons.alt_route_rounded,
                                  size: 18,
                                ),
                                label: Text(journey.title),
                              ),
                            const SizedBox(height: 18),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
    return widget.handleDetailBack
        ? PopScope<void>(
            canPop: false,
            onPopInvokedWithResult: (didPop, _) {
              if (!didPop) _returnToJourneyList();
            },
            child: detail,
          )
        : detail;
  }
}

class _AddJourneyBanner extends StatelessWidget {
  const _AddJourneyBanner({required this.onPressed});
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => RoadmapGradientCard(
    child: LayoutBuilder(
      builder: (context, constraints) {
        final showArt =
            constraints.maxWidth >= 340 &&
            MediaQuery.textScalerOf(context).scale(1) < 1.3;
        return Stack(
          children: [
            if (showArt)
              const Positioned(
                right: 20,
                top: 0,
                bottom: 0,
                child: ExcludeSemantics(child: JourneyRouteArt()),
              ),
            Padding(
              padding: EdgeInsets.fromLTRB(20, 24, showArt ? 126 : 20, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Start another journey',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 25,
                      fontWeight: FontWeight.w800,
                      height: 1.15,
                      letterSpacing: -.5,
                    ),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Create a plan for another ID or document.',
                    style: TextStyle(
                      color: Color(0xFFD5E7FA),
                      fontSize: 13,
                      height: 1.5,
                    ),
                  ),
                  const SizedBox(height: 20),
                  FilledButton(
                    onPressed: onPressed,
                    style: FilledButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: AppTheme.primaryBlue,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 12,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Flexible(
                          child: Text(
                            'Add another journey',
                            style: TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                        SizedBox(width: 10),
                        Icon(Icons.arrow_forward_rounded, size: 17),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    ),
  );
}

/// Opens the same saved step from the Journey timeline or a reminder.
Future<void> openSavedJourneyStep(
  BuildContext context, {
  required IdJourney journey,
  required RoadmapPlanStep step,
  required int? guideId,
  required bool Function() isOffline,
  required ValueChanged<IdJourney> onSaved,
}) async {
  final auth = AuthService.instance;
  final session = auth.token;
  await Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) => JourneyStepScreen(
        step: step,
        journeyId: journey.id,
        guideId: guideId,
        completedIdentities: journey.completedStepIdentities,
        onSave: (identity, completed) async {
          if (!context.mounted || auth.token != session) {
            throw StateError('Session changed');
          }
          final waiting = waitingOnSteps(
            step,
            journey.confirmedPlan?.steps ?? const [],
            journey.completedStepIdentities,
          );
          if (completed && waiting.isNotEmpty) {
            final accepted = await _askJourney(
              context,
              'Earlier steps are unfinished',
              'Suggested first: ${waiting.map((row) => row.name).join(', ')}. Record what you have already completed?',
              'Record completion',
            );
            if (!accepted) return journey.completedStepIdentities;
          }
          if (!context.mounted || auth.token != session) {
            throw StateError('Session changed');
          }
          final result = await _saveJourneyCompletion(
            journey.id!,
            identity,
            completed: completed,
            isOffline: isOffline(),
            acknowledgeOrder: waiting.isNotEmpty,
          );
          if (!context.mounted || auth.token != session) {
            throw StateError('Session changed');
          }
          final saved = IdJourney.fromJson(result);
          onSaved(saved);
          return saved.completedStepIdentities;
        },
      ),
    ),
  );
}

Future<Map<String, dynamic>> _saveJourneyCompletion(
  int journeyId,
  String identity, {
  required bool completed,
  required bool isOffline,
  bool acknowledgeOrder = false,
  bool? addToInventory,
}) async {
  final auth = AuthService.instance;
  if (!isOffline && !await auth.hasPendingJourneyChanges()) {
    try {
      return completed
          ? await auth.completeJourneyStep(
              journeyId,
              identity,
              acknowledgeOrder: acknowledgeOrder,
              addToInventory: addToInventory,
            )
          : await auth.undoJourneyStep(journeyId, identity);
    } on AuthException catch (error) {
      if (!error.connectionFailure) rethrow;
    }
  }
  return auth.completeJourneyLocally(
    journeyId,
    identity,
    completed: completed,
    acknowledgeOrder: acknowledgeOrder,
    addToInventory: addToInventory,
  );
}

Future<bool> _askJourney(
  BuildContext context,
  String title,
  String message,
  String action,
) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => RoadmapDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(action),
          ),
        ],
      ),
    ) ==
    true;

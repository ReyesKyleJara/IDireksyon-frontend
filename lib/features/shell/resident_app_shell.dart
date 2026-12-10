import '../../core/widgets/app_error_dialog.dart';
import '../../core/widgets/page_skeleton.dart';
import '../../core/widgets/page_header.dart';

import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/app_motion.dart';
import '../../core/widgets/journey_flag_icon.dart';
import '../../core/auth/auth_service.dart';

import '../home/home_screen.dart';
import '../home/home_tutorial.dart';
import '../roadmap/roadmap_screen.dart';
import '../roadmap/active_journey_screen.dart';
import '../roadmap/id_journey.dart';
import '../roadmap/journey_tutorial.dart';
import '../ids/ids_screen.dart';
import '../profile/profile_screen.dart';
import '../../services/offline_store.dart';
import '../../services/api_service.dart';
import '../../services/journey_reminder_service.dart';
import '../../services/journey_notifications.dart';
import '../tutorial/diro_tour.dart';
import '../tutorial/tutorial_spotlight.dart';
import '../tutorial/tutorial_card.dart';

class ResidentAppShell extends StatefulWidget {
  const ResidentAppShell({
    super.key,
    this.initialIndex = 0,
    this.journeyConfirmed = false,
    this.journeys = const [],
    this.initialJourney,
  });

  final int initialIndex;
  final bool journeyConfirmed;
  final List<IdJourney> journeys;
  final IdJourney? initialJourney;

  @override
  State<ResidentAppShell> createState() => _ResidentAppShellState();
}

class _ResidentAppShellState extends State<ResidentAppShell>
    with WidgetsBindingObserver {
  late int _currentIndex = widget.initialIndex;

  late final List<IdJourney> _journeys = widget.journeys.isNotEmpty
      ? List.of(widget.journeys)
      : widget.journeyConfirmed
      ? [IdJourney()]
      : [];

  late final AuthService _auth = AuthService.instance;
  String? _session;
  late int _preparationRevision;
  late IdJourney? _selectedJourney = widget.initialJourney;
  late bool _journeyDetailOpen = widget.initialJourney != null;
  bool _loading = false;
  String? _loadError;
  DateTime? _offlineUpdated;
  bool _syncConflict = false;
  int _generation = 0;
  final List<int> _tabRefreshVersions = List.filled(4, 0);
  final _tabScrollControllers = List.generate(4, (_) => ScrollController());
  Timer? _offlineRetry;
  bool _foreground = true;
  HomeTutorial? _tutorial;
  JourneyTutorial? _journeyTutorial;
  final _diroTour = DiroTour();
  final _offeredTutorials = <int>{};
  bool _offeringTutorial = false;
  bool _promptScheduled = false;
  bool _openingReminder = false;

  @override
  void initState() {
    super.initState();
    _session = _auth.token;
    _preparationRevision = _auth.preparationRevision;
    _auth.addListener(_sessionChanged);
    _diroTour.addListener(_diroChanged);
    _initTutorial();
    WidgetsBinding.instance.addObserver(this);
    JourneyReminderService.instance.openedReminder.addListener(
      _notificationTapped,
    );
    _syncDirectory();
    _offlineRetry = Timer.periodic(const Duration(minutes: 5), (_) {
      if (!_foreground) return;
      _syncDirectory();
      if (_offlineUpdated != null && !_loading && _session != null) {
        unawaited(_restore());
      }
    });
    if (_session != null) {
      _notificationTapped();
      unawaited(_syncPhoneReminders());
      _restore(refreshRequirements: _currentIndex == 1);
    }
  }

  Future<void> _syncPhoneReminders() async {
    final session = _auth.token;
    if (session == null ||
        _auth.offlineAccount == null ||
        !JourneyReminderService.instance.supported) {
      return;
    }
    unawaited(
      JourneyReminderService.instance.initialize().catchError((Object _) {}),
    );
    try {
      final reminders = await _auth.journeyReminders();
      if (!mounted || _auth.token != session) return;
      await JourneyReminderService.instance.reconcile(
        reminders,
        isCurrent: () => mounted && _auth.token == session,
      );
    } on Object {
      // Keep existing phone reminders when the account cannot be reached.
    }
  }

  void _notificationTapped() {
    final alert = JourneyReminderService.instance.openedReminder;
    if (alert.value == null || _openingReminder) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final reminderId = alert.value;
      if (!mounted ||
          reminderId == null ||
          _openingReminder ||
          _auth.offlineAccount == null) {
        return;
      }
      alert.value = null;
      unawaited(_openReminder(reminderId: reminderId));
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  // Notification payloads identify an alert. Its destination must come from
  // the currently signed-in account's saved data.
  Future<void> _openReminder({String? entryKey, int? reminderId}) async {
    final account = _auth.offlineAccount;
    final session = _auth.token;
    if (account == null || _openingReminder) return;
    _openingReminder = true;
    bool isCurrent() =>
        mounted && _auth.token == session && _auth.offlineAccount == account;

    Future<MapEntry<String, dynamic>?> lookup() async {
      final entries = await JourneyNotifications.reminders(account);
      if (entryKey != null) {
        final value = entries[entryKey];
        return value == null ? null : MapEntry(entryKey, value);
      }
      final matches =
          entries.entries
              .where(
                (entry) =>
                    entry.value['id'] == reminderId &&
                    entry.value['notified'] == true,
              )
              .toList()
            ..sort(
              (a, b) => (b.value['remind_at'] as String).compareTo(
                a.value['remind_at'] as String,
              ),
            );
      return matches.firstOrNull;
    }

    try {
      var entry = await lookup();
      if (!isCurrent()) return;
      if (entry?.value['journey_id'] == null ||
          entry?.value['step_identity'] == null) {
        await _auth.journeyReminders();
        if (!isCurrent()) return;
        entry = await lookup();
      }
      if (!mounted || !isCurrent()) return;
      final journeyId = entry?.value['journey_id'];
      final identity = entry?.value['step_identity'];
      if (journeyId is! int || identity is! String) {
        showAppError(
          context,
          'The Journey step for this reminder is no longer available.',
        );
        return;
      }
      var journey = _journeys.where((row) => row.id == journeyId).firstOrNull;
      if (journey == null) {
        await _restore();
        if (!mounted || !isCurrent()) return;
        journey = _journeys.where((row) => row.id == journeyId).firstOrNull;
      }
      if (journey != null) {
        for (final step in journey.confirmedPlan?.steps ?? const []) {
          final prefix = '${step.identity}:guide:';
          if (!identity.startsWith(prefix)) continue;
          final guideId = int.tryParse(identity.substring(prefix.length));
          final savedGuide = (step.journeyPath['guide'] as List? ?? const [])
              .whereType<Map>()
              .toList();
          final guide = savedGuide.isEmpty ? step.applicationSteps : savedGuide;
          if (guideId == null || !guide.any((row) => row['id'] == guideId)) {
            continue;
          }
          if (reminderId != null && entry != null) {
            unawaited(
              JourneyNotifications.markRemindersRead(
                account,
                entryKey: entry.key,
              ).catchError((Object _) {}),
            );
          }
          final target = journey;
          await openSavedJourneyStep(
            context,
            journey: target,
            step: step,
            guideId: guideId,
            isOffline: () => _offlineUpdated != null,
            onSaved: (saved) {
              if (!isCurrent()) return;
              setState(() => target.applyCompletion(saved));
              unawaited(_restore());
            },
          );
          return;
        }
      }
      if (mounted) {
        showAppError(
          context,
          'The Journey step for this reminder is no longer available.',
        );
      }
    } on Object {
      if (mounted && isCurrent()) {
        showAppError(
          context,
          'Could not open this Journey step. Please try again.',
        );
      }
    } finally {
      _openingReminder = false;
      if (mounted) _notificationTapped();
    }
  }

  @override
  void dispose() {
    for (final controller in _tabScrollControllers) {
      controller.dispose();
    }
    JourneyReminderService.instance.openedReminder.removeListener(
      _notificationTapped,
    );
    _diroTour.removeListener(_diroChanged);
    _diroTour.dispose();
    _auth.removeListener(_sessionChanged);
    _tutorial?.removeListener(_tutorialChanged);
    _tutorial?.dispose();
    _journeyTutorial?.removeListener(_journeyTutorialChanged);
    _journeyTutorial?.dispose();
    WidgetsBinding.instance.removeObserver(this);
    _offlineRetry?.cancel();
    super.dispose();
  }

  void _sessionChanged() {
    if (_session == _auth.token) {
      if (_tutorial?.account != _auth.offlineAccount) _initTutorial();
      if (_preparationRevision != _auth.preparationRevision) {
        _preparationRevision = _auth.preparationRevision;
        if (_session != null) unawaited(_restore());
      }
      return;
    }
    _session = _auth.token;
    _preparationRevision = _auth.preparationRevision;
    _initTutorial();
    _generation++;
    setState(() {
      _journeys.clear();
      _selectedJourney = null;
      _journeyDetailOpen = false;
      _loadError = null;
      _offlineUpdated = null;
      _loading = false;
    });
    if (_session != null) {
      _notificationTapped();
      unawaited(_syncPhoneReminders());
      _restore(refreshRequirements: _currentIndex == 1);
    }
  }

  void _tutorialChanged() {
    if (mounted) {
      setState(() {
        if (_tutorial?.active == true) _currentIndex = 0;
      });
    }
  }

  void _initTutorial() {
    _diroTour.skip();
    _offeredTutorials.clear();
    _tutorial?.removeListener(_tutorialChanged);
    _tutorial?.dispose();
    _journeyTutorial?.removeListener(_journeyTutorialChanged);
    _journeyTutorial?.dispose();
    final account = _auth.offlineAccount;
    _tutorial = account == null
        ? null
        : (HomeTutorial(account)..addListener(_tutorialChanged));
    _journeyTutorial = account == null
        ? null
        : (JourneyTutorial(account)..addListener(_journeyTutorialChanged));
  }

  void _journeyTutorialChanged() {
    if (mounted) setState(() {});
  }

  void _diroChanged() {
    if (mounted) setState(() {});
  }

  void _restartJourneyTutorial() {
    _restartPageTutorial(1);
  }

  void _restartTutorial() {
    _restartPageTutorial(0);
  }

  void _restartPageTutorial(int index) {
    setState(() => _currentIndex = index);
    unawaited(_offerTutorial(index, force: true));
  }

  Future<void> _offerTutorial(int index, {bool force = false}) async {
    final account = _auth.offlineAccount;
    if (account == null ||
        (!force && !_auth.isRegistrationSession) ||
        _offeringTutorial ||
        _tutorial?.active == true ||
        _diroTour.active ||
        (!force && _offeredTutorials.contains(index))) {
      return;
    }
    _offeringTutorial = true;
    try {
      const pages = ['Home', 'Journey', 'Directory', 'Profile'];
      final key =
          'idireksyon.tutorial_prompt.v1.${pages[index].toLowerCase()}.$account';
      final prefs = await SharedPreferences.getInstance();
      if (!mounted ||
          account != _auth.offlineAccount ||
          (!force && !_auth.isRegistrationSession) ||
          index != _currentIndex) {
        return;
      }
      if (!force && prefs.getBool(key) == true) {
        _offeredTutorials.add(index);
        return;
      }
      if (ModalRoute.of(context)?.isCurrent != true) return;
      final accepted = await showDialog<bool>(
        context: context,
        builder: (context) {
          final theme = Theme.of(context);
          final colors = theme.colorScheme;
          return AlertDialog(
            backgroundColor: colors.surface,
            surfaceTintColor: Colors.transparent,
            elevation: 10,
            shadowColor: colors.shadow.withValues(alpha: .3),
            shape: AppTheme.cardShape(colors),
            titleTextStyle: theme.textTheme.headlineSmall?.copyWith(
              color: colors.onSurface,
            ),
            contentTextStyle: theme.textTheme.bodyMedium?.copyWith(
              color: colors.onSurface,
            ),
            title: Row(
              children: [
                Image.asset(
                  'assets/onboarding pictures/mascot-guide-cutout.png',
                  width: 80,
                  height: 112,
                  excludeFromSemantics: true,
                ),
                const SizedBox(width: 12),
                const Expanded(child: Text('Hi, I’m Diro!')),
              ],
            ),
            content: Text(
              'Would you like a quick tutorial of the ${pages[index]} page? You can replay it anytime in Help & FAQs.',
            ),
            actions: [
              OutlinedButton(
                style: tutorialButtonStyle(colors),
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Not now'),
              ),
              FilledButton(
                style: tutorialButtonStyle(colors, primary: true),
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Start tutorial'),
              ),
            ],
          );
        },
      );
      await prefs.setBool(key, true);
      if (!mounted ||
          account != _auth.offlineAccount ||
          index != _currentIndex) {
        return;
      }
      _offeredTutorials.add(index);
      if (accepted != true) return;
      if (index == 0) {
        _tutorial?.start();
      } else {
        _diroTour.start(page: pages[index].toLowerCase());
      }
    } finally {
      _offeringTutorial = false;
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    if (state == AppLifecycleState.resumed) {
      _syncDirectory();
      if (_session != null) _restore();
    }
  }

  void _syncDirectory() => unawaited(ApiService.refreshOfflineDirectory());

  Future<void> _restore({bool refreshRequirements = false}) async {
    if (_auth.token == null) return;
    final generation = ++_generation;
    final session = _auth.token;
    final account = _auth.offlineAccount;
    bool isCurrent() =>
        mounted &&
        generation == _generation &&
        _auth.token == session &&
        _auth.offlineAccount == account;

    setState(() {
      _loading = true;
      _loadError = null;
    });
    try {
      if (_journeys.isEmpty && account != null) {
        try {
          final cached = await OfflineStore.journeys(account);
          if (!isCurrent()) return;
          final rows = cached?['rows'];
          final updated = DateTime.tryParse('${cached?['updated']}')?.toLocal();
          if (updated != null && rows is List && rows.isNotEmpty) {
            _applyJourneyRows(
              rows.whereType<Map>().map(Map<String, dynamic>.from).toList(),
              offlineUpdated: updated,
              reportUnreadable: false,
            );
          }
        } on Object {
          // A cache read failure should not cancel the online load.
        }
      }
      if (!isCurrent()) return;
      List<Map<String, dynamic>> rows;
      DateTime? offlineUpdated;
      var syncConflict = false;
      try {
        rows = await _auth.getJourneys();
      } on AuthException catch (error) {
        if (!isCurrent()) return;
        if ((!error.connectionFailure && !error.pendingSyncConflict) ||
            account == null) {
          rethrow;
        }
        final cached = await OfflineStore.journeys(account);
        final list = cached?['rows'];
        if (list is! List || list.any((row) => row is! Map)) rethrow;
        rows = list
            .map((row) => Map<String, dynamic>.from(row as Map))
            .toList();
        offlineUpdated = DateTime.tryParse('${cached?['updated']}')?.toLocal();
        if (offlineUpdated == null) rethrow;
        syncConflict = error.pendingSyncConflict;
      }
      if (!isCurrent()) return;
      final completeSnapshot = _applyJourneyRows(
        rows,
        offlineUpdated: offlineUpdated,
        syncConflict: syncConflict,
      );
      if (offlineUpdated != null || !isCurrent()) return;
      void cacheRows() {
        if (account == null || !completeSnapshot) return;
        unawaited(
          OfflineStore.saveJourneys(
            account,
            rows,
            isCurrent: isCurrent,
          ).catchError((Object _) {}),
        );
      }

      cacheRows();

      var refreshed = false;
      if (refreshRequirements) {
        // Show saved progress first. A failed requirements refresh leaves
        // that Journey's last saved plan available.
        rows = List.of(rows);
        for (var i = 0; i < rows.length; i++) {
          if (!isCurrent()) return;
          try {
            final journey = IdJourney.fromJson(rows[i]);
            if (journey.id == null || journey.isCompleted) continue;
            final row = await _auth.refreshJourney(journey.id!);
            if (!isCurrent()) return;
            IdJourney.fromJson(row);
            rows[i] = row;
            refreshed = true;
          } on FormatException {
            continue;
          } on AuthException catch (error) {
            if (error.connectionFailure || error.httpStatus == 401) break;
          }
        }
      }
      if (!isCurrent()) return;
      if (refreshed) {
        _applyJourneyRows(rows, reportUnreadable: false);
        cacheRows();
      }
    } on Object catch (error) {
      if (!mounted || !isCurrent()) return;
      setState(() {
        _loading = false;
        _loadError = error is AuthException
            ? error.message
            : 'Unable to load saved journeys. Please try again.';
      });
      if (_journeys.isNotEmpty) {
        showAppError(context, _loadError!);
      }
    }
  }

  bool _applyJourneyRows(
    List<Map<String, dynamic>> rows, {
    DateTime? offlineUpdated,
    bool syncConflict = false,
    bool reportUnreadable = true,
  }) {
    final saved = <IdJourney>[];
    var unreadable = 0;
    // One unreadable Roadmap must not hide the resident's other Roadmaps.
    for (final row in rows) {
      try {
        saved.add(IdJourney.fromJson(row));
      } on FormatException {
        unreadable++;
      }
    }
    if (reportUnreadable && unreadable > 0) {
      showAppError(
        context,
        'A saved ID Journey could not be loaded. Please try again.',
      );
    }
    final existing = {
      for (final item in _journeys)
        if (item.id != null) item.id!: item,
    };
    setState(() {
      final legacy = _journeys.where((item) => item.id == null).toList();
      _journeys
        ..clear()
        ..addAll(legacy)
        ..addAll(
          saved.map((item) {
            final previous = existing[item.id];
            if (previous == null) return item;
            previous.applyCompletion(item);
            return previous;
          }),
        );
      _loading = false;
      _offlineUpdated = offlineUpdated;
      _syncConflict = syncConflict;
    });
    return unreadable == 0;
  }

  Future<void> _reviewSyncIssue() async {
    final account = _auth.offlineAccount;
    final session = _auth.token;
    if (account == null || session == null) return;
    try {
      final snapshot = await OfflineStore.journeys(account);
      final actions = snapshot?['pending_preparations'] as List? ?? [];
      if (actions.isEmpty) {
        await _restore();
        return;
      }
      final expectedActions = jsonEncode(actions);
      final localRows = (snapshot?['rows'] as List? ?? [])
          .whereType<Map>()
          .toList();
      final serverRows = await _auth.getServerJourneys();
      if (!mounted || _auth.token != session) return;
      final journeys = <IdJourney>[];
      for (final row in serverRows) {
        journeys.add(IdJourney.fromJson(row));
      }
      if (!mounted) return;
      final discard = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Review saved changes'),
          content: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '${actions.length} unsynced change(s) are saved on this phone. A change could not be applied to the current journey.',
                ),
                const SizedBox(height: 12),
                const Text(
                  'Saved on this phone',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                for (final action in actions.whereType<Map>())
                  Builder(
                    builder: (context) {
                      final local = localRows
                          .where((row) => row['id'] == action['journey_id'])
                          .firstOrNull;
                      final completion = action['completion'];
                      final identity = completion is Map
                          ? completion['step_identity']?.toString()
                          : null;
                      final steps =
                          (local?['plan'] is Map
                              ? (local!['plan'] as Map)['steps'] as List?
                              : null) ??
                          [];
                      final step = steps
                          .whereType<Map>()
                          .where(
                            (item) =>
                                identity == '${item['type']}:${item['id']}' ||
                                (identity?.startsWith(
                                      '${item['type']}:${item['id']}:guide:',
                                    ) ??
                                    false),
                          )
                          .firstOrNull;
                      final name =
                          step?['name']?.toString() ??
                          'Journey ${action['journey_id']}';
                      if (completion is! Map) {
                        return Text('Preparation update · $name');
                      }
                      final operation = completion['completed'] == false
                          ? 'Undo'
                          : 'Complete';
                      final inventory = completion['add_to_inventory'] == true
                          ? ' · Add to My IDs & Docs'
                          : '';
                      return Text('$operation · $name$inventory');
                    },
                  ),
                const SizedBox(height: 12),
                const Text(
                  'Current server progress',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                for (final journey in journeys)
                  Text(
                    '${journey.title}: ${journey.completedSteps} of ${journey.totalSteps} steps',
                  ),
                const SizedBox(height: 12),
                const Text(
                  'You can keep these changes and retry, or discard all unsynced journey changes and use the server version.',
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Keep changes'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Discard unsynced changes'),
            ),
          ],
        ),
      );
      if (discard != true || !mounted || _auth.token != session) return;
      await OfflineStore.discardPendingAfterReview(
        account,
        serverRows,
        expectedActions,
        isCurrent: () =>
            _auth.offlineAccount == account && _auth.token == session,
      );
      if (mounted && _auth.token == session) await _restore();
    } on Object {
      if (mounted && _auth.token == session) {
        showAppError(
          context,
          'Could not review changes. Connect and try again.',
        );
      }
    }
  }

  List<Widget> get _pages => [
    HomeScreen(
      refreshVersion: _tabRefreshVersions[0],
      tutorial: _tutorial,
      journeys: _journeys,
      onOpenReminder: (key) => _openReminder(entryKey: key),
      onOpenJourney: (journey) {
        setState(() {
          journey.minimized = false;
          _selectedJourney = journey;
          _journeyDetailOpen = true;
          _tabRefreshVersions[1]++;
        });
        _changeTab(1);
      },
      onOpenJourneys: _journeys.any((j) => !j.isCompleted)
          ? () => _changeTab(1)
          : null,
    ),
    _journeyTab(),
    IdsScreen(diroTour: _diroTour, refreshVersion: _tabRefreshVersions[2]),
    ProfileScreen(
      onRestartTutorial: _tutorial == null ? null : _restartTutorial,
      diroTour: _diroTour,
      onRestartJourneyTutorial: _journeyTutorial == null
          ? null
          : _restartJourneyTutorial,
      onRestartDirectoryTutorial: _tutorial == null
          ? null
          : () => _restartPageTutorial(2),
      onRestartProfileTutorial: _tutorial == null
          ? null
          : () => _restartPageTutorial(3),
      onOpenJourneys: _journeys.any((j) => !j.isCompleted)
          ? () => _changeTab(1)
          : null,
    ),
  ];

  Widget _journeyTab() {
    if (_diroTour.active &&
        [
          'journey',
          'build',
          'documents',
          'suggested',
          'active',
          'remove',
        ].contains(_diroTour.current?.area)) {
      return RoadmapScreen(diroTour: _diroTour);
    }
    // Keep loading and error states inside the tab so switching to Journey
    // does not remount the tab animations or discard the other tabs' state.
    if (!_diroTour.active && _journeys.isEmpty) {
      if (_loading) {
        return const SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: EdgeInsets.fromLTRB(
                  AppTheme.pageGutter,
                  AppTheme.pageTop,
                  AppTheme.pageGutter,
                  0,
                ),
                child: PageHeader('My Journey'),
              ),
              Expanded(
                child: PageSkeleton(
                  label: 'Loading ID journey',
                  layout: SkeletonLayout.roadmapLanding,
                  showSectionHeadings: false,
                  padding: EdgeInsets.fromLTRB(20, 16, 20, 24),
                ),
              ),
            ],
          ),
        );
      }
      if (_loadError case final error?) {
        return Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(error),
                TextButton(onPressed: _restore, child: const Text('Try again')),
              ],
            ),
          ),
        );
      }
    }
    if (_journeys.isNotEmpty) {
      return ActiveJourneyScreen(
        key: ObjectKey(_selectedJourney ?? _session),
        journeys: _journeys,
        initialJourney: _selectedJourney,
        offlineUpdated: _offlineUpdated,
        onReviewSync: _syncConflict ? _reviewSyncIssue : null,
        tutorial: _journeyTutorial,
        handleDetailBack: _currentIndex == 1,
        onDetailVisibilityChanged: (open) {
          if (_journeyDetailOpen == open) return;
          setState(() => _journeyDetailOpen = open);
        },
        onJourneyChanged: () {
          _generation++; // An older list response must not overwrite a saved completion.
          setState(() => _loading = false);
          if (_session != null) unawaited(_restore());
        },
      );
    }
    return RoadmapScreen(
      onOpenDirectory: () => _changeTab(2),
      offlineUpdated: _offlineUpdated,
      tutorial: _journeyTutorial,
    );
  }

  void _scrollTabToTop(int index) {
    final reducedMotion = AppMotion.reduced(context);
    for (final position in _tabScrollControllers[index].positions) {
      if (!position.hasContentDimensions ||
          position.pixels == position.minScrollExtent) {
        continue;
      }
      if (reducedMotion) {
        position.jumpTo(position.minScrollExtent);
      } else {
        unawaited(
          position.animateTo(
            position.minScrollExtent,
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeOutCubic,
          ),
        );
      }
    }
  }

  void _refreshTab(int index) {
    if (index == 0 || index == 2) {
      setState(() => _tabRefreshVersions[index]++);
    }
    if (_session == null) return;
    if (index == 0 || index == 1) {
      unawaited(_restore(refreshRequirements: index == 1));
    }
    if (index == 0 || index == 3) unawaited(_auth.refreshProfile());
  }

  void _changeTab(int index) {
    if (_tutorial?.active == true) return;
    if (_diroTour.active) return;
    if (_currentIndex == index) {
      FocusManager.instance.primaryFocus?.unfocus();
      _scrollTabToTop(index);
      _refreshTab(index);
      return;
    }

    FocusManager.instance.primaryFocus?.unfocus();

    setState(() {
      _currentIndex = index;
    });
    if (index == 1 && _session != null) {
      _restore(refreshRequirements: true);
    }
  }

  @override
  Widget build(BuildContext context) =>
      DiroTourHost(tour: _diroTour, area: 'shell', child: _buildShell(context));

  Widget _buildShell(BuildContext context) {
    if (!_promptScheduled) {
      _promptScheduled = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _promptScheduled = false;
        if (mounted) unawaited(_offerTutorial(_currentIndex));
      });
    }
    return Scaffold(
      body: IndexedStack(
        key: ValueKey(_session),
        index: _currentIndex,
        children: [
          for (final (i, page) in _pages.indexed)
            MotionTab(
              key: ValueKey(i),
              active: i == _currentIndex,
              child: PrimaryScrollController(
                key: ValueKey(i == 1 ? _tabRefreshVersions[i] : 0),
                controller: _tabScrollControllers[i],
                automaticallyInheritForPlatforms: const {
                  ...TargetPlatform.values,
                },
                child: page,
              ),
            ),
        ],
      ),
      bottomNavigationBar:
          _currentIndex == 1 && _journeyDetailOpen && _journeys.isNotEmpty
          ? null
          : Stack(
              children: [
                ResidentBottomBar(
                  currentIndex: _currentIndex,
                  onTap: _changeTab,
                  diroTour: _diroTour,
                ),
                if (_tutorial?.active == true ||
                    (_diroTour.active && _diroTour.current?.area != 'shell'))
                  const Positioned.fill(
                    child: ColoredBox(color: TutorialSpotlight.dimColor),
                  ),
              ],
            ),
    );
  }
}

class ResidentBottomBar extends StatelessWidget {
  const ResidentBottomBar({
    super.key,
    required this.currentIndex,
    this.onTap,
    this.diroTour,
  });
  final DiroTour? diroTour;

  final int currentIndex;
  final ValueChanged<int>? onTap;

  static const Color primaryBlue = Color(0xFF1E3A8A);

  static const List<_NavItemData> _items = [
    _NavItemData(label: 'Home', icon: _NavIcon.home),
    _NavItemData(label: 'Journey', icon: _NavIcon.roadmap),
    _NavItemData(label: 'Directory', icon: _NavIcon.directory),
    _NavItemData(label: 'Profile', icon: _NavIcon.profile),
  ];

  @override
  Widget build(BuildContext context) {
    final selectTab = onTap;
    final colorScheme = Theme.of(context).colorScheme;
    final isDark = colorScheme.brightness == Brightness.dark;

    final barColor = isDark ? const Color(0xFF111111) : Colors.white;

    final inactiveColor = isDark
        ? Colors.white.withValues(alpha: 0.72)
        : const Color(0xFF454545);

    final activeColor = isDark ? const Color(0xFF8EBBFF) : primaryBlue;

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: barColor,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.16 : 0.06),
            blurRadius: 12,
            offset: const Offset(0, -3),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 76,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final tabWidth = constraints.maxWidth / _items.length;

              return Stack(
                clipBehavior: Clip.none,
                children: [
                  // Navigation items.
                  Positioned.fill(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (var index = 0; index < _items.length; index++)
                          Expanded(
                            child: DiroTarget(
                              tour: diroTour,
                              id: switch (index) {
                                1 => 'journeyNav',
                                2 => 'directoryNav',
                                3 => 'profileNav',
                                _ => 'homeNav',
                              },
                              child: _BottomBarItem(
                                item: _items[index],
                                selected: currentIndex == index,
                                activeColor: activeColor,
                                inactiveColor: inactiveColor,
                                onTap: selectTab == null
                                    ? null
                                    : () => selectTab(index),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),

                  _ActiveTabIndicator(
                    index: currentIndex,
                    tabWidth: tabWidth,
                    color: activeColor,
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _ActiveTabIndicator extends StatefulWidget {
  const _ActiveTabIndicator({
    required this.index,
    required this.tabWidth,
    required this.color,
  });

  final int index;
  final double tabWidth;
  final Color color;

  @override
  State<_ActiveTabIndicator> createState() => _ActiveTabIndicatorState();
}

class _ActiveTabIndicatorState extends State<_ActiveTabIndicator>
    with SingleTickerProviderStateMixin {
  static const _slideDuration = Duration(milliseconds: 800);
  static const _bounceDistance = 10.0;
  static const _indicatorWidth = 32.0;

  late final _slide = AnimationController(
    vsync: this,
    value: 1,
    duration: _slideDuration,
    animationBehavior: AnimationBehavior.preserve,
  );
  late Animatable<double> _position = Tween(
    begin: widget.index.toDouble(),
    end: widget.index.toDouble(),
  );

  double get _displayedIndex => _position.transform(_slide.value);

  Animatable<double> _slidePath(double from, double to) {
    final tabWidth = widget.tabWidth;
    final edgeRoom = (tabWidth - _indicatorWidth) / 2;
    final distance = to - from;
    if (_bounceDistance <= 0 || edgeRoom <= 0 || distance == 0) {
      return Tween(
        begin: from,
        end: to,
      ).chain(CurveTween(curve: Curves.easeInOutCubic));
    }

    // Keep the bounce inside the bar and small when retargeting mid-slide.
    final bounce = (_bounceDistance.clamp(0.0, edgeRoom) / tabWidth).clamp(
      0.0,
      distance.abs() * .2,
    );
    final overshoot = to + distance.sign * bounce;
    return TweenSequence<double>([
      TweenSequenceItem(
        tween: Tween(
          begin: from,
          end: overshoot,
        ).chain(CurveTween(curve: Curves.easeInOutCubic)),
        weight: 72,
      ),
      TweenSequenceItem(
        tween: Tween(
          begin: overshoot,
          end: to,
        ).chain(CurveTween(curve: Curves.easeOutCubic)),
        weight: 28,
      ),
    ]);
  }

  @override
  void didUpdateWidget(covariant _ActiveTabIndicator oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.index == widget.index) return;
    // A quick second tap continues from the line's visible position.
    _position = _slidePath(_displayedIndex, widget.index.toDouble());
    if (AppMotion.reduced(context)) {
      _slide.value = 1;
    } else {
      _slide.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _slide.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reducedMotion = AppMotion.reduced(context);
    return AnimatedBuilder(
      animation: _slide,
      builder: (context, child) {
        final index = reducedMotion ? widget.index.toDouble() : _displayedIndex;
        return Positioned(
          left:
              widget.tabWidth * index + (widget.tabWidth - _indicatorWidth) / 2,
          top: 0,
          width: _indicatorWidth,
          height: 4,
          child: child!,
        );
      },
      child: IgnorePointer(
        key: const ValueKey('resident-active-tab-indicator'),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: widget.color,
            borderRadius: const BorderRadius.vertical(
              bottom: Radius.circular(6),
            ),
            boxShadow: [
              BoxShadow(
                color: widget.color.withValues(alpha: .18),
                blurRadius: 5,
                offset: const Offset(0, 1),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BottomBarItem extends StatelessWidget {
  const _BottomBarItem({
    required this.item,
    required this.selected,
    required this.activeColor,
    required this.inactiveColor,
    required this.onTap,
  });

  final _NavItemData item;
  final bool selected;
  final Color activeColor;
  final Color inactiveColor;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      enabled: onTap != null,
      selected: selected,
      label: item.label,
      child: MouseRegion(
        cursor: onTap != null ? SystemMouseCursors.click : MouseCursor.defer,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: SizedBox.expand(
            child: Padding(
              padding: const EdgeInsets.only(top: 5),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  // Refined icon transition without a click overlay.
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 280),
                    switchInCurve: Curves.easeOutCubic,
                    switchOutCurve: Curves.easeInCubic,
                    transitionBuilder: (child, animation) {
                      final scaleAnimation =
                          Tween<double>(begin: 0.92, end: 1.0).animate(
                            CurvedAnimation(
                              parent: animation,
                              curve: Curves.easeOutCubic,
                            ),
                          );

                      return FadeTransition(
                        opacity: animation,
                        child: ScaleTransition(
                          scale: scaleAnimation,
                          child: child,
                        ),
                      );
                    },
                    child: CustomPaint(
                      key: ValueKey(selected),
                      size: Size.square(
                        item.icon == _NavIcon.directory
                            ? (selected ? 29 : 28)
                            : (selected ? 25 : 24),
                      ),
                      painter: _NavIconPainter(
                        item.icon,
                        selected ? activeColor : inactiveColor,
                        selected: selected,
                        cutoutColor:
                            Theme.of(context).brightness == Brightness.dark
                            ? const Color(0xFF111111)
                            : Colors.white,
                      ),
                    ),
                  ),

                  const SizedBox(height: 5),

                  // Labels stay visible and transition smoothly.
                  AnimatedDefaultTextStyle(
                    duration: const Duration(milliseconds: 300),
                    curve: Curves.easeInOut,
                    style: TextStyle(
                      fontSize: 10.5,
                      height: 1.1,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                      color: selected ? activeColor : inactiveColor,
                    ),
                    child: Text(
                      item.label,
                      maxLines: 1,
                      softWrap: false,
                      overflow: TextOverflow.visible,
                      textAlign: TextAlign.center,
                    ),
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

enum _NavIcon { home, roadmap, directory, profile }

class _NavItemData {
  const _NavItemData({required this.label, required this.icon});

  final String label;
  final _NavIcon icon;
}

class _NavIconPainter extends CustomPainter {
  const _NavIconPainter(
    this.icon,
    this.color, {
    required this.selected,
    required this.cutoutColor,
  });

  final _NavIcon icon;
  final Color color;
  final bool selected;
  final Color cutoutColor;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 24, size.height / 24);
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2 * 24 / size.width
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final fill = Paint()..color = color;
    final details = Paint()
      ..color = selected ? cutoutColor : color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2 * 24 / size.width
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    switch (icon) {
      case _NavIcon.home:
        final house = Path()
          ..moveTo(3, 10)
          ..lineTo(12, 2.5)
          ..lineTo(21, 10)
          ..lineTo(21, 20)
          ..quadraticBezierTo(21, 21, 20, 21)
          ..lineTo(15, 21)
          ..lineTo(15, 15.5)
          ..quadraticBezierTo(15, 13.5, 12, 13.5)
          ..quadraticBezierTo(9, 13.5, 9, 15.5)
          ..lineTo(9, 21)
          ..lineTo(4, 21)
          ..quadraticBezierTo(3, 21, 3, 20)
          ..close();
        canvas.drawPath(house, selected ? fill : stroke);
      case _NavIcon.roadmap:
        drawJourneyFlag(canvas, fill, outline: selected ? null : stroke);
      case _NavIcon.directory:
        final card = RRect.fromRectAndRadius(
          const Rect.fromLTRB(2, 4, 22, 20),
          const Radius.circular(3),
        );
        canvas.drawRRect(card, selected ? fill : stroke);
        canvas.drawCircle(const Offset(8.3, 10), 1.7, details);
        canvas.drawPath(
          Path()
            ..moveTo(5.5, 15.5)
            ..quadraticBezierTo(5.7, 12.8, 8.3, 12.8)
            ..quadraticBezierTo(10.9, 12.8, 11.1, 15.5)
            ..close(),
          details,
        );
        canvas.drawLine(const Offset(14, 10), const Offset(18.5, 10), details);
        canvas.drawLine(const Offset(14, 14), const Offset(18.5, 14), details);
      case _NavIcon.profile:
        canvas.drawCircle(const Offset(12, 6.5), 4, selected ? fill : stroke);
        canvas.drawPath(
          Path()
            ..moveTo(3, 20)
            ..cubicTo(3, 15, 7, 12, 12, 12)
            ..cubicTo(17, 12, 21, 15, 21, 20)
            ..quadraticBezierTo(21, 21, 20, 21)
            ..lineTo(4, 21)
            ..quadraticBezierTo(3, 21, 3, 20)
            ..close(),
          selected ? fill : stroke,
        );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _NavIconPainter oldDelegate) =>
      oldDelegate.icon != icon ||
      oldDelegate.color != color ||
      oldDelegate.selected != selected ||
      oldDelegate.cutoutColor != cutoutColor;
}

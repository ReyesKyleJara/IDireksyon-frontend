import 'dart:async';

import '../../core/widgets/app_motion.dart';
import '../../core/widgets/frosted.dart';

import 'package:flutter/material.dart';

import '../../core/auth/auth_service.dart';
import '../../core/profile/profile_avatar.dart';
import '../../core/theme/app_theme.dart';
import '../ids/ids_screen.dart';
import '../office_finder/office_finder_screen.dart';
import '../profile/my_ids_documents_screen.dart';
import '../roadmap/build_roadmap_screen.dart';
import '../roadmap/id_journey.dart';
import '../roadmap/active_journey_screen.dart';
import 'diro_poses.dart';
import 'home_art.dart';
import 'home_recommendations.dart';
import 'journey_banner.dart';
import 'home_tutorial.dart';
import 'notifications_screen.dart';
import '../../services/journey_notifications.dart';
import '../../services/notification_preferences.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({
    super.key,
    this.journeys = const [],
    this.onOpenJourney,
    this.onOpenReminder,
    this.onOpenJourneys,
    this.tutorial,
    this.refreshVersion = 0,
  });

  final List<IdJourney> journeys;
  final ValueChanged<IdJourney>? onOpenJourney;
  final Future<void> Function(String entryKey)? onOpenReminder;

  final VoidCallback? onOpenJourneys;
  final HomeTutorial? tutorial;
  final int refreshVersion;

  static const primaryBlue = Color(0xFF174B85);

  Future<void> _open(BuildContext context, Widget page) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => page));
  }

  @override
  Widget build(BuildContext context) {
    final tutorial = this.tutorial;
    if (tutorial == null) return _buildHome(context);
    return AnimatedBuilder(
      animation: tutorial,
      builder: (context, _) => _buildHome(context),
    );
  }

  Widget _buildHome(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    // The same rule as the Roadmap's In Progress tab.
    final ongoing = journeys.where((journey) => !journey.isCompleted).toList();

    return ColoredBox(
      color: Theme.of(context).scaffoldBackgroundColor,
      child: SafeArea(
        child: Stack(
          children: [
            ListView(
              padding: const EdgeInsets.fromLTRB(
                AppTheme.pageGutter,
                AppTheme.pageTop,
                AppTheme.pageGutter,
                24,
              ),
              children: [
                AnimatedBuilder(
                  animation: AuthService.instance,
                  builder: (context, _) => _buildHeader(context),
                ),

                const SizedBox(height: 24),

                ongoing.isEmpty
                    ? _banner(context)
                    : JourneyBanner(
                        // A finished journey leaves the list, so the banner must
                        // not stay on a page that no longer exists.
                        key: ValueKey(ongoing.length),
                        tutorialTarget: tutorial?.step == 0
                            ? tutorial?.targets[0]
                            : null,
                        journeys: ongoing,
                        onOpen: (journey) async {
                          if (tutorial?.step != 0 && onOpenJourney != null) {
                            onOpenJourney!(journey);
                            return;
                          }
                          await _open(
                            context,
                            tutorial?.step == 0
                                ? HomeTutorialPage(
                                    message: 'Here you can see the IDs and documents available for a journey.',
                                    child: BuildRoadmapScreen(
                                      existingJourneys: journeys,
                                      homeTutorialPreview: true,
                                    ),
                                  )
                                : Scaffold(
                                    appBar: AppBar(
                                      title: const Text('My ID Journey'),
                                    ),
                                    body: ActiveJourneyScreen(
                                      journeys: journeys,
                                      initialJourney: journey,
                                    ),
                                  ),
                          );
                          if (tutorial?.step == 0) await tutorial?.advance();
                        },
                      ),

                const SizedBox(height: 28),

                const Text(
                  'Quick actions',
                  style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
                ),

                const SizedBox(height: 14),

                _quickActions(context),

                const SizedBox(height: 28),

                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Recommended for you',
                            style: TextStyle(
                              fontSize: 19,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'A good place to start your journey',
                            style: TextStyle(
                              fontSize: 12,
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (tutorial?.step == 3)
                      TextButton(
                        key: tutorial?.targets[3],
                        onPressed: () async {
                          await _open(
                            context,
                            const HomeTutorialPage(
                              step: 4,
                              message: 'The directory lists IDs and documents you can explore, including their requirements and details.',
                              child: Scaffold(body: IdsScreen(showBack: true)),
                            ),
                          );
                          if (tutorial?.step == 3) await tutorial?.advance();
                        },
                        child: const Text('Open Directory'),
                      ),
                  ],
                ),

                const SizedBox(height: 16),

                IgnorePointer(
                  ignoring: tutorial?.active ?? false,
                  child: HomeRecommendations(refreshVersion: refreshVersion),
                ),
              ],
            ),
            if (tutorial?.active == true)
              Positioned.fill(
                child: HomeTutorialOverlay(
                  key: ValueKey(tutorial!.step),
                  tutorial: tutorial!,
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context) {
    final name = AuthService.instance.user?['name'] as String?;

    final displayName = name?.trim();

    final colors = Theme.of(context).colorScheme;

    final hour = DateTime.now().hour;

    final greeting = hour < 12
        ? 'Good Morning,'
        : hour < 18
        ? 'Good Afternoon,'
        : 'Good Evening,';

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        ProfileAvatar(size: 50, homeStyle: true, name: name),

        const SizedBox(width: 13),

        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                greeting,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w400,
                  color: colors.onSurfaceVariant,
                  height: 1.15,
                ),
              ),

              const SizedBox(height: 3),

              Text(
                displayName == null || displayName.isEmpty
                    ? 'User'
                    : displayName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                  color: colors.onSurface,
                  height: 1.15,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 12),
        _NotificationBell(journeys: journeys, onOpenReminder: onOpenReminder),
      ],
    );
  }

  Widget _banner(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(26),
        boxShadow: [
          BoxShadow(
            color: primaryBlue.withValues(alpha: .18),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(26),
        child: DecoratedBox(
          decoration: const BoxDecoration(gradient: homeBannerGradient),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final showArt =
                  constraints.maxWidth >= 320 &&
                  MediaQuery.textScalerOf(context).scale(1) < 1.5;

              return Stack(
                children: [
                  const Positioned.fill(
                    child: CustomPaint(painter: BannerArtPainter()),
                  ),
                  const Positioned.fill(
                    child: DecoratedBox(decoration: frostedBannerEdge),
                  ),

                  if (showArt)
                    const Positioned(
                      right: -6,
                      bottom: 8,
                      child: DiroPoses(size: 164),
                    ),

                  Padding(
                    padding: EdgeInsets.fromLTRB(
                      22,
                      24,
                      showArt ? 130 : 22,
                      24,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'YOUR NEXT CHAPTER',
                          style: TextStyle(
                            color: Color(0xFFD5E7FA),
                            fontSize: 9,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 1.2,
                          ),
                        ),

                        const SizedBox(height: 8),

                        const BannerAccentDash(),

                        const SizedBox(height: 12),

                        const Text(
                          'Your ID journey\nstarts here.',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 25,
                            fontWeight: FontWeight.w800,
                            height: 1.12,
                            letterSpacing: -.6,
                          ),
                        ),

                        const SizedBox(height: 10),

                        const Text(
                          'The right IDs. Clear steps.\nLet’s get you started.',
                          style: TextStyle(
                            color: Color(0xFFD5E7FA),
                            fontSize: 12,
                            height: 1.5,
                          ),
                        ),

                        const SizedBox(height: 20),

                        FilledButton(
                          key: tutorial?.step == 0
                              ? tutorial?.targets[0]
                              : null,
                          style: FilledButton.styleFrom(
                            backgroundColor: Colors.white,
                            foregroundColor: primaryBlue,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 12,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          onPressed: () async {
                            await _open(
                              context,
                              tutorial?.step == 0
                                  ? HomeTutorialPage(
                                      message: 'Here you can see the IDs and documents available for a journey.',
                                      child: BuildRoadmapScreen(
                                        existingJourneys: journeys,
                                        homeTutorialPreview: true,
                                      ),
                                    )
                                  : BuildRoadmapScreen(
                                      existingJourneys: journeys,
                                    ),
                            );
                            if (tutorial?.step == 0) await tutorial?.advance();
                          },
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              // Flexible lets the label wrap instead of
                              // overflowing on narrow screens.
                              Flexible(
                                child: Text(
                                  'Get started',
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
        ),
      ),
    );
  }

  Widget _quickActions(BuildContext context) {
    // With large text, two columns would squeeze the labels, so the cards
    // stack as full-width rows instead.
    final largeText = MediaQuery.textScalerOf(context).scale(1) >= 1.4;

    final actions = [
      _QuickAction(
        key: tutorial?.step == 1 ? tutorial?.targets[1] : null,
        art: const InventoryArt(),
        glow: const Color(0xFF8DBDF5),
        title: 'My IDs & Docs',
        subtitle: 'View and manage your IDs and documents',
        onTap: tutorial?.active == true && tutorial?.step != 1
            ? null
            : () async {
                await Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => tutorial?.step == 1
                        ? HomeTutorialPage(
                            step: 2,
                            message: 'My IDs & Docs shows the IDs and documents you have and lets you update your saved items.',
                            child: MyIdsDocumentsScreen(
                              onOpenJourneys: onOpenJourneys,
                            ),
                          )
                        : MyIdsDocumentsScreen(onOpenJourneys: onOpenJourneys),
                  ),
                );
                if (tutorial?.step == 1) await tutorial?.advance();
              },
      ),
      _QuickAction(
        key: tutorial?.step == 2 ? tutorial?.targets[2] : null,
        art: const OfficeFinderArt(),
        glow: const Color(0xFFF6B7C0),
        title: 'Office Finder',
        subtitle: 'Find ID offices and service locations',
        onTap: tutorial?.active == true && tutorial?.step != 2
            ? null
            : () async {
                await Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => tutorial?.step == 2
                        ? const HomeTutorialPage(
                            step: 3,
                            message: 'Office Finder helps you find government offices and their locations.',
                            child: OfficeFinderScreen(),
                          )
                        : const OfficeFinderScreen(),
                  ),
                );
                if (tutorial?.step == 2) await tutorial?.advance();
              },
      ),
    ];

    if (largeText) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, tile) in actions.indexed) ...[
            if (i > 0) const SizedBox(height: 12),
            tile,
          ],
        ],
      );
    }

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, tile) in actions.indexed) ...[
            if (i > 0) const SizedBox(width: 12),
            Expanded(child: tile),
          ],
        ],
      ),
    );
  }
}

/// Quick action card: soft tinted card with a picture, title, short
/// description and a round arrow button.
class _QuickAction extends StatelessWidget {
  const _QuickAction({
    super.key,
    required this.art,
    required this.glow,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final Widget art;

  /// Color of the soft corner circle and the card's faint tint.
  final Color glow;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final dark = colors.brightness == Brightness.dark;
    final shape = BorderRadius.circular(22);
    final surface = dark ? colors.surfaceContainer : Colors.white;

    final arrow = ExcludeSemantics(
      child: Container(
        width: 30,
        height: 30,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: dark ? colors.surfaceContainerHighest : Colors.white,
          boxShadow: dark
              ? null
              : [
                  BoxShadow(
                    color: const Color(0xFF174B85).withValues(alpha: .14),
                    blurRadius: 8,
                    offset: const Offset(0, 3),
                  ),
                ],
        ),
        child: Icon(
          Icons.chevron_right_rounded,
          size: 20,
          color: dark ? colors.primary : AppTheme.primaryBlue,
        ),
      ),
    );

    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: shape,
        boxShadow: dark
            ? null
            : [
                BoxShadow(
                  color: const Color(0xFF174B85).withValues(alpha: .08),
                  blurRadius: 24,
                  spreadRadius: -4,
                  offset: const Offset(0, 10),
                ),
              ],
      ),
      child: Material(
        color: surface,
        shape: RoundedRectangleBorder(
          borderRadius: shape,
          side: BorderSide(
            width: 1,
            color: dark
                ? colors.outlineVariant.withValues(alpha: .35)
                : const Color(0xFFE3ECF7),
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: Ink(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topRight,
              end: Alignment.bottomLeft,
              colors: [Color.lerp(surface, glow, dark ? .12 : .22)!, surface],
            ),
          ),
          child: MotionInkWell(
            onTap: onTap,
            child: Stack(
              children: [
                Positioned(
                  right: -34,
                  top: -40,
                  child: Container(
                    width: 104,
                    height: 104,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: glow.withValues(alpha: dark ? .12 : .25),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 12, 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      art,
                      const SizedBox(height: 12),
                      Text(
                        title,
                        style: TextStyle(
                          fontSize: 16,
                          height: 1.2,
                          fontWeight: FontWeight.w800,
                          color: dark ? colors.onSurface : AppTheme.navy,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Padding(
                        padding: const EdgeInsets.only(right: 36),
                        child: Text(
                          subtitle,
                          style: TextStyle(
                            fontSize: 12,
                            height: 1.35,
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Positioned(right: 12, bottom: 14, child: arrow),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// Unread status is saved per account, not just hidden when the bell is tapped.
class _NotificationBell extends StatefulWidget {
  const _NotificationBell({required this.journeys, this.onOpenReminder});
  final List<IdJourney> journeys;
  final Future<void> Function(String entryKey)? onOpenReminder;
  @override
  State<_NotificationBell> createState() => _NotificationBellState();
}

class _NotificationBellState extends State<_NotificationBell>
    with WidgetsBindingObserver {
  Map<String, dynamic> entries = {};
  String? account;
  String? snapshot;
  final _reminders = ValueNotifier<Map<String, dynamic>>({});
  Timer? _nextReminder;
  int _reminderLoad = 0;

  @override
  void initState() {
    super.initState();
    NotificationPreferences.changes.addListener(_preferencesChanged);
    JourneyNotifications.reminderChanges.addListener(_refreshReminders);
    WidgetsBinding.instance.addObserver(this);
  }

  void _preferencesChanged() => unawaited(_refresh(force: true));

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    NotificationPreferences.changes.removeListener(_preferencesChanged);
    JourneyNotifications.reminderChanges.removeListener(_refreshReminders);
    _nextReminder?.cancel();
    _reminders.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_refresh(force: true));
      unawaited(_refreshReminders());
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    unawaited(_refresh());
  }

  @override
  void didUpdateWidget(covariant _NotificationBell oldWidget) {
    super.didUpdateWidget(oldWidget);
    unawaited(_refresh());
  }

  Future<void> _refresh({bool force = false}) async {
    final current = AuthService.instance.offlineAccount;
    final next =
        '$current|${widget.journeys.map((j) => '${j.id}:${j.completedSteps}:${j.completionProgress}:${j.completedStepIdentities.toList()..sort()}').join('|')}';
    if (!force && snapshot == next) return;
    snapshot = next;
    if (account != current) {
      scheduleMicrotask(() {
        if (!mounted || current != account) return;
        _reminders.value = {};
        unawaited(_refreshReminders());
      });
    }
    account = current;
    if (current == null || widget.journeys.isEmpty) {
      entries = {};
      return;
    }
    try {
      final value = await JourneyNotifications.update(current, widget.journeys);
      if (mounted && account == current && snapshot == next) {
        setState(() => entries = value);
      }
    } on Object {
      // Keep existing check-ins if local storage is temporarily unavailable.
    }
  }

  Future<void> _refreshReminders() async {
    final current = AuthService.instance.offlineAccount;
    final generation = ++_reminderLoad;
    _nextReminder?.cancel();
    if (current == null) return;
    try {
      final value = await JourneyNotifications.reminders(current);
      if (!mounted || generation != _reminderLoad || current != account) return;
      DateTime? next;
      for (final entry in value.entries) {
        if (entry.value['notified'] == true) continue;
        final time = DateTime.tryParse(entry.value['remind_at'] as String);
        if (time != null && (next == null || time.isBefore(next))) next = time;
      }
      if (next != null) {
        _nextReminder = Timer(
          next.difference(DateTime.now()),
          _refreshReminders,
        );
      }
      setState(() => _reminders.value = value);
    } on Object {
      // Keep the displayed history if the phone cache is temporarily unavailable.
    }
  }

  Future<void> _fetchReminders() async {
    try {
      await AuthService.instance.journeyReminders();
    } on Object {
      // The cached history remains available offline.
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final unread =
        _reminders.value.values.any(
          (entry) =>
              entry['notified'] == true &&
              entry['dismissed'] != true &&
              entry['read'] != true,
        ) ||
        entries.values.any(
          (value) =>
              value is Map &&
              value['notified'] == true &&
              value['dismissed'] != true &&
              value['read'] != true,
        );
    return IconButton(
      tooltip: 'Notifications',
      onPressed: () async {
        await _refresh(force: true);
        if (!context.mounted) return;
        final current = account;
        if (current != null) {
          unawaited(_refreshReminders());
          unawaited(_fetchReminders());
        }
        await Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => NotificationsScreen(
              entries: entries,
              reminders: _reminders,
              onOpenReminder: widget.onOpenReminder,
              onReminderAction: current == null
                  ? null
                  : (key, action) => JourneyNotifications.changeReminder(
                      current,
                      key,
                      action,
                    ),
              onCheckInAction: current == null
                  ? null
                  : (key, action) async {
                      await JourneyNotifications.changeCheckIn(
                        current,
                        key,
                        action,
                      );
                      if (mounted && current == account) {
                        await _refresh(force: true);
                      }
                    },
              onMarkReminderRead: current == null
                  ? null
                  : (key) => JourneyNotifications.markRemindersRead(
                      current,
                      entryKey: key,
                    ),
              onMarkRead: current == null
                  ? null
                  : () async {
                      await JourneyNotifications.markRead(current);
                      await JourneyNotifications.markRemindersRead(current);
                    },
            ),
          ),
        );
        if (mounted) unawaited(_refresh(force: true));
      },
      style: IconButton.styleFrom(
        foregroundColor: colors.primary,
        overlayColor: colors.primary,
        shape: const CircleBorder(),
        fixedSize: const Size(48, 48),
      ),
      icon: SizedBox(
        width: 30,
        height: 30,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Center(
              child: Icon(
                Icons.notifications_rounded,
                size: 27,
                color: colors.primary,
              ),
            ),
            if (unread)
              PositionedDirectional(
                top: 0,
                end: 0,
                child: Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(
                    color: const Color(0xFFE93D48),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: Theme.of(context).scaffoldBackgroundColor,
                      width: 1.5,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

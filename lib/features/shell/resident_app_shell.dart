import '../../core/widgets/app_error_dialog.dart';
import '../../core/widgets/page_skeleton.dart';

import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/widgets/app_motion.dart';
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
  bool _loading = false;
  String? _loadError;
  DateTime? _offlineUpdated;
  int _generation = 0;
  final List<int> _tabRefreshVersions = List.filled(4, 0);
  Timer? _offlineRetry;
  bool _foreground = true;
  HomeTutorial? _tutorial;
  JourneyTutorial? _journeyTutorial;
  bool _journeyTutorialChecked = false;

  @override
  void initState() {
    super.initState();
    _session = _auth.token;
    _preparationRevision = _auth.preparationRevision;
    _auth.addListener(_sessionChanged);
    _initTutorial();
    WidgetsBinding.instance.addObserver(this);
    _syncDirectory();
    _offlineRetry = Timer.periodic(const Duration(minutes: 5), (_) {
      if (!_foreground) return;
      _syncDirectory();
      if (_offlineUpdated != null && !_loading && _session != null) {
        unawaited(_restore());
      }
    });
    if (_session != null) _restore(refreshRequirements: _currentIndex == 1);
  }

  @override
  void dispose() {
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
      _loadError = null;
      _offlineUpdated = null;
      _loading = false;
    });
    if (_session != null) _restore(refreshRequirements: _currentIndex == 1);
  }

  void _tutorialChanged() {
    if (mounted)
      setState(() {
        if (_tutorial?.active == true) _currentIndex = 0;
      });
  }

  void _initTutorial() {
    _tutorial?.removeListener(_tutorialChanged);
    _tutorial?.dispose();
    _journeyTutorial?.removeListener(_journeyTutorialChanged);
    _journeyTutorial?.dispose();
    final account = _auth.offlineAccount;
    _tutorial = account == null
        ? null
        : (HomeTutorial(account)..addListener(_tutorialChanged));
    _journeyTutorialChecked = false;
    _journeyTutorial = account == null
        ? null
        : (JourneyTutorial(account)..addListener(_journeyTutorialChanged));
    if (_tutorial != null && _auth.isRegistrationSession) {
      unawaited(_tutorial!.startIfNeeded());
    }
  }

  void _journeyTutorialChanged() {
    if (mounted) setState(() {});
  }

  void _startJourneyTutorialIfNeeded() {
    if (_journeyTutorialChecked ||
        _journeyTutorial == null ||
        _loading ||
        !_auth.isRegistrationSession)
      return;
    _journeyTutorialChecked = true;
    unawaited(_journeyTutorial!.startIfNeeded());
  }

  void _restartJourneyTutorial() {
    if (_journeyTutorial == null) return;
    setState(() => _currentIndex = 1);
    _journeyTutorialChecked = true;
    _journeyTutorial!.start();
  }

  void _restartTutorial() {
    if (_tutorial == null) return;
    setState(() => _currentIndex = 0);
    _tutorial!.start();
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
    setState(() {
      _loading = true;
      _loadError = null;
    });
    try {
      List<Map<String, dynamic>> rows;
      DateTime? offlineUpdated;
      try {
        rows = await _auth.getJourneys();
        if (refreshRequirements) {
          final session = _auth.token;
          final updated = <Map<String, dynamic>>[];
          for (final row in rows) {
            if (!mounted || generation != _generation || _auth.token != session)
              return;
            IdJourney journey;
            try {
              journey = IdJourney.fromJson(row);
            } on FormatException {
              updated.add(row);
              continue;
            }
            updated.add(
              journey.id != null && !journey.isCompleted
                  ? await _auth.refreshJourney(journey.id!)
                  : row,
            );
          }
          rows = updated;
        }
      } on AuthException catch (error) {
        if (!error.connectionFailure || _auth.offlineAccount == null) rethrow;
        final cached = await OfflineStore.journeys(_auth.offlineAccount!);
        final list = cached?['rows'];
        if (list is! List || list.any((row) => row is! Map)) rethrow;
        rows = list
            .map((row) => Map<String, dynamic>.from(row as Map))
            .toList();
        offlineUpdated = DateTime.tryParse('${cached?['updated']}')?.toLocal();
        if (offlineUpdated == null) rethrow;
      }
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
      if (!mounted || generation != _generation) return;
      final account = _auth.offlineAccount;
      final session = _auth.token;
      if (offlineUpdated == null &&
          unreadable == 0 &&
          account != null &&
          session != null) {
        unawaited(
          OfflineStore.saveJourneys(
            account,
            rows,
            isCurrent: () =>
                mounted &&
                generation == _generation &&
                _auth.token == session &&
                _auth.offlineAccount == account,
          ).catchError((Object _) {}),
        );
      }
      if (unreadable > 0) {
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
      });
      if (_currentIndex == 1) _startJourneyTutorialIfNeeded();
    } on Object catch (error) {
      if (!mounted || generation != _generation) return;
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

  List<Widget> get _pages => [
    HomeScreen(
      tutorial: _tutorial,
      journeys: _journeys,
      onOpenJourney: (journey) {
        setState(() {
          journey.minimized = false;
          _selectedJourney = journey;
          _currentIndex = 1;
        });
        _startJourneyTutorialIfNeeded();
      },
      onOpenDirectory: () => _changeTab(2),
      onOpenJourneys: _journeys.any((j) => !j.isCompleted)
          ? () => _changeTab(1)
          : null,
    ),
    _journeys.isNotEmpty
        ? ActiveJourneyScreen(
            key: ObjectKey(_selectedJourney ?? _session),
            journeys: _journeys,
            initialJourney: _selectedJourney,
            offlineUpdated: _offlineUpdated,
            tutorial: _journeyTutorial,
            onJourneyChanged: () {
              _generation++; // An older list response must not overwrite a saved completion.
              setState(() => _loading = false);
              if (_session != null) unawaited(_restore());
            },
          )
        : RoadmapScreen(
            onOpenDirectory: () => setState(() => _currentIndex = 2),
            offlineUpdated: _offlineUpdated,
            tutorial: _journeyTutorial,
          ),
    const IdsScreen(),
    ProfileScreen(
      onRestartTutorial: _tutorial == null ? null : _restartTutorial,
      onRestartJourneyTutorial: _journeyTutorial == null
          ? null
          : _restartJourneyTutorial,
      onOpenJourneys: _journeys.any((j) => !j.isCompleted)
          ? () => _changeTab(1)
          : null,
    ),
  ];

  void _changeTab(int index) {
    if (_tutorial?.active == true) return;
    if (_currentIndex == index) {
      FocusManager.instance.primaryFocus?.unfocus();
      setState(() => _tabRefreshVersions[index]++);
      if ((index == 0 || index == 1) && _session != null) {
        unawaited(_restore(refreshRequirements: index == 1));
      }
      if ((index == 0 || index == 3) && _session != null) {
        unawaited(_auth.refreshProfile());
      }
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
  Widget build(BuildContext context) {
    return Scaffold(
      body: _currentIndex == 1 && _loading && _journeys.isEmpty
          ? const SafeArea(
              child: PageSkeleton(
                label: 'Loading ID journey',
                layout: SkeletonLayout.roadmapLanding,
                padding: EdgeInsets.fromLTRB(20, 28, 20, 24),
              ),
            )
          : _currentIndex == 1 && _loadError != null && _journeys.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(_loadError!),
                    TextButton(
                      onPressed: _restore,
                      child: const Text('Try again'),
                    ),
                  ],
                ),
              ),
            )
          : IndexedStack(
              key: ValueKey(_session),
              index: _currentIndex,
              children: [
                for (final (i, page) in _pages.indexed)
                  MotionTab(
                    key: ValueKey((i, _tabRefreshVersions[i])),
                    active: i == _currentIndex,
                    child: page,
                  ),
              ],
            ),
      bottomNavigationBar: Stack(
        children: [
          _ResidentBottomBar(currentIndex: _currentIndex, onTap: _changeTab),
          if (_tutorial?.active == true)
            const Positioned.fill(child: ColoredBox(color: Color(0xB8000000))),
        ],
      ),
    );
  }
}

class _ResidentBottomBar extends StatelessWidget {
  const _ResidentBottomBar({required this.currentIndex, required this.onTap});

  final int currentIndex;
  final ValueChanged<int> onTap;

  static const Color primaryBlue = Color(0xFF1E3A8A);
  static const Color accentGold = Color(0xFF1E3A8A);

  static const List<_NavItemData> items = [
    _NavItemData(label: 'Home', icon: _NavIcon.home),
    _NavItemData(label: 'Journey', icon: _NavIcon.roadmap),
    _NavItemData(label: 'Directory', icon: _NavIcon.directory),
    _NavItemData(label: 'Profile', icon: _NavIcon.profile),
  ];

  @override
  Widget build(BuildContext context) {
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
              const indicatorWidth = 32.0;
              const indicatorHeight = 4.0;

              final tabWidth = constraints.maxWidth / items.length;

              final indicatorLeft =
                  tabWidth * currentIndex + (tabWidth - indicatorWidth) / 2;

              return Stack(
                clipBehavior: Clip.none,
                children: [
                  // Navigation items.
                  Positioned.fill(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (var index = 0; index < items.length; index++)
                          Expanded(
                            child: _BottomBarItem(
                              item: items[index],
                              selected: currentIndex == index,
                              activeColor: activeColor,
                              inactiveColor: inactiveColor,
                              onTap: () => onTap(index),
                            ),
                          ),
                      ],
                    ),
                  ),

                  // One shared indicator gliding between tabs.
                  AnimatedPositioned(
                    duration: const Duration(milliseconds: 350),
                    curve: Curves.easeInOutCubic,
                    left: indicatorLeft,
                    top: 0,
                    width: indicatorWidth,
                    height: indicatorHeight,
                    child: IgnorePointer(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: accentGold,
                          borderRadius: const BorderRadius.vertical(
                            bottom: Radius.circular(6),
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: accentGold.withValues(alpha: 0.18),
                              blurRadius: 5,
                              offset: const Offset(0, 1),
                            ),
                          ],
                        ),
                      ),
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
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: item.label,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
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
        final flag = Path()
          ..moveTo(7, 5)
          ..cubicTo(12, 2, 15, 8, 20, 5)
          ..quadraticBezierTo(21, 4.5, 21, 6)
          ..lineTo(21, 13)
          ..cubicTo(16, 16, 12, 10, 7, 13)
          ..close();
        canvas.drawPath(flag, selected ? fill : stroke);
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTRB(
              6 - (selected ? 1.5 : stroke.strokeWidth / 2),
              2,
              6 + (selected ? 1.5 : stroke.strokeWidth / 2),
              20,
            ),
            Radius.circular(selected ? 1.5 : stroke.strokeWidth / 2),
          ),
          fill,
        );
        canvas.drawCircle(const Offset(6, 20), 2.5, fill);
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

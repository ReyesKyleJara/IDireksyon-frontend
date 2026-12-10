import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../tutorial/tutorial_spotlight.dart';
import '../tutorial/tutorial_card.dart';

class HomeTutorial extends ChangeNotifier {
  HomeTutorial(this.account);
  final String account;
  VoidCallback? onCompleted;
  int? step;
  bool _disposed = false;
  String get _key => 'idireksyon.home_tutorial.v1.$account';
  bool get active => step != null;
  final targets = List.generate(4, (_) => GlobalKey());

  Future<void> startIfNeeded() async {
    final prefs = await SharedPreferences.getInstance();
    if (!_disposed && !(prefs.getBool(_key) ?? false)) {
      await prefs.setBool(_key, true);
      if (!_disposed) start();
    }
  }

  void start() {
    step = 0;
    notifyListeners();
  }

  void back() {
    if (step == null || step == 0) return;
    step = step! - 1;
    notifyListeners();
  }

  Future<void> advance() async {
    if (step != null && step! < 3) {
      step = step! + 1;
      notifyListeners();
    } else if (step == 3) {
      await finish();
      if (!_disposed) onCompleted?.call();
    }
  }

  Future<void> finish() async {
    step = null;
    notifyListeners();
    await (await SharedPreferences.getInstance()).setBool(_key, true);
  }

  @override
  void dispose() {
    _disposed = true;
    step = null;
    super.dispose();
  }
}

class HomeTutorialOverlay extends StatefulWidget {
  const HomeTutorialOverlay({super.key, required this.tutorial});
  final HomeTutorial tutorial;

  @override
  State<HomeTutorialOverlay> createState() => _HomeTutorialOverlayState();
}

/// Explains a destination while leaving its own back button available.
class HomeTutorialPage extends StatefulWidget {
  const HomeTutorialPage({
    super.key,
    required this.child,
    required this.message,
    this.step = 1,
  });

  final Widget child;
  final String message;
  final int step;

  @override
  State<HomeTutorialPage> createState() => _HomeTutorialPageState();
}

class _HomeTutorialPageState extends State<HomeTutorialPage> {
  final _childKey = GlobalKey();
  final _hostKey = GlobalKey();
  Rect? _backRect;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _measureBack());
  }

  void _measureBack() {
    if (!mounted) return;
    BuildContext? back;
    void visit(Element element) {
      if (back != null) return;
      final widget = element.widget;
      if (widget is BackButton ||
          (widget is IconButton && widget.tooltip == 'Back')) {
        back = element;
      } else {
        element.visitChildElements(visit);
      }
    }

    _childKey.currentContext?.visitChildElements(visit);
    final box = back?.findRenderObject();
    final host = _hostKey.currentContext?.findRenderObject();
    if (box is RenderBox && host is RenderBox && box.hasSize) {
      setState(
        () => _backRect =
            (host.globalToLocal(box.localToGlobal(Offset.zero)) & box.size)
                .inflate(3),
      );
    }
  }

  @override
  Widget build(BuildContext context) => Stack(
    key: _hostKey,
    children: [
      Positioned.fill(
        child: KeyedSubtree(key: _childKey, child: widget.child),
      ),
      Positioned.fill(child: TutorialSpotlight(target: _backRect)),
      Positioned(
        left: 16,
        right: 16,
        top: (_backRect?.bottom ?? MediaQuery.paddingOf(context).top + 56) + 8,
        child: SafeArea(
          child: TutorialCard(
            step: widget.step,
            totalSteps: 4,
            title: 'Home guide',
            message:
                '${widget.message} Tap the back button to continue the Home tutorial.',
            showActions: false,
          ),
        ),
      ),
    ],
  );
}

class _HomeTutorialOverlayState extends State<HomeTutorialOverlay> {
  Rect? _target;
  final _overlayKey = GlobalKey();
  Timer? _targetPoll;
  BuildContext? _revealedContext;
  bool _revealing = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _reveal());
    _targetPoll = Timer.periodic(
      const Duration(milliseconds: 180),
      (_) => _reveal(),
    );
  }

  @override
  void dispose() {
    _targetPoll?.cancel();
    super.dispose();
  }

  Future<void> _reveal() async {
    if (!mounted || _revealing || widget.tutorial.step == null) return;
    final target =
        widget.tutorial.targets[widget.tutorial.step!].currentContext;
    if (target == null) return;
    _revealing = true;
    try {
      if (_revealedContext != target) {
        _revealedContext = target;
        if (widget.tutorial.step == 0) {
          final position = Scrollable.maybeOf(target)?.position;
          if (position != null && position.pixels != position.minScrollExtent) {
            await position.animateTo(
              position.minScrollExtent,
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOut,
            );
          }
        } else {
          await Scrollable.ensureVisible(
            target,
            alignment: 1,
            alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
            duration: const Duration(milliseconds: 220),
          );
        }
      }
      if (!mounted || !target.mounted) return;
      final targetBox = target.findRenderObject() as RenderBox?;
      final overlayBox =
          _overlayKey.currentContext?.findRenderObject() as RenderBox?;
      if (targetBox == null || overlayBox == null || !targetBox.attached) {
        return;
      }
      final offset = overlayBox.globalToLocal(
        targetBox.localToGlobal(Offset.zero),
      );
      final rect = (offset & targetBox.size).inflate(5);
      if (_target != rect) setState(() => _target = rect);
    } finally {
      _revealing = false;
    }
  }

  static const _messages = [
    'Hi, I’m Diro! This is your Journey shortcut. Tap it to see your current journey or explore IDs you can work toward, then return here.',
    'My IDs & Docs keeps track of the IDs and documents you already have. Tap it to take a look, then come back.',
    'Need to find an office? Tap Office Finder to explore locations, then return here.',
    'Here are IDs you may want to explore. Tap Open Directory to browse the directory, then return here.',
  ];

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final target = _target;
      final width = constraints.maxWidth;
      final height = constraints.maxHeight;
      final left = target?.left.clamp(0.0, width) ?? 0.0;
      final right = target?.right.clamp(0.0, width) ?? 0.0;
      final top = target?.top.clamp(0.0, height) ?? 0.0;
      final bottom = target?.bottom.clamp(0.0, height) ?? 0.0;
      return Stack(
        key: _overlayKey,
        children: [
          Positioned.fill(
            child: TutorialSpotlight(
              target: target == null
                  ? null
                  : Rect.fromLTRB(left, top, right, bottom),
            ),
          ),
          Positioned(
            left: 12,
            right: 12,
            top: target != null && target.center.dy <= height * .5
                ? (bottom + 8).clamp(12.0, height - 12)
                : null,
            bottom: target == null
                ? 12
                : target.center.dy > height * .5
                ? (height - top + 8).clamp(12.0, height - 12)
                : null,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: target == null
                    ? height * .48
                    : (target.center.dy > height * .5
                              ? top - 20
                              : height - bottom - 20)
                          .clamp(0.0, height * .48),
              ),
              child: _prompt(context),
            ),
          ),
        ],
      );
    },
  );

  Widget _prompt(BuildContext context) => TutorialCard(
    step: widget.tutorial.step! + 1,
    totalSteps: 4,
    title: 'Home guide',
    message: _messages[widget.tutorial.step!],
    onBack: widget.tutorial.step == 0 ? null : widget.tutorial.back,
    onSkip: widget.tutorial.finish,
  );
}

import 'dart:async';

import 'package:flutter/material.dart';

import 'tutorial_spotlight.dart';
import 'tutorial_card.dart';

class DiroStep {
  const DiroStep(this.id, this.area, this.message, {this.readOnly = false});
  final String id, area, message;
  final bool readOnly;
}

/// One session follows the resident across routes; examples never change saved data.
class DiroTour extends ChangeNotifier {
  static const steps = [
    DiroStep(
      'build',
      'journey',
      'A journey helps you prepare for an ID application, one step at a time. Tap Build My ID Journey to begin.',
    ),
    DiroStep(
      'passport',
      'build',
      'Let’s use the Philippine Passport as our example. Tap its card to select it.',
    ),
    DiroStep(
      'goalContinue',
      'build',
      'Your Passport goal is selected. Tap Continue to review the documents used to plan your journey.',
    ),
    DiroStep(
      'documentsContinue',
      'documents',
      'This page shows your saved IDs and documents. They help determine what you still need. For this practice, keep them as they are and tap Continue.',
    ),
    DiroStep(
      'confirm',
      'suggested',
      'This is your suggested application order. In a real journey, review the requirements and choices before confirming. Tap Confirm Suggested Journey to open our practice journey.',
    ),
    DiroStep(
      'progress',
      'active',
      'This card shows your target ID and overall progress. Progress changes when you complete the steps in a real journey.',
      readOnly: true,
    ),
    DiroStep(
      'steps',
      'active',
      'Your journey lists what to prepare and the application steps to follow. Open a step in a real journey to review its checklist and guide. Only mark an ID received after you actually receive it.',
      readOnly: true,
    ),
    DiroStep(
      'openStep',
      'active',
      'Let’s look inside the Passport application step. Tap Open Passport application steps.',
    ),
    DiroStep(
      'guideIntro',
      'practiceGuide',
      'Each application step has its own guide. In a saved journey, you can record completed steps here and confirm receipt when you actually receive the ID. This practice leaves your progress unchanged.',
      readOnly: true,
    ),
    DiroStep(
      'options',
      'active',
      'Finished exploring? Tap the journey options. We’ll remove this practice journey next.',
    ),
    DiroStep(
      'remove',
      'remove',
      'Tap Remove practice journey to finish this example. Your saved journeys and My IDs & Docs stay safe.',
    ),
    DiroStep(
      'directoryPassport',
      'directory',
      'Tap Philippine Passport. We’ll explore a guided ID record together.',
    ),
    DiroStep(
      'Overview',
      'detail',
      'Overview explains what this ID is for and who can apply. Tap Overview to view it.',
    ),
    DiroStep(
      'Requirements',
      'detail',
      'Requirements lists the documents and conditions to prepare. Tap this tab to review the Passport requirements.',
    ),
    DiroStep(
      'Cost',
      'detail',
      'Cost shows the listed fees and any available processing options. Tap it to see the details.',
    ),
    DiroStep(
      'Guide',
      'detail',
      'Guide explains the application process in order. Tap it to see the steps for applying.',
    ),
    DiroStep(
      'Offices',
      'detail',
      'Offices helps you find where to apply. Tap it to see available office information.',
    ),
    DiroStep(
      'detailDone',
      'detail',
      'You’ve explored the Passport record! Check the latest agency instructions when you apply. Tap Continue to return to the navbar.',
      readOnly: true,
    ),
    DiroStep(
      'profileDetails',
      'profile',
      'Personal information is where you can review and edit your account details. Profile also contains your security settings and saved IDs and documents.',
      readOnly: true,
    ),
    DiroStep(
      'help',
      'profile',
      'You can replay the Home, Journey, Directory, and Profile tutorials separately in Help & FAQs. Thanks for exploring with me!',
      readOnly: true,
    ),
  ];

  int? _index;
  int _first = 0;
  int _last = 10;
  int? get index => _index;
  bool get active => _index != null;
  int get stepNumber => (_index ?? _first) - _first + 1;
  int get stepCount => _last - _first + 1;
  DiroStep? get current => _index == null ? null : steps[_index!];
  final targets = <String, GlobalKey>{};

  bool get canGoBack => _index != null && _index! > _first;
  DiroStep? get previous => canGoBack ? steps[_index! - 1] : null;

  void start({String page = 'journey'}) {
    final (firstId, lastId) = switch (page) {
      'directory' => ('directoryPassport', 'detailDone'),
      'profile' => ('profileDetails', 'help'),
      _ => ('build', 'remove'),
    };
    _first = steps.indexWhere((step) => step.id == firstId);
    _last = steps.indexWhere((step) => step.id == lastId);
    _index = _first;
    notifyListeners();
  }

  void back() {
    if (!canGoBack) return;
    _index = _index! - 1;
    notifyListeners();
  }

  bool isAt(String id) => current?.id == id;
  void advance([String? expected]) {
    if (!active || (expected != null && !isAt(expected))) return;
    _index = _index! < _last ? _index! + 1 : null;
    notifyListeners();
  }

  void skip() {
    _index = null;
    notifyListeners();
  }
}

class DiroTarget extends StatefulWidget {
  const DiroTarget({
    super.key,
    required this.tour,
    required this.id,
    required this.child,
  });
  final DiroTour? tour;
  final String id;
  final Widget child;
  @override
  State<DiroTarget> createState() => _DiroTargetState();
}

class _DiroTargetState extends State<DiroTarget> {
  final _key = GlobalKey();
  void _register() {
    widget.tour?.targets[widget.id] = _key;
  }

  @override
  void initState() {
    super.initState();
    _register();
  }

  @override
  void didUpdateWidget(covariant DiroTarget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.tour?.targets[oldWidget.id] == _key) {
      oldWidget.tour?.targets.remove(oldWidget.id);
    }
    _register();
  }

  @override
  void dispose() {
    if (widget.tour?.targets[widget.id] == _key) {
      widget.tour?.targets.remove(widget.id);
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.tour == null
      ? widget.child
      : KeyedSubtree(key: _key, child: widget.child);
}

/// The hole passes taps to the real control; the rest of the page is blocked.
class DiroTourHost extends StatefulWidget {
  const DiroTourHost({
    super.key,
    required this.tour,
    required this.area,
    required this.child,
    this.onContinue,
    this.onSkip,
    this.onBack,
  });
  final DiroTour? tour;
  final String area;
  final Widget child;
  final VoidCallback? onContinue, onSkip, onBack;
  @override
  State<DiroTourHost> createState() => _DiroTourHostState();
}

class _DiroTourHostState extends State<DiroTourHost> {
  final _key = GlobalKey();
  Rect? _rect;
  String? _revealed;
  Timer? _timer;
  @override
  void initState() {
    super.initState();
    widget.tour?.addListener(_changed);
    _syncPolling();
  }

  @override
  void didUpdateWidget(covariant DiroTourHost oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.tour != widget.tour) {
      oldWidget.tour?.removeListener(_changed);
      widget.tour?.addListener(_changed);
    }
    _syncPolling();
  }

  void _syncPolling() {
    if (widget.tour?.current?.area != widget.area) {
      _timer?.cancel();
      _timer = null;
    } else {
      _timer ??= Timer.periodic(
        const Duration(milliseconds: 180),
        (_) => _measure(),
      );
    }
  }

  void _changed() {
    if (!mounted) return;
    _syncPolling();
    setState(() {
      _rect = null;
      _revealed = null;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _measure());
  }

  void _measure() {
    if (!mounted || widget.tour?.current?.area != widget.area) return;
    final step = widget.tour!.current!;
    final target = widget.tour!.targets[step.id]?.currentContext;
    final box = target?.findRenderObject();
    final host = _key.currentContext?.findRenderObject();
    if (target == null ||
        box is! RenderBox ||
        host is! RenderBox ||
        !box.attached ||
        !box.hasSize) {
      return;
    }
    if (_revealed != step.id) {
      _revealed = step.id;
      Scrollable.ensureVisible(
        target,
        alignment: 1,
        alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
        duration: const Duration(milliseconds: 220),
      );
    }
    final rect = host.globalToLocal(box.localToGlobal(Offset.zero)) & box.size;
    if (_rect != rect) setState(() => _rect = rect);
  }

  @override
  void dispose() {
    _timer?.cancel();
    widget.tour?.removeListener(_changed);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.tour == null) return widget.child;
    final step = widget.tour?.current;
    return PopScope(
      canPop: step == null || step.area != widget.area,
      child: Stack(
        key: _key,
        children: [
          widget.child,
          if (step != null && step.area == widget.area)
            Positioned.fill(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final bounds = Offset.zero & constraints.biggest;
                  final target = _rect?.inflate(4).intersect(bounds);
                  final rect = target == null || target.isEmpty ? null : target;
                  final below =
                      rect == null || rect.center.dy < bounds.height / 2;
                  final available = rect == null
                      ? bounds.height * .5
                      : below
                      ? bounds.height - rect.bottom - 16
                      : rect.top - 16;
                  return Stack(
                    children: [
                      Positioned.fill(
                        child: TutorialSpotlight(
                          target: rect,
                          blockTarget: step.readOnly,
                        ),
                      ),
                      Positioned(
                        left: 12,
                        right: 12,
                        top: below
                            ? (rect?.bottom ??
                                      MediaQuery.paddingOf(context).top) +
                                  8
                            : null,
                        bottom: below ? null : bounds.height - rect.top + 8,
                        child: ConstrainedBox(
                          constraints: BoxConstraints(
                            maxHeight: available.clamp(
                              0.0,
                              bounds.height * .65,
                            ),
                          ),
                          child: TutorialCard(
                            key: const ValueKey('diro-prompt'),
                            step: widget.tour!.stepNumber,
                            totalSteps: widget.tour!.stepCount,
                            message: rect == null
                                ? 'Finding the next step... You can skip the tour if this page is unavailable.'
                                : step.message,
                            onBack: widget.tour!.canGoBack
                                ? () {
                                    final changesRoute =
                                        widget.tour!.previous?.area !=
                                        widget.area;
                                    widget.tour!.back();
                                    if (widget.onBack != null) {
                                      widget.onBack!();
                                    } else if (changesRoute) {
                                      Navigator.of(context).pop();
                                    }
                                  }
                                : null,
                            onSkip: () {
                              widget.tour!.skip();
                              widget.onSkip?.call();
                            },
                            onContinue: step.readOnly && rect != null
                                ? () {
                                    widget.tour!.advance();
                                    widget.onContinue?.call();
                                  }
                                : null,
                            continueLabel: step.id == 'help'
                                ? 'Finish tour'
                                : 'Continue',
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}

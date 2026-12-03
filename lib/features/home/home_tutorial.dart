import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

class HomeTutorial extends ChangeNotifier {
  HomeTutorial(this.account);
  final String account;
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

  Future<void> advance() async {
    if (step != null && step! < 3) {
      step = step! + 1;
      notifyListeners();
    } else if (step == 3) {
      await finish();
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
class HomeTutorialPage extends StatelessWidget {
  const HomeTutorialPage({
    super.key,
    required this.child,
    required this.message,
  });

  final Widget child;
  final String message;

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      Positioned.fill(child: child),
      Positioned(
        left: 16,
        right: 16,
        bottom: 16,
        child: SafeArea(
          child: Card(
            color: Theme.of(context).colorScheme.primaryContainer,
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Image.asset(
                    'assets/onboarding pictures/mascot-guide-cutout.png',
                    width: 48,
                    height: 48,
                    excludeFromSemantics: true,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Diro',
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '$message Tap the back button to continue the Home tutorial.',
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ],
  );
}

class _HomeTutorialOverlayState extends State<HomeTutorialOverlay> {
  Rect? _target;
  final _overlayKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _reveal());
  }

  Future<void> _reveal() async {
    final target =
        widget.tutorial.targets[widget.tutorial.step!].currentContext;
    if (target == null) return;
    await Scrollable.ensureVisible(
      target,
      alignment: .08,
      duration: const Duration(milliseconds: 250),
    );
    if (!mounted) return;
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted || !target.mounted) return;
    final targetBox = target.findRenderObject() as RenderBox?;
    final overlayBox =
        _overlayKey.currentContext?.findRenderObject() as RenderBox?;
    if (targetBox == null || overlayBox == null || !targetBox.attached) return;
    final offset = overlayBox.globalToLocal(
      targetBox.localToGlobal(Offset.zero),
    );
    setState(() => _target = (offset & targetBox.size).inflate(5));
  }

  static const _messages = [
    'Welcome! Your Home page shows your ID journey, quick actions, and recommendations. Tap this button to see the list of IDs, then return here.',
    'Quick actions give you shortcuts. Tap My IDs & Docs to see what you have, then return here.',
    'Tap Office Finder to explore government offices and locations, then return here.',
    'Recommended for you suggests IDs based on your available information. Tap View all to explore the directory, then return here to finish.',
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
      const dim = Color(0xB8000000);
      Widget barrier(double x, double y, double w, double h) => Positioned(
        left: x,
        top: y,
        width: w,
        height: h,
        child: const ColoredBox(
          color: dim,
          child: AbsorbPointer(child: SizedBox.expand()),
        ),
      );
      return Stack(
        key: _overlayKey,
        children: [
          if (target == null)
            barrier(0, 0, width, height)
          else ...[
            barrier(0, 0, width, top),
            barrier(0, top, left, bottom - top),
            barrier(right, top, width - right, bottom - top),
            barrier(0, bottom, width, height - bottom),
            Positioned(
              left: left,
              top: top,
              width: right - left,
              height: bottom - top,
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    border: Border.all(
                      color: const Color(0xFFFFD576),
                      width: 3,
                    ),
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
              ),
            ),
          ],
          Positioned(
            left: 12,
            right: 12,
            top: target != null && target.center.dy > height * .5 ? 12 : null,
            bottom: target == null || target.center.dy <= height * .5
                ? 12
                : null,
            child: ConstrainedBox(
              constraints: BoxConstraints(maxHeight: height * .48),
              child: _prompt(context),
            ),
          ),
        ],
      );
    },
  );

  Widget _prompt(BuildContext context) => Card(
    color: Theme.of(context).colorScheme.primaryContainer,
    child: Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Flexible(
            child: SingleChildScrollView(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Image.asset(
                    'assets/onboarding pictures/mascot-guide-cutout.png',
                    width: 54,
                    height: 54,
                    excludeFromSemantics: true,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Diro · Step ${widget.tutorial.step! + 1} of 4',
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                        const SizedBox(height: 4),
                        Text(_messages[widget.tutorial.step!]),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: widget.tutorial.finish,
              child: const Text('Skip tutorial'),
            ),
          ),
        ],
      ),
    ),
  );
}

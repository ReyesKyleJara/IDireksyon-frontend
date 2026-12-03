import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/widgets/app_motion.dart';

/// Diro for the Home banners, switching poses every few seconds. Holds one
/// pose when the device asks for less motion or the tab is not showing.
class DiroPoses extends StatefulWidget {
  const DiroPoses({super.key, required this.size})
    : assert(size > 0 && size < double.infinity);

  final double size;

  static const poses = [
    'assets/onboarding pictures/mascot-wave-cutout.png',
    'assets/onboarding pictures/mascot-guide-cutout.png',
    'assets/onboarding pictures/mascot-prepared-cutout.png',
    'assets/onboarding pictures/mascot-tada-cutout.png',
  ];
  static const interval = Duration(seconds: 4);

  @override
  State<DiroPoses> createState() => _DiroPosesState();
}

class _DiroPosesState extends State<DiroPoses> with WidgetsBindingObserver {
  Timer? _timer;
  int _pose = 0;
  int? _cachedWidth;
  bool _moving = false;
  bool _appActive = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _appActive =
        WidgetsBinding.instance.lifecycleState == null ||
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
  }

  ImageProvider _image(String asset) => ResizeImage(
    AssetImage(asset),
    width: (widget.size * MediaQuery.devicePixelRatioOf(context)).round().clamp(
      1,
      1 << 31,
    ),
  );

  void _precachePoses() {
    final width = (widget.size * MediaQuery.devicePixelRatioOf(context))
        .round()
        .clamp(1, 1 << 31);
    if (_cachedWidth == width) return;
    _cachedWidth = width;
    for (final pose in DiroPoses.poses) {
      unawaited(precacheImage(_image(pose), context));
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _precachePoses();
    _moving =
        !AppMotion.reduced(context) && TickerMode.valuesOf(context).enabled;
    _updateTimer();
  }

  @override
  void didUpdateWidget(covariant DiroPoses oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.size != widget.size) _precachePoses();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _appActive = state == AppLifecycleState.resumed;
    _updateTimer();
  }

  void _updateTimer() {
    if (!_moving || !_appActive) {
      _timer?.cancel();
      _timer = null;
    } else {
      _timer ??= Timer.periodic(DiroPoses.interval, (_) {
        setState(() => _pose = (_pose + 1) % DiroPoses.poses.length);
      });
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: SizedBox.square(
      dimension: widget.size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          AnimatedSwitcher(
            duration: AppMotion.duration(context, AppMotion.enter),
            switchInCurve: AppMotion.curve,
            switchOutCurve: AppMotion.curve,
            transitionBuilder: (child, animation) => FadeTransition(
              opacity: animation,
              child: ScaleTransition(
                scale: Tween(begin: .94, end: 1.0).animate(animation),
                child: child,
              ),
            ),
            child: Image(
              key: ValueKey(_pose),
              image: _image(DiroPoses.poses[_pose]),
              width: widget.size,
              height: widget.size,
              fit: BoxFit.contain,
              gaplessPlayback: true,
            ),
          ),
        ],
      ),
    ),
  );
}

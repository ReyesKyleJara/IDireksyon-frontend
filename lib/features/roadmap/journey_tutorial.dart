import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../tutorial/tutorial_card.dart';

class JourneyTutorial extends ChangeNotifier {
  JourneyTutorial(this.account);
  final String account;
  bool active = false;
  bool disposed = false;
  int step = 0;
  String get _doneKey => 'idireksyon.journey_tutorial.done.$account';
  String get _resumeKey => 'idireksyon.journey_tutorial.resume.$account';

  Future<void> startIfNeeded() async {
    final prefs = await SharedPreferences.getInstance();
    if (disposed) return;
    if (prefs.getBool(_resumeKey) == true || prefs.getBool(_doneKey) != true) {
      await prefs.setBool(_doneKey, true);
      if (disposed) return;
      start();
    }
  }

  void start() {
    active = true;
    step = 0;
    notifyListeners();
  }

  void next() {
    if (!active) return;
    step++;
    notifyListeners();
  }

  void back() {
    if (!active || step == 0) return;
    step--;
    notifyListeners();
  }

  Future<void> resumeAfterCreation() async {
    if (!active) return;
    try {
      await (await SharedPreferences.getInstance()).setBool(_resumeKey, true);
    } catch (_) {
      // A saved journey must remain usable if local tutorial storage fails.
    }
  }

  Future<void> finish() async {
    active = false;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_doneKey, true);
    await prefs.remove(_resumeKey);
  }

  @override
  void dispose() {
    disposed = true;
    active = false;
    super.dispose();
  }
}

class JourneyTutorialBanner extends StatelessWidget {
  const JourneyTutorialBanner({
    super.key,
    required this.tutorial,
    required this.message,
    this.onGotIt,
  });
  final JourneyTutorial tutorial;
  final String message;
  final VoidCallback? onGotIt;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: tutorial,
    builder: (context, _) => !tutorial.active
        ? const SizedBox.shrink()
        : TutorialCard(
            step: tutorial.step + 1,
            title: 'Journey guide',
            message: message,
            onBack: tutorial.step == 0 ? null : tutorial.back,
            onSkip: tutorial.finish,
            onContinue: onGotIt,
            continueLabel: 'Got it',
          ),
  );
}

import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';

/// The tutorial stays white and readable even when the page uses dark mode.
ThemeData tutorialTheme(BuildContext context) => Theme.of(context).copyWith(
  colorScheme: AppTheme.lightTheme.colorScheme,
  textTheme: Theme.of(context).textTheme
      .apply(bodyColor: AppTheme.navy, displayColor: AppTheme.navy),
);

ButtonStyle tutorialButtonStyle({bool primary = false}) =>
    FilledButton.styleFrom(
      backgroundColor: primary ? AppTheme.primaryBlue : Colors.white,
      foregroundColor: AppTheme.primaryBlue,
      disabledBackgroundColor: AppTheme.pageBackground,
      disabledForegroundColor: const Color(0xFF7A899B),
      minimumSize: const Size(0, 48),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      textStyle: const TextStyle(
        fontFamily: 'Google Sans',
        fontSize: 14,
        fontWeight: FontWeight.w700,
      ),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppTheme.controlRadius),
      ),
      side: BorderSide(
        color: primary ? AppTheme.primaryBlue : AppTheme.cardEdge,
      ),
    ).copyWith(
      foregroundColor: primary
          ? const WidgetStatePropertyAll(Colors.white)
          : null,
    );

class TutorialCard extends StatelessWidget {
  const TutorialCard({
    super.key,
    required this.message,
    required this.step,
    this.totalSteps,
    this.title = 'Your app guide',
    this.onBack,
    this.onSkip,
    this.onContinue,
    this.continueLabel = 'Continue',
    this.showActions = true,
  });

  final String message, title, continueLabel;
  final int step;
  final int? totalSteps;
  final VoidCallback? onBack, onSkip, onContinue;
  final bool showActions;

  @override
  Widget build(BuildContext context) => Theme(
    data: tutorialTheme(context),
    child: Builder(
      builder: (context) => Material(
        color: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 10,
        shadowColor: AppTheme.navy.withValues(alpha: .3),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppTheme.cardRadius),
          side: const BorderSide(color: AppTheme.cardEdge),
        ),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Flexible(
                child: SingleChildScrollView(
                  child: LayoutBuilder(
                    builder: (context, constraints) => Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Image.asset(
                          'assets/onboarding pictures/mascot-guide-cutout.png',
                          width: constraints.maxWidth < 360 ? 80 : 104,
                          height: constraints.maxWidth < 360 ? 120 : 144,
                          fit: BoxFit.contain,
                          excludeFromSemantics: true,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 5,
                                ),
                                decoration: BoxDecoration(
                                  color: AppTheme.accentGold,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  totalSteps == null
                                      ? 'Step $step'
                                      : 'Step $step of $totalSteps',
                                  style: const TextStyle(
                                    color: AppTheme.navy,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                'Diro · $title',
                                style: Theme.of(context).textTheme.titleSmall
                                    ?.copyWith(fontWeight: FontWeight.w700),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                message,
                                style: Theme.of(context).textTheme.bodyMedium
                                    ?.copyWith(height: 1.5),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              if (showActions) ...[
                const SizedBox(height: 14),
                const Divider(height: 1, color: AppTheme.cardEdge),
                const SizedBox(height: 12),
                Wrap(
                  alignment: WrapAlignment.end,
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    OutlinedButton.icon(
                      style: tutorialButtonStyle(),
                      onPressed: onBack,
                      icon: const Icon(Icons.arrow_back_rounded, size: 18),
                      label: const Text('Back'),
                    ),
                    if (onSkip != null)
                      OutlinedButton(
                        style: tutorialButtonStyle(),
                        onPressed: onSkip,
                        child: const Text('Skip tutorial'),
                      ),
                    if (onContinue != null)
                      FilledButton(
                        style: tutorialButtonStyle(primary: true),
                        onPressed: onContinue,
                        child: Text(continueLabel),
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    ),
  );
}

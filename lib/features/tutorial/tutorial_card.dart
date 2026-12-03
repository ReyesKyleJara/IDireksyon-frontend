import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';

ButtonStyle tutorialButtonStyle(ColorScheme colors, {bool primary = false}) =>
    FilledButton.styleFrom(
      backgroundColor: primary ? colors.primary : colors.surface,
      foregroundColor: primary ? colors.onPrimary : colors.primary,
      disabledBackgroundColor: colors.surfaceContainerLow,
      disabledForegroundColor: colors.onSurface.withValues(alpha: .38),
      minimumSize: const Size(0, 48),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      textStyle: const TextStyle(
        fontFamily: AppTheme.fontFamily,
        fontSize: 14,
        fontWeight: FontWeight.w700,
      ),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppTheme.controlRadius),
      ),
      side: BorderSide(
        color: primary ? colors.primary : AppTheme.cardBorder(colors),
      ),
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
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Material(
      color: colors.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 10,
      shadowColor: colors.shadow.withValues(alpha: .3),
      shape: AppTheme.cardShape(colors),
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
                                color: colors.tertiary,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                totalSteps == null
                                    ? 'Step $step'
                                    : 'Step $step of $totalSteps',
                                style: TextStyle(
                                  color: colors.onTertiary,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'Diro · $title',
                              style: theme.textTheme.titleSmall?.copyWith(
                                color: colors.onSurface,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              message,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: colors.onSurface,
                                height: 1.5,
                              ),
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
              Divider(height: 1, color: AppTheme.cardBorder(colors)),
              const SizedBox(height: 12),
              Wrap(
                alignment: WrapAlignment.end,
                spacing: 8,
                runSpacing: 8,
                children: [
                  OutlinedButton.icon(
                    style: tutorialButtonStyle(colors),
                    onPressed: onBack,
                    icon: const Icon(Icons.arrow_back_rounded, size: 18),
                    label: const Text('Back'),
                  ),
                  if (onSkip != null)
                    OutlinedButton(
                      style: tutorialButtonStyle(colors),
                      onPressed: onSkip,
                      child: const Text('Skip tutorial'),
                    ),
                  if (onContinue != null)
                    FilledButton(
                      style: tutorialButtonStyle(colors, primary: true),
                      onPressed: onContinue,
                      child: Text(continueLabel),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';

/// Consistent confirmation surface for decisions made within a journey.
class RoadmapDialog extends StatelessWidget {
  const RoadmapDialog({
    super.key,
    required this.title,
    required this.content,
    required this.actions,
  });

  final Widget title;
  final Widget content;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return AlertDialog(
      backgroundColor: theme.brightness == Brightness.dark
          ? colors.surfaceContainer
          : colors.surface,
      surfaceTintColor: Colors.transparent,
      shape: AppTheme.cardShape(colors),
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      titlePadding: const EdgeInsets.fromLTRB(24, 24, 24, 0),
      contentPadding: const EdgeInsets.fromLTRB(24, 12, 24, 8),
      actionsPadding: const EdgeInsets.fromLTRB(16, 8, 20, 20),
      titleTextStyle: theme.textTheme.titleLarge?.copyWith(
        color: colors.onSurface,
        fontWeight: FontWeight.w700,
      ),
      contentTextStyle: theme.textTheme.bodyMedium?.copyWith(
        color: colors.onSurfaceVariant,
        height: 1.5,
      ),
      title: title,
      content: SingleChildScrollView(child: content),
      actions: actions,
    );
  }
}

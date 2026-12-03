import 'app_dialog.dart';

import 'package:flutter/material.dart';

/// Shows an actionable failure without covering the bottom of the screen.
void showAppError(BuildContext context, String message) {
  if (!context.mounted) return;
  showDialog<void>(
    context: context,
    builder: (dialogContext) => AppDialog(
      content: Text(message),
      actions: [
        FilledButton(
          onPressed: () => Navigator.of(dialogContext).pop(),
          child: const Text('OK'),
        ),
      ],
    ),
  );
}

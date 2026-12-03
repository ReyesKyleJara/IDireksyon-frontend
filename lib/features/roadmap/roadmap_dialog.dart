import 'package:flutter/material.dart';

import '../../core/widgets/app_dialog.dart';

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
    return AppDialog(title: title, content: content, actions: actions);
  }
}

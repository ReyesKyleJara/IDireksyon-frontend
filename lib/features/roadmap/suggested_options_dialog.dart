import 'package:flutter/material.dart';

import '../../models/roadmap_plan.dart';
import 'suggested_options_screen.dart';

/// One ranked chooser shared by plan review and saved Active Journeys.
/// Opens [SuggestedOptionsScreen], which confirms the tapped option itself.
/// Returns a confirmed selection; the caller decides where to save it.
Future<Map<String, dynamic>?> showSuggestedRoadmapOptions(
  BuildContext context, {
  required RoadmapPlan plan,
  required RoadmapPlanStep step,
  int? preparationItemId,
}) async {
  if (step.resolutionReady) {
    final apply = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Review updated ID Journey'),
        content: const Text(
          'Your current Inventory and the latest requirements produce an updated ID Journey. Apply it to this journey? Existing completion history will be retained.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Use Updated ID Journey'),
          ),
        ],
      ),
    );
    return apply == true && context.mounted
        ? {'key': step.resolutionKey}
        : null;
  }
  final path = step.resolutionKind == 'path';
  // The page asks for confirmation itself and pops only with a confirmed option.
  final option = await Navigator.of(context).push<Map<String, dynamic>>(
    MaterialPageRoute(
      builder: (_) => SuggestedOptionsScreen(
        plan: plan,
        step: step,
        preparationItemId: preparationItemId,
      ),
    ),
  );
  if (option == null || !context.mounted) return null;
  if (option['refresh_inventory'] == true) return {'refresh_inventory': true};
  return {
    'key': step.resolutionKey,
    if (path)
      'set_id': option['set_id']
    else if (option.containsKey('applies'))
      'applies': option['applies']
    else if (option['choose_way'] == true) ...{
      'choose_way': true,
      'way_id': option['way_id'],
    } else if (option.containsKey('item_id')) ...{
      'item_id': option['item_id'],
      'way_id': option['way_id'],
      if (option.containsKey('has_required_copy'))
        'has_required_copy': option['has_required_copy'],
      if (option.containsKey('qualifies')) 'qualifies': option['qualifies'],
      if (option.containsKey('evidence_id'))
        'evidence_id': option['evidence_id'],
      if (option['unconfirm'] == true) 'unconfirm': true,
    } else ...{
      'type': option['type'],
      'id': option['id'],
      'way_id': option['way_id'],
    },
  };
}

import 'roadmap_dialog.dart';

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
  bool fromCheckbox = false,
}) async {
  if (step.resolutionReady) {
    final apply = await showDialog<bool>(
      context: context,
      builder: (context) => RoadmapDialog(
        title: const Text('Review updated ID Journey'),
        content: const Text(
          'Your current My IDs & Docs and the latest requirements produce an updated ID Journey. Apply it to this journey? Existing completion history will be retained.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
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
  if (fromCheckbox &&
      !step.conditionNeedsReview &&
      step.preparationStatus != 'not_applicable') {
    final way = step.acceptedWays
        .where((way) => way['way_id'] == step.selectedWayId)
        .firstOrNull;
    final item = preparationItemId == null
        ? (step.preparationItems.length == 1
              ? step.preparationItems.first
              : null)
        : step.preparationItems
              .where((item) => item['item_id'] == preparationItemId)
              .firstOrNull;
    if (item != null &&
        way != null &&
        way['qualification_label'] == null &&
        item['requestable_copy'] != true &&
        item['request_guide'] == null &&
        item['requires_validity_confirmation'] != true &&
        (item['inventory_candidates'] as List?)?.isNotEmpty != true &&
        item['can_confirm'] == true) {
      final name = item['name'];
      final prepared = item['confirmed'] == true;
      final accepted = await showDialog<bool>(
        context: context,
        builder: (context) => RoadmapDialog(
          title: Text(prepared ? 'Undo preparation?' : 'Mark as prepared?'),
          content: Text(
            '${prepared ? 'Mark “$name” as pending again?' : 'Confirm “$name” is ready to use for this requirement.'}\n\n'
            'This also updates the Requirements checklist for this application.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(prepared ? 'Undo' : 'Mark as prepared'),
            ),
          ],
        ),
      );
      return accepted == true && context.mounted
          ? {
              'key': step.resolutionKey,
              'item_id': item['item_id'],
              'way_id': way['way_id'],
              if (prepared) 'unconfirm': true,
            }
          : null;
    }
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

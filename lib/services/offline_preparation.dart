import 'dart:convert';

import 'journey_progress.dart';

/// A temporary display projection, replayed through the normal backend resolver.
/// Does not select alternatives, infer qualifications, or acquire catalog items.
Map<String, dynamic> projectPreparation(
  Map<String, dynamic> source,
  Map action,
) {
  final row = jsonDecode(jsonEncode(source)) as Map<String, dynamic>;
  if (row['id'] != action['journey_id']) return row;
  final resolution = action['resolution'] as Map;
  final steps = (row['plan']['steps'] as List).whereType<Map>().toList();
  final groups = <Map>[
    ...steps.where((step) => step['type'] == 'unresolved_requirement'),
    for (final step in steps)
      ...(step['confirmed_preparation'] as List? ?? []).whereType<Map>(),
  ];
  final group = groups
      .where((g) => (g['resolution_key'] ?? g['key']) == resolution['key'])
      .firstOrNull;
  if (group == null ||
      group['condition_needs_review'] == true ||
      group['preparation_status'] == 'not_applicable') {
    throw const FormatException('Review this requirement when connected.');
  }
  final ways = (group['accepted_ways'] as List? ?? [])
      .whereType<Map>()
      .toList();
  final way = ways
      .where((w) => w['way_id'] == resolution['way_id'])
      .firstOrNull;
  if (way == null ||
      (ways.length > 1 && group['selected_way_id'] != way['way_id']) ||
      way['qualification_label'] != null ||
      (way['qualification_type'] != null &&
          way['qualification_type'] != 'none')) {
    throw const FormatException('Review this requirement when connected.');
  }
  final items = (way['items'] as List).whereType<Map>().toList();
  final item = items
      .where((i) => i['item_id'] == resolution['item_id'])
      .firstOrNull;
  if (item == null ||
      item['can_confirm'] != true ||
      item['requires_validity_confirmation'] == true ||
      item['type'] == 'any_valid_id') {
    throw const FormatException('Confirm this evidence when connected.');
  }
  final before = (group['prepared_count'] as int?) ?? 0;
  final required = (group['required_count'] as int?) ?? 1;
  final prepared = resolution['unconfirm'] != true;
  item['confirmed'] = prepared;
  if (item['requestable_copy'] == true) item['copy_answer'] = prepared;
  final identities = <String>{
    for (final i in items)
      if (i['confirmed'] == true)
        '${i['type']}:${i['government_id_id'] ?? i['document_id'] ?? i['item_id']}',
  };
  final count = identities.length.clamp(0, required);
  group['selected_way_id'] = way['way_id'];
  group['preparation_items'] = items;
  group['prepared_count'] = count;
  group['remaining_count'] = required - count;
  group['preparation_status'] = count == required ? 'satisfied' : 'pending';
  for (final step in steps.where(
    (s) => '${s['type']}:${s['id']}' == group['owner_key'],
  )) {
    final readiness = step['preparation_readiness'];
    if (readiness is Map &&
        readiness['total'] is int &&
        readiness['prepared'] is int) {
      final total = readiness['total'] as int;
      final done = ((readiness['prepared'] as int) + count - before).clamp(
        0,
        total,
      );
      readiness['prepared'] = done;
      readiness['percentage'] = total == 0 ? 0 : (100 * done / total).round();
    }
  }
  final total = row['total_steps'];
  if (total is int && total > 0 && row['completed_steps'] is int) {
    // Preparation never confirms the final receipt milestone.
    final done = ((row['completed_steps'] as int) + count - before).clamp(
      0,
      total - 1,
    );
    row['completed_steps'] = done;
    row['progress_percentage'] = (100 * done / total).round().clamp(0, 99);
    if ((row['plan']['journey_version'] as int? ?? 0) >= 3) {
      row['progress_percentage'] = journeySectionPercentage(
        row['plan'] as Map,
        (row['completed_step_identities'] as List).cast<String>(),
      ).clamp(0, 99);
    }
  }
  return row;
}

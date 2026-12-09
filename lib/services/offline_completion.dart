import 'dart:convert';

import 'journey_progress.dart';

/// Projects a queued completion for display. The server remains authoritative.
Map<String, dynamic> projectCompletion(
  Map<String, dynamic> source,
  Map action,
) {
  final row = jsonDecode(jsonEncode(source)) as Map<String, dynamic>;
  if (row['id'] != action['journey_id']) return row;
  final payload = action['completion'] as Map;
  final identity = payload['step_identity'] as String;
  final steps = (row['plan']['steps'] as List).whereType<Map>().toList();
  String stepKey(Map step) => step['type'] == 'unresolved_requirement'
      ? '${step['resolution_key']}'
      : '${step['type']}:${step['id']}';
  final step = steps.where((item) {
    final parent = stepKey(item);
    return identity == parent ||
        (item['application_steps'] as List? ?? []).whereType<Map>().any(
          (guide) => identity == '$parent:guide:${guide['id']}',
        );
  }).firstOrNull;
  if (step == null ||
      step['blocked'] == true ||
      step['already_owned'] == true ||
      step['guidance_mode'] == 'informational_only' ||
      (step['type'] == 'unresolved_requirement' &&
          (step['manual_preparation'] != true ||
              step['kind'] != 'requirement' ||
              (step['suggestions'] as List? ?? []).isNotEmpty))) {
    throw const FormatException('This step needs review when connected.');
  }
  final parent = stepKey(step);
  final guides = {
    for (final guide
        in (step['application_steps'] as List? ?? []).whereType<Map>())
      if (guide['id'] is num) '$parent:guide:${guide['id']}',
  };
  final completed = Set<String>.from(row['completed_step_identities'] as List);
  final before = completed.length;
  final legacy = (step['journey_version'] as int? ?? 0) < 2;
  if (payload['completed'] == false) {
    completed.remove(parent);
    completed.remove(identity);
    if (legacy && identity == parent) completed.removeAll(guides);
  } else {
    if (!legacy && identity == parent && !completed.containsAll(guides)) {
      throw const FormatException('Complete the application steps first.');
    }
    completed.add(identity);
    if (legacy && identity == parent) completed.addAll(guides);
    if (legacy && guides.isNotEmpty && completed.containsAll(guides)) {
      completed.add(parent);
    }
  }
  row['completed_step_identities'] = completed.toList();
  final total = row['total_steps'];
  final count = row['completed_steps'];
  if (total is int && count is int) {
    final delta = completed.length - before;
    final done = (count + delta).clamp(0, total);
    row['completed_steps'] = done;
    if ((row['plan']['journey_version'] as int? ?? 0) >= 3) {
      row['progress_percentage'] = journeySectionPercentage(
        row['plan'] as Map,
        completed,
      ).clamp(0, done < total ? 99 : 100);
    } else {
      row['progress_percentage'] = total == 0
          ? 0
          : (100 * done / total).round().clamp(0, done < total ? 99 : 100);
    }
    row['completed_at'] = done > 0 && done == total
        ? (row['completed_at'] ?? action['created_at'])
        : null;
  }
  row['pending_sync'] = true;
  return row;
}

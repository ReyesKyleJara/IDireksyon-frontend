/// Display-only counterpart of the backend's equal major-section weights.
/// Evidence and qualification states still come from the normal resolver.
int journeySectionPercentage(Map plan, Iterable<String> completed) {
  final steps = (plan['steps'] as List).whereType<Map>().toList();
  final targets = {
    for (final id in plan['target_government_id_ids'] as List? ?? [])
      'government_id:$id',
    for (final id in plan['target_document_ids'] as List? ?? []) 'document:$id',
  };
  String identity(Map step) => '${step['type']}:${step['id']}';
  final applications = steps
      .where(
        (step) =>
            step['type'] != 'unresolved_requirement' &&
            step['already_owned'] != true,
      )
      .toList();
  final applicationKeys = applications.map(identity).toSet();
  final sections = <String, List<int>>{};
  for (final step in applications) {
    final key = identity(step);
    final guides = {
      for (final guide
          in (step['application_steps'] as List? ?? []).whereType<Map>())
        if (guide['id'] is num) '$key:guide:${guide['id']}',
    };
    final actionable =
        step['blocked'] != true &&
        step['guidance_mode'] != 'informational_only';
    sections['application:$key'] = actionable
        ? [
            1 + guides.length,
            (completed.contains(key) ? 1 : 0) +
                guides.where(completed.contains).length,
          ]
        : [1, 0];
  }
  void addPreparation(Map group, String? owner) {
    final key = targets.contains(owner) || !applicationKeys.contains(owner)
        ? 'preparation'
        : 'application:$owner';
    final counts = sections.putIfAbsent(key, () => [0, 0]);
    if (group['preparation_status'] == 'not_applicable') return;
    final required = ((group['required_count'] as int?) ?? 1).clamp(1, 1 << 30);
    final prepared = ((group['prepared_count'] as int?) ?? 0).clamp(
      0,
      required,
    );
    counts[0] += required;
    counts[1] += prepared;
  }

  for (final step in steps) {
    if (step['type'] == 'unresolved_requirement') {
      addPreparation(
        step,
        step['owner_key'] as String? ??
            (step['resolution_key'] as String? ?? '')
                .split(':')
                .take(2)
                .join(':'),
      );
    } else if (step['already_owned'] != true) {
      for (final group
          in (step['confirmed_preparation'] as List? ?? []).whereType<Map>()) {
        addPreparation(group, identity(step));
      }
    }
  }
  if (sections.isEmpty) return 0;
  final sum = sections.values.fold<double>(
    0,
    (sum, counts) => sum + (counts[0] == 0 ? 1 : counts[1] / counts[0]),
  );
  return (100 * sum / sections.length).round();
}

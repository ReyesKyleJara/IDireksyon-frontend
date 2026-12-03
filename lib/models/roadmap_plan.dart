/// The catalog's short durations only; longer text is a research note, not a time.
String? displayProcessingTime(String? text) {
  final value = text?.trim() ?? '';
  return value.isEmpty || value.length > 40 ? null : value;
}

class RoadmapPlan {
  RoadmapPlan.fromJson(Map<String, dynamic> json)
    : journeyVersion = json['journey_version'] as int? ?? 0,
      planningReady = json['planning_ready'] as bool? ?? true,
      pendingDecisions = (json['pending_decisions'] as List? ?? const [])
          .whereType<Map>()
          .map((row) => Map<String, dynamic>.from(row))
          .toList(),
      targetIds = List<int>.from(json['target_government_id_ids'] as List),
      targetDocumentIds = List<int>.from(
        json['target_document_ids'] as List? ?? const [],
      ),
      savedChoices = (json['saved_choices'] as List? ?? const [])
          .map((row) => Map<String, dynamic>.from(row as Map))
          .toList(),
      steps = (json['steps'] as List)
          .map(
            (row) => RoadmapPlanStep.fromJson(Map<String, dynamic>.from(row)),
          )
          .toList() {
    if (steps.isEmpty ||
        steps.map((step) => step.identity).toSet().length != steps.length ||
        targetDocumentIds.any(
          (id) =>
              !steps.any((step) => step.type == 'document' && step.id == id),
        ) ||
        targetIds.any(
          (id) => !steps.any(
            (step) => step.type == 'government_id' && step.id == id,
          ),
        )) {
      throw const FormatException('Invalid Journey plan');
    }
  }

  final int journeyVersion;
  final bool planningReady;
  final List<Map<String, dynamic>> pendingDecisions;
  final List<int> targetIds;
  final List<int> targetDocumentIds;
  final List<RoadmapPlanStep> steps;

  /// Explicit choices the resident can review and change.
  final List<Map<String, dynamic>> savedChoices;
  bool get blocked => steps.any((step) => step.blocked);
}

class RoadmapPlanStep {
  RoadmapPlanStep.fromJson(Map<String, dynamic> json)
    : type = json['type'] as String,
      id = json['id'] as int,
      name = json['name'] as String,
      hasJourneyContent =
          json['journey_version'] is int || json['journey_path'] is Map,
      explicitMilestone = (json['journey_version'] as int? ?? 0) >= 2,
      preparationStatus = json['preparation_status'] as String?,
      preparationReadiness = Map<String, dynamic>.from(
        json['preparation_readiness'] as Map? ?? const {},
      ),
      decisionRequired = json['decision_required'] == true,
      decisionReason = json['decision_reason'] as String?,
      alternativeSelected = json['alternative_selected'] == true,
      selectedWayId = json['selected_way_id'] as int?,
      recommendedWayId = json['recommended_way_id'] as int?,
      requiredItemCount = json['required_count'] as int? ?? 1,
      preparedItemCount = json['prepared_count'] as int? ?? 0,
      preparationItems = (json['preparation_items'] as List? ?? const [])
          .whereType<Map>()
          .map((row) => Map<String, dynamic>.from(row))
          .toList(),
      conditionLabel = json['condition_label'] as String?,
      conditionNeedsReview = json['condition_needs_review'] == true,
      confirmedPreparation =
          (json['confirmed_preparation'] as List? ?? const [])
              .whereType<Map>()
              .map(
                (row) => RoadmapPlanStep.fromJson({
                  'type': 'unresolved_requirement',
                  'id': row['group_id'],
                  'resolution_key': row['key'],
                  'message': '',
                  'blocked': false,
                  'selected': false,
                  'issues': const [],
                  'prerequisites': const [],
                  'prerequisite_readiness': const {
                    'satisfied': 0,
                    'total': 0,
                    'manual': 0,
                  },
                  ...Map<String, dynamic>.from(row),
                }),
              )
              .toList(),
      journeyPath = json['journey_path'] is Map
          ? Map<String, dynamic>.from(json['journey_path'])
          : const {},
      imageUrl = json['image_url'] as String?,
      processingTime = displayProcessingTime(
        json['processing_time'] as String?,
      ),
      ownerKey = json['owner_key'] as String?,
      remainingCount = json['remaining_count'] as int? ?? 1,
      manualPreparation = json['manual_preparation'] == true,
      guidanceIncomplete = json['guidance_incomplete'] == true,
      catalogNotice = json['catalog_notice'] as String?,
      needsConfirmation = json['confirmation'] is Map,
      resolutionReady = json['resolution_ready'] == true,
      resolutionKey = json['resolution_key'] as String?,
      resolutionKind = json['kind'] as String?,
      message = json['message'] as String?,
      suggestions = (json['suggestions'] as List? ?? const [])
          .map((row) => Map<String, dynamic>.from(row as Map))
          .toList(),
      acceptedWays = (json['accepted_ways'] as List? ?? const [])
          .whereType<Map>()
          .map((row) => Map<String, dynamic>.from(row))
          .toList(),
      guidanceMode = json['guidance_mode'] as String? ?? 'guided',
      _applicationSteps = (json['application_steps'] as List? ?? const [])
          .whereType<Map>()
          .map((row) => Map<String, dynamic>.from(row))
          .where(
            (row) =>
                row['title'] is String &&
                (row['title'] as String).trim().isNotEmpty,
          )
          .toList(),
      alreadyOwned = json['already_owned'] == true,
      blocked = json['blocked'] as bool,
      selected = json['selected'] as bool,
      issues = List<String>.from(json['issues'] as List),
      prerequisites = (json['prerequisites'] as List)
          .map((row) => Map<String, dynamic>.from(row))
          .toList(),
      readiness = Map<String, dynamic>.from(
        json['prerequisite_readiness'] as Map,
      ) {
    if (![
          'government_id',
          'document',
          'unresolved_requirement',
        ].contains(type) ||
        id <= 0 ||
        (isUnresolved &&
            (resolutionKey == null ||
                !['path', 'requirement'].contains(resolutionKind) ||
                message == null ||
                suggestions.any(
                  (option) =>
                      option['name'] is! String ||
                      (resolutionKind == 'path'
                          ? option['set_id'] is! int
                          : ![
                                      'government_id',
                                      'document',
                                    ].contains(option['type']) &&
                                    !(option['type'] == 'manual' &&
                                        option['manual_confirmation'] ==
                                            true) ||
                                option['id'] is! int),
                ))) ||
        prerequisites.any(
          (row) => !['satisfied', 'missing', 'manual'].contains(row['status']),
        ) ||
        readiness['satisfied'] is! int ||
        readiness['total'] is! int ||
        readiness['manual'] is! int ||
        (readiness['percentage'] != null && readiness['percentage'] is! int)) {
      throw const FormatException('Invalid Journey step');
    }
  }

  final Map<String, dynamic> preparationReadiness;
  final bool decisionRequired, alternativeSelected;
  final String? decisionReason;
  final int? selectedWayId, recommendedWayId;
  final int requiredItemCount, preparedItemCount;
  final List<Map<String, dynamic>> preparationItems;

  final bool hasJourneyContent, explicitMilestone, conditionNeedsReview;
  final String? preparationStatus, conditionLabel;
  final List<RoadmapPlanStep> confirmedPreparation;
  bool get preparationFinished =>
      preparationStatus == 'satisfied' || preparationStatus == 'not_applicable';
  final Map<String, dynamic> journeyPath;
  final String type, name, guidanceMode;
  final String? imageUrl;
  final String? resolutionKey,
      resolutionKind,
      message,
      processingTime,
      ownerKey,
      catalogNotice;
  final List<Map<String, dynamic>> suggestions;
  final List<Map<String, dynamic>> acceptedWays;
  final List<Map<String, dynamic>>? _applicationSteps;
  List<Map<String, dynamic>>? previewApplicationSteps;
  bool hasRequestMethods = false;
  List<Map<String, dynamic>> get applicationSteps =>
      previewApplicationSteps ?? _applicationSteps ?? const [];
  bool get isUnresolved => type == 'unresolved_requirement';

  List<Map<String, dynamic>> get _notes => prerequisites
      .where(
        (row) =>
            row['status'] == 'manual' && row['manual_kind'] != 'confirmation',
      )
      .toList();
  bool _isConditional(Map<String, dynamic> row) =>
      row['manual_kind'] == 'conditional' ||
      (row['manual_kind'] == null &&
          '${row['condition']}'.startsWith('Review applicability'));

  /// Requirements the app cannot check, listed without adding acquisition steps.
  List<String> get alsoNeeded => [
    for (final row in _notes)
      if (!_isConditional(row)) row['name'] as String,
  ];
  List<String> get mayApply => [
    for (final row in _notes)
      if (_isConditional(row)) row['name'] as String,
  ];
  String get identity => isUnresolved ? resolutionKey! : '$type:$id';
  bool get isInformational => guidanceMode == 'informational_only';
  bool get isManualPreparation =>
      isUnresolved &&
      resolutionKind == 'requirement' &&
      manualPreparation &&
      suggestions.isEmpty;
  bool get countsForProgress => isUnresolved || isActionable;
  bool get isActionable =>
      (!isUnresolved || isManualPreparation) &&
      !isInformational &&
      !blocked &&
      !alreadyOwned;
  final int id, remainingCount;
  final bool blocked,
      selected,
      alreadyOwned,
      manualPreparation,
      resolutionReady,
      guidanceIncomplete,
      needsConfirmation;
  final List<String> issues;
  final List<Map<String, dynamic>> prerequisites;
  final Map<String, dynamic> readiness;
}

/// Actionable steps this step still depends on, matching the server's completion
/// rule. Steps that do not depend on each other can finish in any order.
List<RoadmapPlanStep> waitingOnSteps(
  RoadmapPlanStep step,
  List<RoadmapPlanStep> steps,
  Set<String> completed,
) {
  final waiting = <RoadmapPlanStep>[];
  waiting.addAll(
    steps.where(
      (item) =>
          item.isUnresolved &&
          item.ownerKey == step.identity &&
          !item.preparationFinished &&
          (!item.isManualPreparation || !completed.contains(item.identity)),
    ),
  );
  for (final row in step.prerequisites) {
    if (row['status'] != 'missing' ||
        row['resolution'] == 'reference_only' ||
        !['government_id', 'document'].contains(row['type'])) {
      continue;
    }
    final identity = '${row['type']}:${row['id']}';
    if (completed.contains(identity)) continue;
    waiting.addAll(
      steps.where((item) => item.isActionable && item.identity == identity),
    );
  }
  return waiting;
}

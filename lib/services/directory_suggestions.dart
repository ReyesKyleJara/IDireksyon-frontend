import '../models/government_id.dart';
import 'checklist_readiness_summary.dart';
import 'requirement_readiness.dart';

/// "Suggested for You" selection shared by the ID Directory and Home.
/// Moved unchanged out of the Directory screen, so both show the same picks.

bool isSupportedRecord(GovernmentIdDetails record) =>
    !record.isInformational &&
    [
      'available',
      'limited_conditional',
    ].contains(record.applicationAvailability);

/// All supported guided catalog records that the resident does not own.
List<GovernmentIdDetails> suggestionCandidates(
  List<GovernmentIdDetails> records,
  RequirementReadiness? inventory,
) {
  final result = <GovernmentIdDetails>[];
  for (final record in records) {
    if (!['government_id', 'document'].contains(record.recordType) ||
        !isSupportedRecord(record) ||
        record.guidanceMode != 'guided') {
      continue;
    }
    final owned = record.recordType == 'document'
        ? inventory?.documents
        : inventory?.governmentIds;
    if (owned?.contains(record.id) == true) continue;
    result.add(record);
  }
  result.sort((a, b) {
    final name = a.name.toLowerCase().compareTo(b.name.toLowerCase());
    if (name != 0) return name;
    final type = a.recordType.compareTo(b.recordType);
    return type != 0 ? type : a.id.compareTo(b.id);
  });
  return result;
}

/// Presentation summary of the same group/way inventory completion used in
/// RequirementsTab. This never infers applicability or evaluates eligibility.
ChecklistReadinessSummary? suggestionReadiness(
  GovernmentIdDetails record,
  GovernmentIdDetails? detail,
  RequirementReadiness? inventory,
) {
  if (inventory == null ||
      detail == null ||
      !isSupportedRecord(record) ||
      !isSupportedRecord(detail) ||
      detail.guidanceMode != 'guided') {
    return null;
  }
  final owned = record.recordType == 'document'
      ? inventory.documents
      : inventory.governmentIds;
  if (owned.contains(record.id)) return null;
  return summarizeChecklistReadiness(record, detail, inventory);
}

/// Records with a readiness summary, most complete first, then by name.
List<GovernmentIdDetails> rankedSuggestions(
  Iterable<GovernmentIdDetails> records,
  ChecklistReadinessSummary? Function(GovernmentIdDetails) readiness,
) => records.where((r) => readiness(r) != null).toList()
  ..sort((a, b) {
    final score = readiness(b)!.completion.compareTo(readiness(a)!.completion);
    if (score != 0) return score;
    final name = a.name.toLowerCase().compareTo(b.name.toLowerCase());
    if (name != 0) return name;
    final type = a.recordType.compareTo(b.recordType);
    return type != 0 ? type : a.id.compareTo(b.id);
  });

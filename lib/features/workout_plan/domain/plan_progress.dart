import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:deepfitness/core/models/assigned_plan.dart';
import 'package:deepfitness/core/models/base_fields.dart';
import 'package:deepfitness/core/repositories/repository_failure.dart';

/// Why recording an exercise was refused, checked inside the transaction
/// against what Firestore holds at that moment, not what the screen showed.
///
/// Returns null when the record may go ahead. Kept free of Firestore so the
/// guard is testable on its own.
RepositoryFailure? checkRecordable({
  required AssignedPlan live,
  required int exerciseIndex,
  required String exerciseId,
  required bool progressExists,
  DateTime? now,
}) {
  if (live.base.isDeleted ||
      live.status == AssignedPlanStatus.cancelled ||
      live.isComplete) {
    return const RepositoryFailure(
      FailureKind.conflict,
      'This plan is no longer active.',
    );
  }
  if (live.isCompletedOn(now)) {
    return const RepositoryFailure(
      FailureKind.conflict,
      "Today's scheduled workout is already logged.",
    );
  }
  if (progressExists || exerciseIndex < live.currentIndex) {
    return const RepositoryFailure(
      FailureKind.conflict,
      'This exercise is already recorded.',
    );
  }
  if (exerciseIndex > live.currentIndex) {
    return const RepositoryFailure(
      FailureKind.conflict,
      'Finish the exercises before this one first.',
    );
  }
  final atIndex = live.exercises[exerciseIndex].exerciseId;
  if (atIndex != exerciseId) {
    return const RepositoryFailure(
      FailureKind.conflict,
      'This plan changed. Go back and open it again.',
    );
  }
  return null;
}

/// The per-exercise record under `assigned_plans/{id}/progress/{index}`.
///
/// The document id is the decimal string of [exerciseIndex], which the
/// rules check. Reports never read this; it is the plan screen's record.
Map<String, Object?> progressDocument({
  required String memberId,
  required int exerciseIndex,
  required PlanExercise exercise,
  required bool skipped,
  required int setsDone,
  required int repsDone,
  String? skipReason,
  String? skipNote,
  String? scheduledDateKey,
}) {
  return {
    'memberId': memberId,
    'exerciseIndex': exerciseIndex,
    'exerciseId': exercise.exerciseId,
    'exerciseName': exercise.name,
    'outcome': skipped ? 'skipped' : 'completed',
    'setsDone': skipped ? 0 : setsDone,
    'repsDone': skipped ? 0 : repsDone,
    'note': exercise.note,
    'skipReason': skipped ? skipReason : null,
    'skipNote': skipped ? skipNote : null,
    if (scheduledDateKey != null && scheduledDateKey.isNotEmpty)
      'scheduledDateKey': scheduledDateKey,
    'completedAt': FieldValue.serverTimestamp(),
    ...BaseFields.onCreate(createdBy: memberId),
  };
}

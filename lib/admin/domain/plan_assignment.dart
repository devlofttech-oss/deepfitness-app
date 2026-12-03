import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:deepfitness/core/models/assigned_plan.dart';
import 'package:deepfitness/core/models/base_fields.dart';
import 'package:deepfitness/core/models/exercise.dart';
import 'package:deepfitness/core/models/workout_plan.dart';

/// Most members one assign call writes: one batch, one write each, well
/// under Firestore's 500-write limit.
const int kMaxAssignMembers = 100;

/// Turns a plan template plus the library into the snapshot stored on an
/// assignment.
///
/// Pulled out of the repository so the things that can go wrong here are
/// testable: the order must follow the plan, because it is what the
/// member's unlock walks through; an item's sets, reps and note override
/// the library defaults; and an exercise deleted from the library since
/// the plan was built must drop out rather than be assigned as a blank.
List<PlanExercise> snapshotExercises({
  required WorkoutPlan plan,
  required List<Exercise> library,
}) {
  final byId = {for (final exercise in library) exercise.id: exercise};

  return [
    for (final item in plan.items)
      if (byId[item.exerciseId] case final exercise?)
        PlanExercise.snapshot(exercise, item: item),
  ];
}

/// The `assigned_plans` documents for assigning [plan] to [memberIds].
///
/// The snapshot is built once and shared, so every member gets the same
/// exercises; each document is its own progress state. Duplicate ids are
/// dropped so one member is not assigned the plan twice by one call.
List<Map<String, Object?>> assignmentDocuments({
  required WorkoutPlan plan,
  required List<Exercise> library,
  required List<String> memberIds,
  required String authorId,
}) {
  final members = {
    for (final id in memberIds)
      if (id.trim().isNotEmpty) id.trim(),
  }.toList(growable: false);

  if (members.isEmpty) {
    throw ArgumentError('Pick at least one member.');
  }
  if (members.length > kMaxAssignMembers) {
    throw ArgumentError(
      'Assign to at most $kMaxAssignMembers members at a time.',
    );
  }

  final snapshot = snapshotExercises(
    plan: plan,
    library: library,
  ).map((exercise) => exercise.toMap()).toList(growable: false);

  return [
    for (final memberId in members)
      {
        'memberId': memberId,
        'planId': plan.id,
        'title': plan.title,
        'exercises': snapshot,
        'currentIndex': 0,
        'status': AssignedPlanStatus.active.name,
        'assignedAt': FieldValue.serverTimestamp(),
        'assignedBy': authorId,
        ...BaseFields.onCreate(createdBy: authorId),
      },
  ];
}

/// The plan a "Duplicate" writes: same exercises, `Copy of` title.
///
/// Plans saved before items existed hold only `exerciseRefs`, which read
/// as items with no sets or reps. The copy fills those in from the
/// library defaults, the same values an assignment would snapshot, so the
/// copy is a complete modern plan. An exercise no longer in the library
/// is kept as it was rather than dropped: duplicating must never lose an
/// exercise the original still lists. No assignments are copied.
WorkoutPlan duplicatePlanFrom({
  required WorkoutPlan plan,
  required List<Exercise> library,
}) {
  final byId = {for (final exercise in library) exercise.id: exercise};

  return WorkoutPlan(
    base: const BaseFields(id: ''),
    title: 'Copy of ${plan.title}',
    description: plan.description,
    items: [
      for (final item in plan.items)
        PlanItem(
          exerciseId: item.exerciseId,
          sets: item.sets ?? byId[item.exerciseId]?.defaultSets,
          reps: item.reps ?? byId[item.exerciseId]?.defaultReps,
          note: item.note,
        ),
    ],
  );
}

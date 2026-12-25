import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:deepfitness/core/models/assigned_plan.dart';
import 'package:deepfitness/core/models/base_fields.dart';
import 'package:deepfitness/core/models/exercise.dart';
import 'package:deepfitness/core/models/workout_plan.dart';
import 'package:deepfitness/core/models/workout_schedule.dart';

/// Most members one assign call writes: one batch, one write each, well
/// under Firestore's 500-write limit.
const int kMaxAssignMembers = 100;

/// The template shape of a plan already assigned, so the plan builder can
/// edit that member's copy. The id stays the original template id.
WorkoutPlan templateFromAssignment(AssignedPlan plan) {
  return WorkoutPlan(
    base: BaseFields(id: plan.planId),
    title: plan.title,
    category: plan.category,
    weeks: plan.weeks,
    items: [
      for (final exercise in plan.exercises)
        PlanItem(
          exerciseId: exercise.exerciseId,
          sets: exercise.sets,
          reps: exercise.reps,
          note: exercise.note,
          week: exercise.week,
          day: exercise.day,
          dayTitle: exercise.dayTitle,
          targetWeightKg: exercise.targetWeightKg,
          restSeconds: exercise.restSeconds,
          setTargets: exercise.setTargets,
        ),
    ],
  );
}

/// Exercises to store when an assigned plan is edited.
///
/// Library exercises are snapshotted again so a renamed move picks up its
/// new name. An exercise the builder still lists, but that has since left
/// the library, keeps the copy the member already has.
List<PlanExercise> exercisesForAssignmentUpdate({
  required WorkoutPlan edited,
  required List<Exercise> library,
  required List<PlanExercise> previous,
}) {
  final byId = {for (final exercise in library) exercise.id: exercise};
  final previousById = {
    for (final exercise in previous) exercise.exerciseId: exercise,
  };
  return [
    for (final item in edited.items)
      if (byId[item.exerciseId] case final exercise?)
        PlanExercise.snapshot(exercise, item: item)
      else
        ?previousById[item.exerciseId],
  ];
}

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

/// The last day of a block of [weeks] weeks that starts on [start]: the
/// start day counts as day 1, so a one-week plan begun on a Monday ends on
/// Sunday. Shown to the member as "ends 4 January"; nothing locks on it.
DateTime planEndsAt(DateTime start, int weeks) =>
    start.add(Duration(days: 7 * (weeks < 1 ? 1 : weeks) - 1));

/// The `assigned_plans` documents for assigning [plan] to [memberIds].
///
/// The snapshot is built once and shared, so every member gets the same
/// exercises; each document is its own progress state. Duplicate ids are
/// dropped so one member is not assigned the plan twice by one call.
///
/// [coachId] is the staff account the members see the plan from; the
/// `onAssignedPlanCreated` trigger makes it the member's trainer. It falls
/// back to [authorId] there when absent.
List<Map<String, Object?>> assignmentDocuments({
  required WorkoutPlan plan,
  required List<Exercise> library,
  required List<String> memberIds,
  required String authorId,
  String? assignedByName,
  String? coachId,
  DateTime? startedAt,
  DateTime? endsAt,
  WorkoutSchedule? schedule,
  String? category,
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
  if (snapshot.isEmpty) {
    throw ArgumentError(
      'None of this plan\'s exercises are in the library, so it cannot be assigned.',
    );
  }
  final effectiveCategory = (category ?? plan.category).trim();
  final effectiveStart = schedule?.startDate ?? startedAt;
  final effectiveEnd = schedule?.endDate ?? endsAt;

  return [
    for (final memberId in members)
      {
        'memberId': memberId,
        'planId': plan.id,
        'title': plan.title,
        if (effectiveCategory.isNotEmpty) 'category': effectiveCategory,
        'weeks': plan.weeks,
        'exercises': snapshot,
        'currentIndex': 0,
        'status': AssignedPlanStatus.active.name,
        'assignedAt': FieldValue.serverTimestamp(),
        'assignedBy': authorId,
        if (assignedByName != null && assignedByName.isNotEmpty)
          'assignedByName': assignedByName,
        if (coachId != null && coachId.trim().isNotEmpty)
          'coachId': coachId.trim(),
        if (effectiveStart != null)
          'startedAt': Timestamp.fromDate(effectiveStart),
        if (effectiveEnd != null) 'endsAt': Timestamp.fromDate(effectiveEnd),
        if (schedule != null) 'schedule': schedule.toMap(),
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
    category: plan.category,
    weeks: plan.weeks,
    items: [
      for (final item in plan.items)
        PlanItem(
          exerciseId: item.exerciseId,
          sets: item.sets ?? byId[item.exerciseId]?.defaultSets,
          reps: item.reps ?? byId[item.exerciseId]?.defaultReps,
          note: item.note,
          week: item.week,
          day: item.day,
          dayTitle: item.dayTitle,
          targetWeightKg: item.targetWeightKg,
          restSeconds: item.restSeconds,
          setTargets: item.setTargets,
        ),
    ],
  );
}

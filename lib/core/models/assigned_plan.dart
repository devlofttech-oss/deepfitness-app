import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:deepfitness/core/models/base_fields.dart';
import 'package:deepfitness/core/models/exercise.dart';
import 'package:deepfitness/core/models/workout_plan.dart';

/// Where an assignment stands.
enum AssignedPlanStatus {
  active,
  completed,
  cancelled;

  static AssignedPlanStatus fromName(Object? value) {
    return AssignedPlanStatus.values.firstWhere(
      (status) => status.name == value,
      orElse: () => AssignedPlanStatus.active,
    );
  }
}

/// How a member left an exercise behind.
enum ExerciseOutcome { pending, completed, skipped }

/// One exercise as it was at the moment the plan was assigned.
///
/// This is a copy, not a reference. An admin editing "Squat" in the library
/// must not retroactively change what a member already did.
class PlanExercise {
  const PlanExercise({
    required this.exerciseId,
    required this.name,
    this.description = '',
    this.muscleGroup = '',
    this.photoUrl,
    this.videoUrl,
    this.posterUrl,
    this.sets = 3,
    this.reps = 10,
    this.note = '',
    this.instructions = const [],
  });

  factory PlanExercise.fromMap(Map<String, dynamic> data) {
    return PlanExercise(
      exerciseId: (data['exerciseId'] as String?) ?? '',
      name: (data['name'] as String?) ?? '',
      description: (data['description'] as String?) ?? '',
      muscleGroup: (data['muscleGroup'] as String?) ?? '',
      photoUrl: data['photoUrl'] as String?,
      videoUrl: data['videoUrl'] as String?,
      posterUrl: data['posterUrl'] as String?,
      sets: readInt(data['sets'], 3),
      reps: readInt(data['reps'], 10),
      note: (data['note'] as String?) ?? '',
      instructions: readStringList(data['instructions']),
    );
  }

  /// Takes the snapshot from a library exercise at assignment time.
  ///
  /// The plan [item]'s sets, reps and note win over the library defaults.
  /// Everything is copied, so a later edit to the template or the library
  /// never reaches an assignment already issued.
  factory PlanExercise.snapshot(Exercise exercise, {PlanItem? item}) {
    return PlanExercise(
      exerciseId: exercise.id,
      name: exercise.name,
      description: exercise.description,
      muscleGroup: exercise.muscleGroup,
      photoUrl: exercise.photoUrls.isEmpty ? null : exercise.photoUrls.first,
      videoUrl: exercise.videoUrl,
      posterUrl: exercise.posterUrl,
      sets: item?.sets ?? exercise.defaultSets,
      reps: item?.reps ?? exercise.defaultReps,
      note: item?.note ?? '',
      instructions: exercise.instructions,
    );
  }

  final String exerciseId;
  final String name;
  final String description;
  final String muscleGroup;
  final String? photoUrl;

  /// Copied at assignment time like everything else here, so a member's
  /// plan keeps playing the demonstration they were given even if the
  /// library entry is later re-imported or retired.
  final String? videoUrl;
  final String? posterUrl;

  final int sets;
  final int reps;

  /// The trainer's note for this exercise in this plan. Empty when none.
  final String note;

  /// How to do it, step by step, as the library had it when assigned.
  final List<String> instructions;

  /// The still to show before anything plays. A hand-uploaded photo wins
  /// over the pack's poster, as it does in the library.
  String? get stillUrl => photoUrl ?? posterUrl;

  Map<String, Object?> toMap() => {
    'exerciseId': exerciseId,
    'name': name,
    'description': description,
    'muscleGroup': muscleGroup,
    'photoUrl': photoUrl,
    'videoUrl': videoUrl,
    'posterUrl': posterUrl,
    'sets': sets,
    'reps': reps,
    'note': note,
    'instructions': instructions,
  };
}

/// A plan assigned to one member: the snapshot, and how far through it
/// they are.
class AssignedPlan {
  const AssignedPlan({
    required this.base,
    required this.memberId,
    required this.planId,
    required this.title,
    required this.exercises,
    required this.currentIndex,
    required this.status,
    this.assignedAt,
  });

  factory AssignedPlan.fromFirestore(
    DocumentSnapshot<Map<String, dynamic>> snapshot,
    SnapshotOptions? _,
  ) {
    return AssignedPlan.fromMap(
      snapshot.data() ?? const <String, dynamic>{},
      snapshot.id,
    );
  }

  /// Builds a plan from a plain document map.
  ///
  /// Separate from [fromFirestore] so the parsing can be tested against the
  /// shapes documents actually arrive in, without standing up a snapshot.
  factory AssignedPlan.fromMap(Map<String, dynamic> data, String id) {
    final raw = data['exercises'];
    return AssignedPlan(
      base: BaseFields.fromMap(id, data),
      memberId: (data['memberId'] as String?) ?? '',
      planId: (data['planId'] as String?) ?? '',
      title: (data['title'] as String?) ?? '',
      exercises: raw is Iterable
          ? raw
                .whereType<Map<String, dynamic>>()
                .map(PlanExercise.fromMap)
                .toList(growable: false)
          : const [],
      currentIndex: readInt(data['currentIndex'], 0),
      status: AssignedPlanStatus.fromName(data['status']),
      assignedAt: readTimestamp(data['assignedAt']),
    );
  }

  final BaseFields base;
  final String memberId;
  final String planId;
  final String title;
  final List<PlanExercise> exercises;

  /// How far the unlock has advanced. Everything below it is done or
  /// skipped; the exercise at it is the one to do now.
  final int currentIndex;

  final AssignedPlanStatus status;
  final DateTime? assignedAt;

  String get id => base.id;

  bool get isEmpty => exercises.isEmpty;

  bool get isComplete =>
      status == AssignedPlanStatus.completed ||
      (exercises.isNotEmpty && currentIndex >= exercises.length);

  /// The exercise the member should do now, or null once the plan is done.
  PlanExercise? get currentExercise =>
      isComplete || isEmpty ? null : exercises[currentIndex];

  /// Whether the exercise at [index] is still locked.
  ///
  /// This is the whole unlock rule: an exercise opens only when every one
  /// before it has been completed or skipped. It is a comparison against
  /// stored progress, not a daily reset, so it survives closing the app.
  bool isLocked(int index) => index > currentIndex;

  /// How the member left the exercise at [index].
  ///
  /// The document stores progress as a single index, so anything below it
  /// is finished; whether it was completed or skipped lives in the
  /// completion log, not here.
  ExerciseOutcome outcomeAt(int index) => index < currentIndex
      ? ExerciseOutcome.completed
      : ExerciseOutcome.pending;

  /// Fraction of the plan behind the member, for a progress indicator.
  double get progress {
    if (exercises.isEmpty) return 0;
    final done = currentIndex.clamp(0, exercises.length);
    return done / exercises.length;
  }

  /// The fields written when the unlock advances.
  ///
  /// Only these three keys change, which is exactly what the security rule
  /// on `assigned_plans` permits a member to write.
  Map<String, Object?> advanceUpdate() {
    final next = currentIndex + 1;
    return {
      'currentIndex': next,
      'status': next >= exercises.length
          ? AssignedPlanStatus.completed.name
          : AssignedPlanStatus.active.name,
      'updatedAt': FieldValue.serverTimestamp(),
    };
  }
}

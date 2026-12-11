import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:deepfitness/core/models/base_fields.dart';
import 'package:deepfitness/core/models/exercise.dart';
import 'package:deepfitness/core/models/workout_plan.dart';
import 'package:deepfitness/core/models/workout_schedule.dart';
import 'package:deepfitness/core/utils/ist_time.dart';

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

/// One day inside an assigned plan, grouped from consecutive exercises that
/// share `(week, day)`.
class PlanDayGroup {
  const PlanDayGroup({
    required this.week,
    required this.day,
    required this.title,
    required this.startIndex,
    required this.endIndex,
    required this.exercises,
    required this.currentIndex,
    required this.planCompleted,
  });

  final int week;
  final int day;
  final String title;
  final int startIndex;
  final int endIndex;
  final List<PlanExercise> exercises;
  final int currentIndex;
  final bool planCompleted;

  bool get isDone => planCompleted || currentIndex > endIndex;
  bool get isLocked => !planCompleted && currentIndex < startIndex;
  bool get isCurrent => !isDone && !isLocked;

  int get completedCount =>
      planCompleted ? exercises.length : (currentIndex - startIndex).clamp(0, exercises.length);

  /// Rough length of this day in minutes, from the plan itself: every set
  /// counts [secondsPerSet] of work plus its rest, rounded up to 5 minutes.
  /// An estimate for a label, never stored.
  int get estimatedMinutes {
    const secondsPerSet = 45;
    var seconds = 0;
    for (final exercise in exercises) {
      for (final target in exercise.effectiveSetTargets) {
        seconds += secondsPerSet + (target.restSeconds ?? exercise.restSeconds);
      }
    }
    final minutes = (seconds / 60).ceil();
    return minutes <= 0 ? 0 : ((minutes + 4) ~/ 5) * 5;
  }
}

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
    this.week = 1,
    this.day = 1,
    this.dayTitle = '',
    this.targetWeightKg,
    this.restSeconds = 60,
    this.equipment = '',
    this.difficulty = '',
    this.setTargets = const [],
  });

  factory PlanExercise.fromMap(Map<String, dynamic> data) {
    final rawWeight = data['targetWeightKg'];
    final rawTargets = data['setTargets'];
    final week = readInt(data['week'], 1);
    final day = readInt(data['day'], 1);
    final rest = readInt(data['restSeconds'], 60);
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
      week: week < 1 ? 1 : week,
      day: day < 1 ? 1 : day,
      dayTitle: (data['dayTitle'] as String?) ?? '',
      targetWeightKg: rawWeight == null ? null : readDouble(rawWeight, 0),
      restSeconds: rest < 0 ? 0 : rest,
      equipment: (data['equipment'] as String?) ?? '',
      difficulty: (data['difficulty'] as String?) ?? '',
      setTargets: rawTargets is Iterable
          ? rawTargets
                .whereType<Map<String, dynamic>>()
                .map(SetTarget.fromMap)
                .toList(growable: false)
          : const [],
    );
  }

  /// Takes the snapshot from a library exercise at assignment time.
  ///
  /// The plan [item]'s sets, reps, targets and note win over the library defaults.
  /// Everything is copied, so a later edit to the template or the library
  /// never reaches an assignment already issued.
  factory PlanExercise.snapshot(Exercise exercise, {PlanItem? item}) {
    final sets = item?.sets ?? exercise.defaultSets;
    final reps = item?.reps ?? exercise.defaultReps;
    return PlanExercise(
      exerciseId: exercise.id,
      name: exercise.name,
      description: exercise.description,
      muscleGroup: exercise.muscleGroup,
      photoUrl: exercise.photoUrls.isEmpty ? null : exercise.photoUrls.first,
      videoUrl: exercise.videoUrl,
      posterUrl: exercise.posterUrl,
      sets: sets,
      reps: reps,
      note: item?.note ?? '',
      instructions: exercise.instructions,
      week: item?.week ?? 1,
      day: item?.day ?? 1,
      dayTitle: item?.dayTitle ?? '',
      targetWeightKg: item?.targetWeightKg,
      restSeconds: item?.restSeconds ?? 60,
      equipment: exercise.equipment,
      difficulty: exercise.difficulty,
      setTargets: item?.setTargets ?? const [],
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

  final int week;
  final int day;
  final String dayTitle;
  final double? targetWeightKg;
  final int restSeconds;
  final String equipment;
  final String difficulty;
  final List<SetTarget> setTargets;

  /// Per-set targets, falling back to [sets] copies of [reps] / [targetWeightKg]
  /// when the plan item did not define per-set overrides.
  List<SetTarget> get effectiveSetTargets {
    if (setTargets.isNotEmpty) return setTargets;
    return List.generate(
      sets < 1 ? 1 : sets,
      (_) => SetTarget(
        reps: reps,
        weightKg: targetWeightKg,
        restSeconds: restSeconds,
      ),
      growable: false,
    );
  }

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
    'week': week,
    'day': day,
    if (dayTitle.isNotEmpty) 'dayTitle': dayTitle,
    if (targetWeightKg != null) 'targetWeightKg': targetWeightKg,
    'restSeconds': restSeconds,
    if (equipment.isNotEmpty) 'equipment': equipment,
    if (difficulty.isNotEmpty) 'difficulty': difficulty,
    if (setTargets.isNotEmpty)
      'setTargets': [for (final target in setTargets) target.toMap()],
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
    this.weeks = 1,
    this.startedAt,
    this.endsAt,
    this.assignedBy,
    this.assignedByName,
    this.category = '',
    this.schedule,
    this.lastCompletedDateKey,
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
    final exercises = raw is Iterable
        ? raw
              .whereType<Map<String, dynamic>>()
              .map(PlanExercise.fromMap)
              .toList(growable: false)
        : const <PlanExercise>[];
    final storedWeeks = readInt(data['weeks'], 1);
    final maxItemWeek = exercises.fold<int>(
      1,
      (best, ex) => ex.week > best ? ex.week : best,
    );
    final assignedAt = readTimestamp(data['assignedAt']);
    return AssignedPlan(
      base: BaseFields.fromMap(id, data),
      memberId: (data['memberId'] as String?) ?? '',
      planId: (data['planId'] as String?) ?? '',
      title: (data['title'] as String?) ?? '',
      exercises: exercises,
      currentIndex: readInt(data['currentIndex'], 0),
      status: AssignedPlanStatus.fromName(data['status']),
      assignedAt: assignedAt,
      weeks: storedWeeks > maxItemWeek ? storedWeeks : maxItemWeek,
      startedAt: readTimestamp(data['startedAt']) ?? assignedAt,
      endsAt: readTimestamp(data['endsAt']),
      assignedBy: data['assignedBy'] as String?,
      assignedByName: data['assignedByName'] as String?,
      category: (data['category'] as String?) ?? '',
      schedule: WorkoutSchedule.maybeFromMap(data['schedule']),
      lastCompletedDateKey: data['lastCompletedDateKey'] as String?,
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
  final int weeks;
  final DateTime? startedAt;
  final DateTime? endsAt;
  final String? assignedBy;
  final String? assignedByName;
  final String category;
  final WorkoutSchedule? schedule;
  final String? lastCompletedDateKey;

  String get id => base.id;

  bool get isScheduled => schedule != null;

  bool isCompletedOn([DateTime? when]) =>
      schedule != null && lastCompletedDateKey == istDateKey(when);

  bool isScheduledToday([DateTime? when]) {
    final activeSchedule = schedule;
    if (activeSchedule == null) return !isComplete;
    return activeSchedule.isScheduledOn(when ?? DateTime.now());
  }

  List<DateTime> nextScheduledDates({DateTime? from, int limit = 5}) =>
      schedule?.nextScheduledDates(from: from, limit: limit) ?? const [];

  bool get isEmpty => exercises.isEmpty;

  bool get isComplete =>
      status == AssignedPlanStatus.completed ||
      (exercises.isNotEmpty && currentIndex >= exercises.length);

  /// The exercise the member should do now, or null once the plan is done.
  PlanExercise? get currentExercise =>
      isComplete || isEmpty ? null : exercises[currentIndex];

  /// 1-based week of the current exercise, or the final week once complete.
  int get currentWeek =>
      currentExercise?.week ?? (exercises.isEmpty ? 1 : exercises.last.week);

  /// 1-based day of the current exercise, or the final day once complete.
  int get currentDay =>
      currentExercise?.day ?? (exercises.isEmpty ? 1 : exercises.last.day);

  /// Display title of the current day (empty when none was set).
  String get currentDayTitle => currentExercise?.dayTitle ?? '';

  /// Exercises grouped into contiguous `(week, day)` workouts in snapshot order.
  List<PlanDayGroup> get dayGroups {
    if (exercises.isEmpty) return const [];
    final groups = <PlanDayGroup>[];
    var start = 0;
    for (var i = 1; i <= exercises.length; i++) {
      final atEnd = i == exercises.length;
      final split =
          atEnd ||
          exercises[i].week != exercises[start].week ||
          exercises[i].day != exercises[start].day;
      if (split) {
        final slice = exercises.sublist(start, i);
        final title = slice
            .map((e) => e.dayTitle.trim())
            .firstWhere((t) => t.isNotEmpty, orElse: () => '');
        groups.add(
          PlanDayGroup(
            week: exercises[start].week,
            day: exercises[start].day,
            title: title,
            startIndex: start,
            endIndex: i - 1,
            exercises: List.unmodifiable(slice),
            currentIndex: currentIndex,
            planCompleted: isComplete,
          ),
        );
        start = i;
      }
    }
    return List.unmodifiable(groups);
  }

  /// Whether the workout day `(week, day)` is still locked behind an earlier day.
  bool isDayLocked(int week, int day) {
    for (final group in dayGroups) {
      if (group.week == week && group.day == day) return group.isLocked;
    }
    return true;
  }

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
  /// Only keys permitted by `assigned_plans` `onlyProgressChanged()` are written.
  /// For recurring scheduled workouts, finishing the final exercise of a day
  /// wraps `currentIndex` back to 0 and stamps `lastCompletedDateKey` while
  /// keeping `status` active until `schedule.endDate` has passed.
  Map<String, Object?> advanceUpdate([DateTime? now]) {
    final next = currentIndex + 1;
    final when = now ?? DateTime.now();
    final activeSchedule = schedule;
    if (activeSchedule != null) {
      if (next >= exercises.length) {
        final dateKey = istDateKey(when);
        final finishedBlock = !activeSchedule.endDate.isAfter(istDayStart(when));
        return {
          'currentIndex': finishedBlock ? next : 0,
          'status': finishedBlock
              ? AssignedPlanStatus.completed.name
              : AssignedPlanStatus.active.name,
          'lastCompletedDateKey': dateKey,
          'updatedAt': FieldValue.serverTimestamp(),
        };
      }
      return {
        'currentIndex': next,
        'status': AssignedPlanStatus.active.name,
        'updatedAt': FieldValue.serverTimestamp(),
      };
    }
    return {
      'currentIndex': next,
      'status': next >= exercises.length
          ? AssignedPlanStatus.completed.name
          : AssignedPlanStatus.active.name,
      'updatedAt': FieldValue.serverTimestamp(),
    };
  }
}

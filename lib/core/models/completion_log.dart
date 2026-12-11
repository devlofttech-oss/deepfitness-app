import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:deepfitness/core/models/base_fields.dart';

/// One logged set inside a [CompletionLog].
class LoggedSet {
  const LoggedSet({
    required this.reps,
    this.weightKg = 0,
    this.toFailure = false,
    this.completedAt,
  });

  factory LoggedSet.fromMap(Map<String, dynamic> data) {
    return LoggedSet(
      reps: readInt(data['reps'], 0),
      weightKg: readDouble(data['weightKg'], 0),
      toFailure: (data['toFailure'] as bool?) ?? false,
      completedAt: readTimestamp(data['completedAt']),
    );
  }

  final int reps;
  final double weightKg;
  final bool toFailure;
  final DateTime? completedAt;

  double get volumeKg => reps <= 0 || weightKg <= 0 ? 0 : reps * weightKg;

  Map<String, Object?> toMap() => {
    'reps': reps,
    'weightKg': weightKg,
    if (toFailure) 'toFailure': true,
    if (completedAt != null) 'completedAt': Timestamp.fromDate(completedAt!),
  };
}

/// One exercise finished or skipped. Append-only, and the source for every
/// report: completion rate, streaks and volume all derive from these, so
/// nothing else needs its own storage.
class CompletionLog {
  const CompletionLog({
    required this.base,
    required this.memberId,
    required this.assignedPlanId,
    required this.exerciseName,
    required this.setsDone,
    required this.skipped,
    this.skipReason,
    this.completedAt,
    this.exerciseId = '',
    this.exerciseIndex,
    this.repsDone,
    this.planTitle = '',
    this.planSize,
    this.skipNote,
    this.sets = const [],
    this.volumeKg = 0,
    this.week,
    this.day,
    this.workoutSessionId,
    this.scheduledDateKey,
    this.startedAt,
    this.statsAppliedAt,
    this.isPersonalBest = false,
  });

  factory CompletionLog.fromFirestore(
    DocumentSnapshot<Map<String, dynamic>> snapshot,
    SnapshotOptions? _,
  ) {
    return CompletionLog.fromMap(
      snapshot.data() ?? const <String, dynamic>{},
      snapshot.id,
    );
  }

  factory CompletionLog.fromMap(Map<String, dynamic> data, String id) {
    final rawSets = data['sets'];
    final parsedSets = rawSets is Iterable
        ? rawSets
              .whereType<Map<String, dynamic>>()
              .map(LoggedSet.fromMap)
              .toList(growable: false)
        : const <LoggedSet>[];
    final storedVolumeKg = data['volumeKg'] == null
        ? parsedSets.fold<double>(0, (acc, s) => acc + s.volumeKg)
        : readDouble(data['volumeKg'], 0);

    return CompletionLog(
      base: BaseFields.fromMap(id, data),
      memberId: (data['memberId'] as String?) ?? '',
      assignedPlanId: (data['assignedPlanId'] as String?) ?? '',
      exerciseName: (data['exerciseName'] as String?) ?? '',
      setsDone: readInt(data['setsDone'], 0),
      skipped: (data['skipped'] as bool?) ?? false,
      skipReason: data['skipReason'] as String?,
      completedAt: readTimestamp(data['completedAt']),
      exerciseId: (data['exerciseId'] as String?) ?? '',
      exerciseIndex: data['exerciseIndex'] == null
          ? null
          : readInt(data['exerciseIndex'], 0),
      repsDone: data['repsDone'] == null ? null : readInt(data['repsDone'], 0),
      planTitle: (data['planTitle'] as String?) ?? '',
      planSize: data['planSize'] == null ? null : readInt(data['planSize'], 0),
      skipNote: data['skipNote'] as String?,
      sets: parsedSets,
      volumeKg: storedVolumeKg,
      week: data['week'] == null ? null : readInt(data['week'], 1),
      day: data['day'] == null ? null : readInt(data['day'], 1),
      workoutSessionId: data['workoutSessionId'] as String?,
      scheduledDateKey: data['scheduledDateKey'] as String?,
      startedAt: readTimestamp(data['startedAt']),
      statsAppliedAt: readTimestamp(data['statsAppliedAt']),
      isPersonalBest: (data['isPersonalBest'] as bool?) ?? false,
    );
  }

  final BaseFields base;
  final String memberId;
  final String assignedPlanId;
  final String exerciseName;
  final int setsDone;
  final bool skipped;
  final String? skipReason;
  final DateTime? completedAt;

  /// The library id from the assignment snapshot. Empty on logs written
  /// before it was recorded.
  final String exerciseId;

  /// Position in the snapshot at completion time; null on older logs.
  final int? exerciseIndex;

  /// The snapshot's rep count when completed, 0 when skipped. Null on logs
  /// written before it was recorded: they contribute no volume, and the
  /// report says so rather than guessing reps from the plan.
  final int? repsDone;

  /// Whether this log carries a rep count at all.
  bool get hasRepCount => repsDone != null;

  /// Copied from the plan, so a report does not depend on the plan
  /// document still existing.
  final String planTitle;

  /// How many exercises the assignment held when this was logged. Null on
  /// logs written before the field existed.
  final int? planSize;

  /// The member's optional words on a skip, beside the fixed reason.
  final String? skipNote;

  /// Per-set weight and rep breakdown; empty on legacy logs.
  final List<LoggedSet> sets;

  /// Total kg × reps lifted for this exercise (`0` on skips or legacy logs).
  final double volumeKg;

  final int? week;
  final int? day;
  final String? workoutSessionId;
  final String? scheduledDateKey;
  final DateTime? startedAt;

  /// Stamped by `onCompletionLogCreated` once stats/PB/badges are applied.
  final DateTime? statsAppliedAt;

  /// True when this log broke a personal best on at least one set.
  final bool isPersonalBest;

  String get id => base.id;

  /// Sets × reps. Never stored: derived when read, and 0 for a skip.
  int get volume => skipped ? 0 : setsDone * (repsDone ?? 0);

  /// Kilogram volume lifted across sets, or 0 for a skip.
  double get totalVolumeKg => skipped ? 0 : volumeKg;

  /// The document id for the log of one exercise in one assignment.
  ///
  /// Fixed rather than random, so a retried write lands on the same id;
  /// with updates denied by the rules, a second commit fails instead of
  /// counting the exercise twice. Recurring scheduled plans scope by
  /// [scheduledDateKey] (`YYYY-MM-DD`).
  static String docId({
    required String assignedPlanId,
    required int exerciseIndex,
    String? scheduledDateKey,
  }) => scheduledDateKey != null && scheduledDateKey.isNotEmpty
      ? '${assignedPlanId}_${scheduledDateKey}_$exerciseIndex'
      : '${assignedPlanId}_$exerciseIndex';

  /// The document written when an exercise is completed or skipped.
  ///
  /// `completedAt` is a server timestamp: reports are ordered and bucketed
  /// by it, and a device with the wrong clock would land in the wrong week.
  static Map<String, Object?> create({
    required String memberId,
    required String assignedPlanId,
    required String exerciseName,
    required int setsDone,
    required bool skipped,
    String? skipReason,
    String? skipNote,
    required String exerciseId,
    required int exerciseIndex,
    required int repsDone,
    required String planTitle,
    int? planSize,
    List<LoggedSet> sets = const [],
    int? week,
    int? day,
    String? workoutSessionId,
    String? scheduledDateKey,
    DateTime? startedAt,
  }) {
    final recordedSets = skipped ? const <LoggedSet>[] : sets;
    final computedVolumeKg = skipped
        ? 0.0
        : recordedSets.fold<double>(0, (acc, s) => acc + s.volumeKg);
    return {
      'memberId': memberId,
      'assignedPlanId': assignedPlanId,
      'exerciseName': exerciseName,
      'exerciseId': exerciseId,
      'exerciseIndex': exerciseIndex,
      'planTitle': planTitle,
      'setsDone': skipped ? 0 : setsDone,
      'repsDone': skipped ? 0 : repsDone,
      'skipped': skipped,
      'skipReason': ?skipReason,
      'skipNote': ?skipNote,
      'planSize': ?planSize,
      if (recordedSets.isNotEmpty)
        'sets': [for (final s in recordedSets) s.toMap()],
      'volumeKg': computedVolumeKg,
      'week': ?week,
      'day': ?day,
      'workoutSessionId': ?workoutSessionId,
      if (scheduledDateKey != null && scheduledDateKey.isNotEmpty)
        'scheduledDateKey': scheduledDateKey,
      if (startedAt != null) 'startedAt': Timestamp.fromDate(startedAt),
      'completedAt': FieldValue.serverTimestamp(),
      ...BaseFields.onCreate(createdBy: memberId),
    };
  }
}

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:deepfitness/core/models/base_fields.dart';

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
  });

  factory CompletionLog.fromFirestore(
    DocumentSnapshot<Map<String, dynamic>> snapshot,
    SnapshotOptions? _,
  ) {
    final data = snapshot.data() ?? const <String, dynamic>{};
    return CompletionLog(
      base: BaseFields.fromMap(snapshot.id, data),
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

  String get id => base.id;

  /// Sets × reps. Never stored: derived when read, and 0 for a skip.
  int get volume => skipped ? 0 : setsDone * (repsDone ?? 0);

  /// The document id for the log of one exercise in one assignment.
  ///
  /// Fixed rather than random, so a retried write lands on the same id;
  /// with updates denied by the rules, a second commit fails instead of
  /// counting the exercise twice. Older logs keep their random ids.
  static String docId({
    required String assignedPlanId,
    required int exerciseIndex,
  }) => '${assignedPlanId}_$exerciseIndex';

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
  }) {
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
      'completedAt': FieldValue.serverTimestamp(),
      ...BaseFields.onCreate(createdBy: memberId),
    };
  }
}

import 'package:deepfitness/core/models/completion_log.dart';
import 'package:deepfitness/core/repositories/base_repository.dart';
import 'package:deepfitness/features/auth/data/member_repository.dart';
import 'package:deepfitness/features/workout_report/domain/report_range.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final reportRepositoryProvider = Provider<ReportRepository>(
  (ref) => ReportRepository(ref.watch(firestoreProvider)),
);

/// Reads the completion logs a report is derived from.
class ReportRepository extends BaseRepository {
  const ReportRepository(super.firestore);

  /// Most logs one report reads.
  static const logCap = 2000;

  /// The member's logs inside [range], as a single query on `completedAt`,
  /// returned oldest first.
  ///
  /// One query, not one per day: the document asks for the range to be a
  /// single read, and the maths is then done in Dart.
  ///
  /// The query runs newest first, so if the cap is hit it is the earliest
  /// days that drop out, not the recent ones the streak depends on, and
  /// `truncated` says so. A member doing twenty exercises a day reaches
  /// the cap only after a hundred days. Uses the committed
  /// `memberId ASC, completedAt DESC` index.
  Future<({List<CompletionLog> logs, bool truncated})> logsInRange({
    required String memberId,
    required ReportRange range,
    int limit = logCap,
  }) {
    return guard(() async {
      final snapshot = await firestore
          .collection(Collections.completionLogs)
          .where('memberId', isEqualTo: memberId)
          .where('completedAt', isGreaterThanOrEqualTo: range.start)
          .where('completedAt', isLessThan: range.end)
          .orderBy('completedAt', descending: true)
          .limit(limit)
          .get();

      final logs = snapshot.docs
          .map((doc) => CompletionLog.fromFirestore(doc, null))
          .toList()
          .reversed
          .toList(growable: false);

      return (logs: logs, truncated: snapshot.docs.length >= limit);
    });
  }
}

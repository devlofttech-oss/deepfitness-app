import 'package:deepfitness/core/models/member_stats.dart';
import 'package:deepfitness/core/repositories/base_repository.dart';
import 'package:deepfitness/features/auth/data/member_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final statsRepositoryProvider = Provider<StatsRepository>(
  (ref) => StatsRepository(ref.watch(firestoreProvider)),
);

/// Reads server-computed stats (`member_stats`) and gym leaderboards.
class StatsRepository extends BaseRepository {
  const StatsRepository(super.firestore);

  static const allTimeKey = 'all_time';
  static const leaderboardCap = 100;

  /// Watches the signed-in member's own stats document.
  Stream<MemberStats> watchStats(String uid) {
    return firestore
        .collection(Collections.memberStats)
        .doc(uid)
        .snapshots()
        .map(
          (snapshot) => snapshot.exists
              ? MemberStats.fromFirestore(snapshot, null)
              : MemberStats(uid: uid),
        );
  }

  /// Watches leaderboard entries for a given `YYYY-MM` month (defaults to the
  /// current IST month) or [allTimeKey], ordered by sessions DESC then
  /// earliest timestamp achieving that count.
  Stream<List<LeaderboardEntry>> watchLeaderboard({String? monthKey}) {
    final key = monthKey ?? MemberStats.currentIstMonthKey();
    return firestore
        .collection(Collections.leaderboards)
        .doc(key)
        .collection('entries')
        .orderBy('sessions', descending: true)
        .orderBy('reachedAt')
        .limit(leaderboardCap)
        .snapshots()
        .map(
          (snapshot) => snapshot.docs
              .map((doc) => LeaderboardEntry.fromFirestore(doc, null))
              .toList(growable: false),
        );
  }

  Stream<List<LeaderboardEntry>> watchAllTimeLeaderboard() =>
      watchLeaderboard(monthKey: allTimeKey);
}

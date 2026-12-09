import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:deepfitness/core/models/base_fields.dart';
import 'package:deepfitness/core/utils/ist_time.dart';

/// Definition of an earnable badge. Mirrored from `functions/src/badges.ts`.
class BadgeDefinition {
  const BadgeDefinition({
    required this.id,
    required this.name,
    required this.note,
  });

  final String id;
  final String name;
  final String note;
}

const List<BadgeDefinition> kBadgeCatalogue = [
  BadgeDefinition(
    id: 'first_session',
    name: 'First Session',
    note: 'Logged day one',
  ),
  BadgeDefinition(
    id: 'iron_week',
    name: 'Iron Week',
    note: '4 in 7 days',
  ),
  BadgeDefinition(
    id: 'streak_10',
    name: '10 Day Streak',
    note: 'Hit 10 days',
  ),
  BadgeDefinition(
    id: 'streak_30',
    name: '30 Day Streak',
    note: 'Hit 30 days',
  ),
  BadgeDefinition(
    id: 'century',
    name: 'Century',
    note: '100 sessions',
  ),
  BadgeDefinition(
    id: 'early_riser',
    name: 'Early Riser',
    note: '5 dawn classes',
  ),
  BadgeDefinition(
    id: 'class_regular',
    name: 'Class Regular',
    note: '20 group classes',
  ),
  BadgeDefinition(
    id: 'heavy_hitter',
    name: 'Heavy Hitter',
    note: '100kg lift',
  ),
  BadgeDefinition(
    id: 'year_one',
    name: 'Year One',
    note: '12 months in',
  ),
];

/// Current personal best for a single exercise.
class PersonalBestRecord {
  const PersonalBestRecord({
    required this.exerciseId,
    required this.name,
    this.muscleGroup = '',
    this.weightKg = 0,
    this.reps = 0,
    this.volumeKg = 0,
    this.achievedAt,
  });

  factory PersonalBestRecord.fromMap(Map<String, dynamic> data) {
    return PersonalBestRecord(
      exerciseId: (data['exerciseId'] as String?) ?? '',
      name: (data['name'] as String?) ?? '',
      muscleGroup: (data['muscleGroup'] as String?) ?? '',
      weightKg: readDouble(data['weightKg'], 0),
      reps: readInt(data['reps'], 0),
      volumeKg: readDouble(data['volumeKg'], 0),
      achievedAt: readTimestamp(data['achievedAt']),
    );
  }

  final String exerciseId;
  final String name;
  final String muscleGroup;
  final double weightKg;
  final int reps;
  final double volumeKg;
  final DateTime? achievedAt;

  /// True when achieved in the current IST calendar month.
  bool isNewThisMonth([DateTime? now]) {
    final at = achievedAt;
    if (at == null) return false;
    final a = toIst(at);
    final b = toIst(now ?? DateTime.now());
    return a.year == b.year && a.month == b.month;
  }
}

/// Server-derived stats stored in `member_stats/{uid}`.
class MemberStats {
  const MemberStats({
    required this.uid,
    this.totalSessions = 0,
    this.currentStreak = 0,
    this.longestStreak = 0,
    this.lastSessionDay,
    this.monthKey = '',
    this.monthSessions = 0,
    this.totalVolumeKg = 0,
    this.personalBests = const {},
    this.badges = const {},
  });

  factory MemberStats.fromFirestore(
    DocumentSnapshot<Map<String, dynamic>> snapshot,
    SnapshotOptions? _,
  ) {
    return MemberStats.fromMap(
      snapshot.data() ?? const <String, dynamic>{},
      snapshot.id,
    );
  }

  factory MemberStats.fromMap(Map<String, dynamic> data, String uid) {
    final pbs = <String, PersonalBestRecord>{};
    final rawPbs = data['personalBests'];
    if (rawPbs is Map) {
      for (final entry in rawPbs.entries) {
        if (entry.value is Map) {
          pbs['${entry.key}'] = PersonalBestRecord.fromMap(
            Map<String, dynamic>.from(entry.value as Map),
          );
        }
      }
    }

    final badges = <String, DateTime>{};
    final rawBadges = data['badges'];
    if (rawBadges is Map) {
      for (final entry in rawBadges.entries) {
        final ts = readTimestamp(entry.value);
        if (ts != null) badges['${entry.key}'] = ts;
      }
    }

    return MemberStats(
      uid: uid,
      totalSessions: readInt(data['totalSessions'], 0),
      currentStreak: readInt(data['currentStreak'], 0),
      longestStreak: readInt(data['longestStreak'], 0),
      lastSessionDay: data['lastSessionDay'] as String?,
      monthKey: (data['monthKey'] as String?) ?? '',
      monthSessions: readInt(data['monthSessions'], 0),
      totalVolumeKg: readDouble(data['totalVolumeKg'], 0),
      personalBests: Map.unmodifiable(pbs),
      badges: Map.unmodifiable(badges),
    );
  }

  final String uid;
  final int totalSessions;
  final int currentStreak;
  final int longestStreak;
  final String? lastSessionDay;
  final String monthKey;
  final int monthSessions;
  final double totalVolumeKg;
  final Map<String, PersonalBestRecord> personalBests;
  final Map<String, DateTime> badges;

  /// Current streak adjusted for IST calendar rollover (drops to 0 if the
  /// last session was earlier than yesterday IST).
  int effectiveCurrentStreak([DateTime? now]) {
    final last = lastSessionDay;
    if (last == null || last.isEmpty || currentStreak <= 0) return 0;
    final todayIst = toIst(now ?? DateTime.now());
    final todayKey = _formatIstDay(todayIst);
    final yesterdayKey = _formatIstDay(
      todayIst.subtract(const Duration(days: 1)),
    );
    if (last == todayKey || last == yesterdayKey) return currentStreak;
    return 0;
  }

  /// Monthly sessions for the current IST month (0 if stored month is stale).
  int effectiveMonthSessions([DateTime? now]) {
    final currentMonth = currentIstMonthKey(now);
    return monthKey == currentMonth ? monthSessions : 0;
  }

  bool hasBadge(String badgeId) => badges.containsKey(badgeId);

  static String currentIstMonthKey([DateTime? now]) {
    final ist = toIst(now ?? DateTime.now());
    return '${ist.year}-${ist.month.toString().padLeft(2, '0')}';
  }

  static String _formatIstDay(DateTime ist) =>
      '${ist.year}-${ist.month.toString().padLeft(2, '0')}-${ist.day.toString().padLeft(2, '0')}';
}

/// One row on a gym leaderboard (`leaderboards/{month}/entries/{uid}`).
class LeaderboardEntry {
  const LeaderboardEntry({
    required this.uid,
    required this.displayName,
    this.trainerName = '',
    this.sessions = 0,
    this.reachedAt,
  });

  factory LeaderboardEntry.fromFirestore(
    DocumentSnapshot<Map<String, dynamic>> snapshot,
    SnapshotOptions? _,
  ) {
    return LeaderboardEntry.fromMap(
      snapshot.data() ?? const <String, dynamic>{},
      snapshot.id,
    );
  }

  factory LeaderboardEntry.fromMap(Map<String, dynamic> data, String uid) {
    return LeaderboardEntry(
      uid: uid,
      displayName: (data['displayName'] as String?) ?? 'Member',
      trainerName: (data['trainerName'] as String?) ?? '',
      sessions: readInt(data['sessions'], 0),
      reachedAt: readTimestamp(data['reachedAt']),
    );
  }

  final String uid;
  final String displayName;
  final String trainerName;
  final int sessions;
  final DateTime? reachedAt;
}

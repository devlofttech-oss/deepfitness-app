import 'package:deepfitness/core/models/member_stats.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('MemberStats & PersonalBestRecord', () {
    test('empty/missing document parses with zero defaults', () {
      final stats = MemberStats.fromMap(const {}, 'uid-1');
      expect(stats.totalSessions, 0);
      expect(stats.currentStreak, 0);
      expect(stats.longestStreak, 0);
      expect(stats.personalBests, isEmpty);
      expect(stats.badges, isEmpty);
      expect(stats.effectiveCurrentStreak(), 0);
      expect(stats.effectiveMonthSessions(), 0);
    });

    test('parses personal bests, badges, and computes active streak window', () {
      final stats = MemberStats.fromMap({
        'totalSessions': 18,
        'currentStreak': 5,
        'longestStreak': 12,
        'lastSessionDay': '2026-12-07',
        'monthKey': '2026-12',
        'monthSessions': 6,
        'totalVolumeKg': 4250.5,
        'personalBests': {
          'ex-1': {
            'exerciseId': 'ex-1',
            'name': 'Barbell Squat',
            'muscleGroup': 'Legs',
            'weightKg': 80,
            'reps': 5,
            'volumeKg': 400,
            'achievedAt': DateTime.utc(2026, 12, 2, 10),
          },
        },
        'badges': {
          'first_session': DateTime.utc(2026, 11, 1),
          'iron_week': DateTime.utc(2026, 11, 10),
        },
      }, 'uid-1');

      expect(stats.totalSessions, 18);
      expect(stats.personalBests['ex-1']?.weightKg, 80);
      expect(stats.personalBests['ex-1']?.muscleGroup, 'Legs');
      expect(
        stats.personalBests['ex-1']?.isNewThisMonth(DateTime.utc(2026, 12, 8)),
        isTrue,
      );
      expect(stats.hasBadge('iron_week'), isTrue);
      expect(stats.hasBadge('century'), isFalse);

      // Same day or yesterday IST keeps streak active; 2 days later resets to 0.
      expect(
        stats.effectiveCurrentStreak(DateTime.utc(2026, 12, 8, 6)),
        5,
      );
      expect(
        stats.effectiveCurrentStreak(DateTime.utc(2026, 12, 9, 6)),
        0,
      );
      expect(
        stats.effectiveMonthSessions(DateTime.utc(2026, 12, 8, 6)),
        6,
      );
      expect(
        stats.effectiveMonthSessions(DateTime.utc(2027, 1, 2, 6)),
        0,
      );
    });

    test('kBadgeCatalogue contains all 9 expected badges', () {
      expect(kBadgeCatalogue.map((b) => b.id).toList(), [
        'first_session',
        'iron_week',
        'streak_10',
        'streak_30',
        'century',
        'early_riser',
        'class_regular',
        'heavy_hitter',
        'year_one',
      ]);
    });

    test('LeaderboardEntry defaults displayName cleanly', () {
      final entry = LeaderboardEntry.fromMap({
        'displayName': 'Meera K.',
        'trainerName': 'Coach Reshma',
        'sessions': 26,
      }, 'u1');
      expect(entry.displayName, 'Meera K.');
      expect(entry.trainerName, 'Coach Reshma');
      expect(entry.sessions, 26);
    });
  });
}

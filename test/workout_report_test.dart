import 'package:deepfitness/core/models/base_fields.dart';
import 'package:deepfitness/core/models/completion_log.dart';
import 'package:deepfitness/features/workout_report/domain/report_range.dart';
import 'package:deepfitness/features/workout_report/domain/workout_report.dart';
import 'package:flutter_test/flutter_test.dart';

final _today = DateTime(2026, 11, 11);

CompletionLog log({
  required int daysAgo,
  bool skipped = false,
  int sets = 3,
  int? reps = 10,
  String plan = 'plan-1',
  String planTitle = 'Push day',
  String? reason,
}) {
  return CompletionLog(
    base: const BaseFields(id: 'log'),
    memberId: 'member-1',
    assignedPlanId: plan,
    planTitle: planTitle,
    exerciseName: 'Squat',
    setsDone: skipped ? 0 : sets,
    repsDone: skipped ? 0 : reps,
    skipped: skipped,
    skipReason: reason,
    completedAt: _today
        .subtract(Duration(days: daysAgo))
        .add(const Duration(hours: 10)),
  );
}

WorkoutReport report(List<CompletionLog> logs, {bool truncated = false}) {
  return WorkoutReport.from(
    range: ReportRange.week(_today),
    logs: logs,
    today: _today,
    truncated: truncated,
  );
}

void main() {
  group('ReportRange', () {
    test('a week covers seven whole days ending tonight', () {
      final range = ReportRange.week(_today);
      expect(range.days, 7);
      expect(range.start, DateTime(2026, 11, 5));
      expect(range.end, DateTime(2026, 11, 12));
    });

    test('a month covers thirty days', () {
      expect(ReportRange.month(_today).days, 30);
    });

    test('a custom range includes both end dates', () {
      final range = ReportRange.custom(
        from: DateTime(2026, 11, 1),
        to: DateTime(2026, 11, 3),
      );
      expect(range.days, 3);
    });

    test('a custom range given backwards is put in order', () {
      final range = ReportRange.custom(
        from: DateTime(2026, 11, 3),
        to: DateTime(2026, 11, 1),
      );
      expect(range.start, DateTime(2026, 11, 1));
      expect(range.days, 3);
    });
  });

  group('completion rate', () {
    test('is completed over everything logged', () {
      final result = report([
        log(daysAgo: 0),
        log(daysAgo: 0),
        log(daysAgo: 0, skipped: true),
      ]);
      expect(result.completed, 2);
      expect(result.skipped, 1);
      expect(result.completionRate, closeTo(2 / 3, 0.0001));
    });

    test('is zero, not a crash, when nothing is logged', () {
      final result = report([]);
      expect(result.completionRate, 0);
      expect(result.isEmpty, isTrue);
    });

    test('a skip contributes no sets', () {
      final result = report([log(daysAgo: 0, skipped: true, sets: 5)]);
      expect(result.totalSets, 0);
    });
  });

  group('sets completed', () {
    test('sums the sets across the window', () {
      final result = report([
        log(daysAgo: 0, sets: 3),
        log(daysAgo: 1, sets: 4),
      ]);
      expect(result.totalSets, 7);
    });
  });

  group('streaks', () {
    test('counts back from today', () {
      final result = report([
        log(daysAgo: 0),
        log(daysAgo: 1),
        log(daysAgo: 2),
      ]);
      expect(result.currentStreak, 3);
    });

    test('a day off breaks the run', () {
      final result = report([
        log(daysAgo: 0),
        log(daysAgo: 2),
        log(daysAgo: 3),
      ]);
      expect(result.currentStreak, 1);
      expect(result.longestStreak, 2);
    });

    test('a streak ending yesterday still counts while today is young', () {
      // Checking the streak before this evening's session must not read
      // as zero, or the number would flicker through every day.
      final result = report([log(daysAgo: 1), log(daysAgo: 2)]);
      expect(result.currentStreak, 2);
    });

    test('nothing in the last two days is no current streak', () {
      final result = report([log(daysAgo: 3), log(daysAgo: 4)]);
      expect(result.currentStreak, 0);
      expect(result.longestStreak, 2);
    });

    test('several logs on one day count as one day', () {
      final result = report([
        log(daysAgo: 0),
        log(daysAgo: 0),
        log(daysAgo: 0),
      ]);
      expect(result.currentStreak, 1);
    });

    test('a day with only skips is not a streak day', () {
      // Inverted from the old behaviour: skipping is not training, so a
      // day of nothing but skips neither starts nor extends a streak.
      final result = report([log(daysAgo: 0, skipped: true, reason: 'Injury')]);
      expect(result.currentStreak, 0);
      expect(result.longestStreak, 0);
      expect(result.activeDays, 0);
    });

    test('a day with only skips breaks the run', () {
      final result = report([
        log(daysAgo: 0),
        log(daysAgo: 1, skipped: true, reason: 'Injury'),
        log(daysAgo: 2),
        log(daysAgo: 3),
      ]);
      expect(result.currentStreak, 1);
      expect(result.longestStreak, 2);
    });

    test('a day with a skip and a completion still counts', () {
      final result = report([
        log(daysAgo: 0),
        log(daysAgo: 1, skipped: true, reason: 'Injury'),
        log(daysAgo: 1),
      ]);
      expect(result.currentStreak, 2);
    });
  });

  group('daily series', () {
    test('has one entry per day in the range, including empty days', () {
      final result = report([log(daysAgo: 0, sets: 3)]);
      expect(result.daily.length, 7);
      expect(result.daily.where((day) => day.hasActivity).length, 1);
      expect(result.daily.last.sets, 3);
    });

    test('is in date order, oldest first', () {
      final result = report([]);
      expect(result.daily.first.day.isBefore(result.daily.last.day), isTrue);
    });

    test('counts active days', () {
      final result = report([log(daysAgo: 0), log(daysAgo: 3)]);
      expect(result.activeDays, 2);
    });
  });

  group('defensive reads', () {
    test('a log whose server timestamp has not landed is left out', () {
      // completedAt is null for the moment between the write and the
      // server stamping it; it cannot be placed on a day.
      final pending = CompletionLog(
        base: const BaseFields(id: 'pending'),
        memberId: 'member-1',
        assignedPlanId: 'plan-1',
        exerciseName: 'Squat',
        setsDone: 3,
        skipped: false,
      );
      final result = report([pending, log(daysAgo: 0)]);
      expect(result.completed, 1);
    });
  });

  group('per-plan completion', () {
    test('two plans in one range produce two rates', () {
      final result = report([
        log(daysAgo: 0, plan: 'a', planTitle: 'Push day'),
        log(daysAgo: 0, plan: 'a', planTitle: 'Push day'),
        log(daysAgo: 0, plan: 'a', planTitle: 'Push day', skipped: true),
        log(daysAgo: 1, plan: 'b', planTitle: 'Leg day', skipped: true),
      ]);

      expect(result.perPlan.length, 2);
      final push = result.perPlan.firstWhere((p) => p.assignedPlanId == 'a');
      final legs = result.perPlan.firstWhere((p) => p.assignedPlanId == 'b');
      expect(push.title, 'Push day');
      expect(push.rate, closeTo(2 / 3, 0.0001));
      expect(legs.title, 'Leg day');
      expect(legs.rate, 0);
    });

    test('a log with no plan title is labelled with the plan id', () {
      final result = report([log(daysAgo: 0, plan: 'old-plan', planTitle: '')]);
      expect(result.perPlan.single.title, 'old-plan');
    });

    test('plans with nothing logged in range are not listed', () {
      expect(report([]).perPlan, isEmpty);
    });
  });

  group('volume', () {
    test('is sets × reps over completed logs, matching a hand count', () {
      final result = report([
        log(daysAgo: 0, sets: 3, reps: 8), // 24
        log(daysAgo: 1, sets: 4, reps: 10), // 40
        log(daysAgo: 1, skipped: true, reason: 'Injury'), // 0
      ]);
      expect(result.volume, 64);
      expect(result.missingRepCounts, isFalse);
      expect(result.daily.last.volume, 24);
    });

    test(
      'a log without a rep count adds nothing, does not throw, and is flagged',
      () {
        final result = report([
          log(daysAgo: 0, sets: 3, reps: null),
          log(daysAgo: 0, sets: 2, reps: 5),
        ]);
        expect(result.volume, 10);
        expect(result.missingRepCounts, isTrue);
      },
    );
  });

  group('skips by reason', () {
    test('groups skips by their reason, blank ones as Unspecified', () {
      final result = report([
        log(daysAgo: 0, skipped: true, reason: 'Equipment was busy'),
        log(daysAgo: 1, skipped: true, reason: 'Equipment was busy'),
        log(daysAgo: 1, skipped: true, reason: '  '),
        log(daysAgo: 2, skipped: true),
        log(daysAgo: 2),
      ]);
      expect(result.skipsByReason, {
        'Equipment was busy': 2,
        kUnspecifiedSkipReason: 2,
      });
    });
  });

  group('consistency', () {
    test('is days with a completion over the days in the range', () {
      final result = report([
        log(daysAgo: 0),
        log(daysAgo: 0),
        log(daysAgo: 3),
        log(daysAgo: 4, skipped: true, reason: 'Injury'),
      ]);
      expect(result.consistency, closeTo(2 / 7, 0.0001));
    });

    test('is zero for an empty range', () {
      expect(report([]).consistency, 0);
    });

    test('a cut-short query measures only the days the logs cover', () {
      // Logs from two days ago to today: three days measured, two active.
      final result = report([
        log(daysAgo: 2),
        log(daysAgo: 0),
      ], truncated: true);
      expect(result.truncated, isTrue);
      expect(result.consistency, closeTo(2 / 3, 0.0001));
    });
  });
}

import 'package:deepfitness/core/models/base_fields.dart';
import 'package:deepfitness/core/models/member.dart';
import 'package:deepfitness/core/models/member_stats.dart';
import 'package:deepfitness/core/models/progress_items.dart';
import 'package:deepfitness/core/widgets/v2/bottom_nav.dart';
import 'package:deepfitness/features/progress/domain/progress_copy.dart';
import 'package:deepfitness/features/workout_report/domain/report_range.dart';
import 'package:deepfitness/features/workout_report/domain/workout_report.dart';
import 'package:flutter_test/flutter_test.dart';

Measurement weighIn(double kg, DateTime at) => Measurement(
  id: '$at',
  memberId: 'm1',
  weightKg: kg,
  measuredAt: at,
  base: BaseFields(id: '$at'),
);

// 06:30 UTC is noon in Mysore, so each lands on the IST day it names.
DateTime ist(int y, int m, int d) => DateTime.utc(y, m, d, 6, 30);

void main() {
  test('ordinals read as English', () {
    expect(ordinal(1), '1st');
    expect(ordinal(2), '2nd');
    expect(ordinal(3), '3rd');
    expect(ordinal(7), '7th');
    expect(ordinal(11), '11th');
    expect(ordinal(22), '22nd');
    expect(ordinalWord(5), 'fifth');
    expect(ordinalWord(14), '14th');
  });

  test('the report header names the dates and the day count', () {
    expect(
      rangeSpanLabel(ReportRange.week(DateTime(2026, 12, 7))),
      '1 – 7 December · 7 days',
    );
    expect(
      rangeSpanLabel(ReportRange.month(DateTime(2026, 12, 9))),
      '10 November – 9 December · 30 days',
    );
  });

  test('a week of volume is a bar a day, the heaviest day full height', () {
    final range = ReportRange.week(DateTime(2026, 12, 7)); // Tue 1 – Mon 7
    final daily = [
      for (var i = 0; i < 7; i++)
        DailyActivity(
          day: range.start.add(Duration(days: i)),
          completed: 1,
          skipped: 0,
          sets: 3,
          volumeKg: i == 2 ? 1200 : 600,
        ),
    ];
    final bars = volumeBars(daily, WeightUnit.kg);
    expect(bars.map((b) => b.label).join(), 'TWTFSSM');
    expect(bars[2].factor, 1.0);
    expect(bars[0].factor, 0.5);
    expect(bars[2].value, '1,200');
  });

  test('a month of volume is bucketed into weeks ending today', () {
    final range = ReportRange.month(DateTime(2026, 12, 9));
    final daily = [
      for (var i = 0; i < 30; i++)
        DailyActivity(
          day: range.start.add(Duration(days: i)),
          completed: 1,
          skipped: 0,
          sets: 1,
          volumeKg: 100,
        ),
    ];
    final bars = volumeBars(daily, WeightUnit.kg);
    expect(bars.map((b) => b.label), [
      '10 NOV',
      '12 NOV',
      '19 NOV',
      '26 NOV',
      '3 DEC',
    ]);
  });

  test('weights read to one decimal with a true minus sign', () {
    expect(bodyWeight(69.2, WeightUnit.kg), '69.2');
    expect(bodyWeight(72, WeightUnit.kg), '72.0');
    expect(weightDelta(-0.4, WeightUnit.kg), '−0.4');
    expect(weightDelta(0.3, WeightUnit.kg), '+0.3');
    expect(weightDelta(0.01, WeightUnit.kg), '0.0');
  });

  test('weigh-ins over several months chart the last of each month', () {
    final entries = [
      weighIn(69.2, ist(2026, 12, 7)),
      weighIn(69.6, ist(2026, 11, 30)),
      weighIn(70.4, ist(2026, 11, 2)),
      weighIn(72.0, ist(2026, 10, 5)),
    ];
    final bars = weightBars(entries, WeightUnit.kg);
    expect(bars.map((b) => b.label), ['OCT', 'NOV', 'DEC']);
    expect(bars.map((b) => b.value), ['72.0', '69.6', '69.2']);
    expect(bars.first.factor, 1.0);
    expect(bars.last.factor, closeTo(0.3, 0.001));
  });

  test('the weight range keeps only weigh-ins inside it', () {
    final now = ist(2026, 12, 9);
    final entries = [
      weighIn(69, ist(2026, 12, 1)),
      weighIn(70, ist(2026, 8, 1)),
      weighIn(71, ist(2025, 1, 1)),
    ];
    expect(measurementsIn(entries, WeightRange.threeMonths, now).length, 1);
    expect(measurementsIn(entries, WeightRange.sixMonths, now).length, 2);
    expect(measurementsIn(entries, WeightRange.allTime, now).length, 3);
  });

  test('entry and panel dates are relative to today in Mysore', () {
    final now = ist(2026, 12, 7); // a Monday
    expect(weighInDayLabel(ist(2026, 12, 7), now), 'Today · 7 Dec');
    expect(weighInDayLabel(ist(2026, 12, 6), now), 'Yesterday · 6 Dec');
    expect(weighInDayLabel(ist(2026, 11, 29), now), 'Sunday · 29 Nov');
    expect(loggedWhen(ist(2026, 12, 7), now), 'Logged today');
    expect(loggedWhen(ist(2026, 11, 30), now), 'Logged 30 Nov');
    expect(personalBestWhen(ist(2026, 12, 2), now), '2 December');
  });

  test('the hub weight line says which way and since when', () {
    final entries = [
      weighIn(69.2, ist(2026, 12, 7)),
      weighIn(72.0, ist(2026, 7, 4)),
    ];
    expect(
      weightHubLine(entries, WeightUnit.kg),
      '69.2 kg · down 2.8 since July',
    );
    expect(weightHubLine(entries.sublist(0, 1), WeightUnit.kg), '69.2 kg');
  });

  test('bests read as weight × reps, or bodyweight', () {
    const lifted = PersonalBestRecord(
      exerciseId: 'a',
      name: 'Squat',
      weightKg: 80,
      reps: 5,
    );
    const bodyweight = PersonalBestRecord(
      exerciseId: 'b',
      name: 'Pull up',
      reps: 11,
    );
    expect(personalBestValue(lifted, WeightUnit.kg), '80 kg × 5');
    expect(personalBestValue(bodyweight, WeightUnit.kg), 'Bodyweight × 11');
  });

  test('the streak line measures the gap to the record', () {
    expect(
      streakLine(current: 12, longest: 18),
      '7 more to beat your record of 18',
    );
    expect(streakLine(current: 18, longest: 18), 'Your longest streak yet');
    expect(streakLine(current: 0, longest: 0), 'Train today to start a streak');
  });

  test('the rank line counts sessions to the next place up', () {
    LeaderboardEntry e(String uid, int sessions) =>
        LeaderboardEntry(uid: uid, displayName: uid, sessions: sessions);
    final board = [e('a', 26), e('b', 21), e('c', 21), e('me', 18)];
    expect(rankGapLine(board, 3), '18 sessions · 3 off third place');
    expect(rankGapLine(board, 2), '21 sessions · 5 off first place');
    expect(rankGapLine(board, 0), '26 sessions · top of the club');
  });

  test('the compare strip gives weeks apart and the weight change', () {
    ProgressPhoto photo(DateTime at, double? kg) => ProgressPhoto(
      id: '$at',
      memberId: 'm1',
      storagePath: 'members/m1/progress/$at.jpg',
      takenAt: at,
      weightKg: kg,
      base: BaseFields(id: '$at'),
    );
    final before = photo(ist(2026, 9, 14), 72.0);
    final after = photo(ist(2026, 12, 7), 69.2);
    expect(
      compareGapLine(before, after, WeightUnit.kg),
      '12 weeks apart · −2.8 kg',
    );
    expect(
      compareGapLine(before, photo(ist(2026, 9, 17), null), WeightUnit.kg),
      '3 days apart',
    );
  });

  test('progress pages keep the Progress tab lit', () {
    expect(navTabForLocation('/personal-bests'), NavTab.progress);
    expect(navTabForLocation('/badges'), NavTab.progress);
    expect(navTabForLocation('/leaderboard'), NavTab.progress);
  });
}

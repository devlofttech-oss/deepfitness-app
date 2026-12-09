import 'package:deepfitness/core/models/member.dart';
import 'package:deepfitness/core/models/member_stats.dart';
import 'package:deepfitness/core/models/progress_items.dart';
import 'package:deepfitness/core/utils/ist_time.dart';
import 'package:deepfitness/core/utils/units.dart';
import 'package:deepfitness/features/workout_report/domain/report_range.dart';
import 'package:deepfitness/features/workout_report/domain/workout_report.dart';

/// The words and figures the Progress screens show, kept apart from the
/// widgets so each can be checked without building a screen.

/// One bar for a `SimpleBarChart`.
typedef ChartBar = ({String label, double factor, String? value});

const _monthsShort = [
  'JAN',
  'FEB',
  'MAR',
  'APR',
  'MAY',
  'JUN',
  'JUL',
  'AUG',
  'SEP',
  'OCT',
  'NOV',
  'DEC',
];

const _monthsLong = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

const _ordinalWords = [
  'first',
  'second',
  'third',
  'fourth',
  'fifth',
  'sixth',
  'seventh',
  'eighth',
  'ninth',
  'tenth',
];

/// `1st`, `2nd`, `3rd`, `4th`, `11th`, `22nd`.
String ordinal(int n) {
  final lastTwo = n % 100;
  if (lastTwo >= 11 && lastTwo <= 13) return '${n}th';
  return switch (n % 10) {
    1 => '${n}st',
    2 => '${n}nd',
    3 => '${n}rd',
    _ => '${n}th',
  };
}

/// `fifth` up to ten, then `14th`.
String ordinalWord(int n) =>
    n >= 1 && n <= _ordinalWords.length ? _ordinalWords[n - 1] : ordinal(n);

/// The report window as the header shows it: `3 – 9 December · 7 days`, or
/// `10 November – 9 December · 30 days` when it crosses a month.
String rangeSpanLabel(ReportRange range) {
  final first = range.start;
  final last = range.end.subtract(const Duration(days: 1));
  final days = range.days;
  final span = days == 1
      ? '${last.day} ${_monthsLong[last.month - 1]}'
      : first.month == last.month && first.year == last.year
      ? '${first.day} – ${last.day} ${_monthsLong[last.month - 1]}'
      : '${first.day} ${_monthsLong[first.month - 1]} – '
            '${last.day} ${_monthsLong[last.month - 1]}';
  return '$span · $days day${days == 1 ? '' : 's'}';
}

/// Kilograms lifted over the report, as bars.
///
/// A week shows a bar a day (`M T W T F S S`); up to five weeks shows a bar
/// a week, labelled with the week's first day (`10 NOV`); anything longer
/// shows a bar per month (`NOV`), the latest six.
List<ChartBar> volumeBars(List<DailyActivity> daily, WeightUnit unit) {
  if (daily.isEmpty) return const [];
  final buckets = <({String label, double kg})>[];
  if (daily.length <= 7) {
    for (final d in daily) {
      buckets.add((label: 'MTWTFSS'[d.day.weekday - 1], kg: d.volumeKg));
    }
  } else if (daily.length <= 35) {
    // Weeks counted back from the last day, so the newest bar is a full week.
    for (var end = daily.length; end > 0; end -= 7) {
      final start = end - 7 < 0 ? 0 : end - 7;
      final slice = daily.sublist(start, end);
      final first = slice.first.day;
      buckets.insert(0, (
        label: '${first.day} ${_monthsShort[first.month - 1]}',
        kg: slice.fold(0.0, (sum, d) => sum + d.volumeKg),
      ));
    }
  } else {
    final byMonth = <(int, int), double>{};
    for (final d in daily) {
      final key = (d.day.year, d.day.month);
      byMonth[key] = (byMonth[key] ?? 0) + d.volumeKg;
    }
    final keys = byMonth.keys.toList();
    for (final key in keys.skip(keys.length > 6 ? keys.length - 6 : 0)) {
      buckets.add((label: _monthsShort[key.$2 - 1], kg: byMonth[key]!));
    }
  }
  final peak = buckets.fold(0.0, (acc, b) => b.kg > acc ? b.kg : acc);
  return [
    for (final b in buckets)
      (
        label: b.label,
        factor: peak <= 0 ? 0.0 : b.kg / peak,
        value: b.kg > 0 ? formatGroupedWhole(kgToDisplay(b.kg, unit)) : null,
      ),
  ];
}

/// The weight-log windows behind `3 MONTHS · 6 MONTHS · ALL TIME`.
enum WeightRange { threeMonths, sixMonths, allTime }

/// The weigh-ins in [range], newest first as they arrive.
List<Measurement> measurementsIn(
  List<Measurement> all,
  WeightRange range, [
  DateTime? now,
]) {
  final days = switch (range) {
    WeightRange.threeMonths => 91,
    WeightRange.sixMonths => 183,
    WeightRange.allTime => null,
  };
  if (days == null) return all;
  final from = (now ?? DateTime.now()).subtract(Duration(days: days));
  return [
    for (final m in all)
      if (!m.measuredAt.isBefore(from)) m,
  ];
}

/// A body weight to one decimal in [unit]: `69.2`, `72.0`.
String bodyWeight(double kg, WeightUnit unit) =>
    kgToDisplay(kg, unit).toStringAsFixed(1);

/// A change in body weight with its sign: `−0.4`, `+0.3`, `0.0`.
String weightDelta(double kg, WeightUnit unit) {
  final value = kgToDisplay(kg, unit);
  final text = value.abs().toStringAsFixed(1);
  if (text == '0.0') return text;
  return value < 0 ? '−$text' : '+$text';
}

/// The trend chart for [entries] (newest first): the last weigh-in of each
/// month when they span two months or more, otherwise each weigh-in, the
/// latest eight. Bars are scaled between the lightest and heaviest so a
/// change of a kilo or two still shows.
List<ChartBar> weightBars(List<Measurement> entries, WeightUnit unit) {
  if (entries.isEmpty) return const [];
  final oldestFirst = entries.reversed.toList();
  final byMonth = <(int, int), Measurement>{};
  for (final m in oldestFirst) {
    final t = toIst(m.measuredAt);
    byMonth[(t.year, t.month)] = m;
  }
  final points = <({String label, double kg})>[];
  if (byMonth.length >= 2) {
    final keys = byMonth.keys.toList();
    for (final key in keys.skip(keys.length > 12 ? keys.length - 12 : 0)) {
      points.add((label: _monthsShort[key.$2 - 1], kg: byMonth[key]!.weightKg));
    }
  } else {
    final recent = oldestFirst.length > 8
        ? oldestFirst.sublist(oldestFirst.length - 8)
        : oldestFirst;
    for (final m in recent) {
      final t = toIst(m.measuredAt);
      points.add((
        label: '${t.day} ${_monthsShort[t.month - 1]}',
        kg: m.weightKg,
      ));
    }
  }
  final low = points.map((p) => p.kg).reduce((a, b) => a < b ? a : b);
  final high = points.map((p) => p.kg).reduce((a, b) => a > b ? a : b);
  return [
    for (final p in points)
      (
        label: p.label,
        factor: high == low ? 0.7 : 0.3 + 0.7 * (p.kg - low) / (high - low),
        value: bodyWeight(p.kg, unit),
      ),
  ];
}

/// `Today · 7 Dec`, `Yesterday · 6 Dec`, `Sunday · 30 Nov`.
String weighInDayLabel(DateTime at, [DateTime? now]) {
  final current = now ?? DateTime.now();
  final date = formatIstDate(at);
  if (sameIstDay(at, current)) return 'Today · $date';
  if (sameIstDay(at, current.subtract(const Duration(days: 1)))) {
    return 'Yesterday · $date';
  }
  return '${formatIstWeekday(at)} · $date';
}

/// `Logged today`, `Logged yesterday`, `Logged 30 Nov`.
String loggedWhen(DateTime at, [DateTime? now]) {
  final current = now ?? DateTime.now();
  if (sameIstDay(at, current)) return 'Logged today';
  if (sameIstDay(at, current.subtract(const Duration(days: 1)))) {
    return 'Logged yesterday';
  }
  return 'Logged ${formatIstDate(at)}';
}

/// The weight row on the Progress hub: `69.2 kg · down 2.8 since July`.
/// [entries] are newest first.
String weightHubLine(List<Measurement> entries, WeightUnit unit) {
  final latest = entries.first;
  final now = '${bodyWeight(latest.weightKg, unit)} ${weightUnitLabel(unit)}';
  if (entries.length < 2) return now;
  final first = entries.last;
  final change = kgToDisplay(latest.weightKg - first.weightKg, unit);
  final amount = change.abs().toStringAsFixed(1);
  final since = formatIstMonth(first.measuredAt);
  if (amount == '0.0') return '$now · steady since $since';
  final way = change < 0 ? 'down' : 'up';
  return '$now · $way $amount since $since';
}

/// When a personal best was set: `Today`, `Yesterday`, `2 December`.
String personalBestWhen(DateTime? at, [DateTime? now]) {
  if (at == null) return 'Date not recorded';
  final current = now ?? DateTime.now();
  if (sameIstDay(at, current)) return 'Today';
  if (sameIstDay(at, current.subtract(const Duration(days: 1)))) {
    return 'Yesterday';
  }
  return formatIstDateLong(at);
}

/// A best as the list shows it: `80 kg × 5`, `Bodyweight × 11`.
String personalBestValue(PersonalBestRecord pb, WeightUnit unit) =>
    pb.weightKg > 0
    ? '${formatWeight(pb.weightKg, unit)} × ${pb.reps}'
    : 'Bodyweight × ${pb.reps}';

/// Under the current streak: how far off the record it is.
String streakLine({required int current, required int longest}) {
  if (current <= 0) {
    return longest > 0
        ? 'Train today to start a new streak · record $longest'
        : 'Train today to start a streak';
  }
  if (current >= longest) return 'Your longest streak yet';
  final gap = longest - current + 1;
  return '$gap more to beat your record of $longest';
}

/// Under the member's rank: the sessions between them and the next place
/// up, `3 off fifth place`. [myIndex] is their place in [entries], which
/// are ordered best first.
String rankGapLine(List<LeaderboardEntry> entries, int myIndex) {
  final mine = entries[myIndex].sessions;
  final sessions = '$mine session${mine == 1 ? '' : 's'}';
  if (myIndex == 0) return '$sessions · top of the club';
  // The nearest place above with more sessions; ties share a level.
  for (var i = myIndex - 1; i >= 0; i--) {
    final gap = entries[i].sessions - mine;
    if (gap > 0) return '$sessions · $gap off ${ordinalWord(i + 1)} place';
  }
  return '$sessions · level with first place';
}

/// The badge note for the hub row and the badges header.
String badgesEarnedLine(MemberStats? stats) =>
    '${stats?.badges.length ?? 0} of ${kBadgeCatalogue.length} earned';

/// Under the compare panes: `12 weeks apart · −2.8 kg`, with the weight
/// change only when both photos carry a weight.
String compareGapLine(
  ProgressPhoto before,
  ProgressPhoto after,
  WeightUnit unit,
) {
  final days = after.takenAt.difference(before.takenAt).inDays.abs();
  final weeks = (days / 7).round();
  final gap = days < 7
      ? (days == 0 ? 'Same day' : '$days day${days == 1 ? '' : 's'} apart')
      : '$weeks week${weeks == 1 ? '' : 's'} apart';
  final a = before.weightKg;
  final b = after.weightKg;
  if (a == null || b == null) return gap;
  return '$gap · ${weightDelta(b - a, unit)} ${weightUnitLabel(unit)}';
}

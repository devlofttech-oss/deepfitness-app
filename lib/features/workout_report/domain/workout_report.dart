import 'package:deepfitness/core/models/completion_log.dart';
import 'package:deepfitness/features/workout_report/domain/report_range.dart';

/// One day's activity, for the chart.
class DailyActivity {
  const DailyActivity({
    required this.day,
    required this.completed,
    required this.skipped,
    required this.sets,
    this.volume = 0,
    this.volumeKg = 0,
  });

  final DateTime day;
  final int completed;
  final int skipped;
  final int sets;

  /// Sets × reps over the day's completed logs.
  final int volume;

  /// Kilograms lifted (reps × weight per set) over the day's completed logs.
  final double volumeKg;

  /// A day counts as active only when something was completed. A day of
  /// nothing but skips is a day the member did not train.
  bool get hasActivity => completed > 0;
}

/// Completion inside one assignment, within the range.
class PlanCompletion {
  const PlanCompletion({
    required this.assignedPlanId,
    required this.title,
    required this.completed,
    required this.skipped,
    this.total,
  });

  final String assignedPlanId;

  /// The plan title copied onto the logs, or the id for older logs that
  /// carry no title.
  final String title;
  final int completed;
  final int skipped;

  /// How many exercises the assignment holds, from the logs. Null when
  /// every log in the range predates the field.
  final int? total;

  int get logged => completed + skipped;

  /// The specification's figure: completed items over the items in the
  /// assignment. Logs written before the assignment size was recorded fall
  /// back to completed over everything logged.
  double get rate {
    final size = total;
    if (size != null && size > 0) {
      return (completed / size).clamp(0, 1).toDouble();
    }
    return logged == 0 ? 0 : completed / logged;
  }
}

/// The label a skip with no usable reason is grouped under.
const String kUnspecifiedSkipReason = 'Unspecified';

/// Everything the reports screen shows, derived in Dart from the logs.
///
/// Nothing here is stored. The document is explicit that one log feeds
/// every report, so completion rate, streaks and volume are computed on
/// the device rather than kept in a second place that could disagree.
class WorkoutReport {
  const WorkoutReport({
    required this.range,
    required this.completed,
    required this.skipped,
    required this.totalSets,
    required this.currentStreak,
    required this.longestStreak,
    required this.daily,
    this.volume = 0,
    this.volumeKg = 0,
    this.missingRepCounts = false,
    this.perPlan = const [],
    this.skipsByReason = const {},
    this.consistency = 0,
    this.truncated = false,
  });

  /// Builds the report from the logs in [range].
  ///
  /// [today] is injectable so the streak, which depends on what day it is,
  /// can be tested without waiting for midnight.
  ///
  /// [truncated] says the query hit its cap, so [logs] are the newest ones
  /// and the earliest days of the range are missing. Consistency is then
  /// measured over the days the logs cover rather than the whole range.
  factory WorkoutReport.from({
    required ReportRange range,
    required List<CompletionLog> logs,
    DateTime? today,
    bool truncated = false,
  }) {
    final byDay = <DateTime, List<CompletionLog>>{};
    final plans =
        <String, ({String title, int completed, int skipped, int? total})>{};
    final skipsByReason = <String, int>{};
    var completed = 0;
    var skipped = 0;
    var totalSets = 0;
    var volume = 0;
    var volumeKg = 0.0;
    var missingRepCounts = false;

    for (final log in logs) {
      final at = log.completedAt;
      // A log whose server timestamp has not landed yet cannot be placed
      // on a day, so it is left out rather than guessed at.
      if (at == null) continue;

      if (log.skipped) {
        skipped++;
        final reason = log.skipReason?.trim() ?? '';
        final key = reason.isEmpty ? kUnspecifiedSkipReason : reason;
        skipsByReason[key] = (skipsByReason[key] ?? 0) + 1;
      } else {
        completed++;
        totalSets += log.setsDone;
        volume += log.volume;
        volumeKg += log.totalVolumeKg;
        if (!log.hasRepCount) missingRepCounts = true;
      }

      final plan = plans[log.assignedPlanId];
      final title = log.planTitle.trim().isNotEmpty
          ? log.planTitle.trim()
          : (plan?.title ?? log.assignedPlanId);
      final sizes = [?plan?.total, ?log.planSize];
      plans[log.assignedPlanId] = (
        title: title,
        completed: (plan?.completed ?? 0) + (log.skipped ? 0 : 1),
        skipped: (plan?.skipped ?? 0) + (log.skipped ? 1 : 0),
        // The largest size seen: the assignment does not shrink.
        total: sizes.isEmpty ? null : sizes.reduce((a, b) => a > b ? a : b),
      );

      byDay.putIfAbsent(startOfDay(at), () => []).add(log);
    }

    final daily = <DailyActivity>[];
    for (
      var day = range.start;
      day.isBefore(range.end);
      day = DateTime(day.year, day.month, day.day + 1)
    ) {
      final onDay = byDay[startOfDay(day)] ?? const <CompletionLog>[];
      final done = onDay.where((log) => !log.skipped);
      daily.add(
        DailyActivity(
          day: startOfDay(day),
          completed: done.length,
          skipped: onDay.length - done.length,
          sets: done.fold(0, (sum, log) => sum + log.setsDone),
          volume: done.fold(0, (sum, log) => sum + log.volume),
          volumeKg: done.fold(0.0, (sum, log) => sum + log.totalVolumeKg),
        ),
      );
    }

    // Streaks and consistency count only days with a completion.
    final activeDays = {
      for (final entry in byDay.entries)
        if (entry.value.any((log) => !log.skipped)) entry.key,
    };

    return WorkoutReport(
      range: range,
      completed: completed,
      skipped: skipped,
      totalSets: totalSets,
      currentStreak: _currentStreak(activeDays, today ?? DateTime.now()),
      longestStreak: _longestStreak(activeDays),
      daily: daily,
      volume: volume,
      volumeKg: volumeKg,
      missingRepCounts: missingRepCounts,
      perPlan: [
        for (final entry in plans.entries)
          PlanCompletion(
            assignedPlanId: entry.key,
            title: entry.value.title,
            completed: entry.value.completed,
            skipped: entry.value.skipped,
            total: entry.value.total,
          ),
      ]..sort((a, b) => b.logged.compareTo(a.logged)),
      skipsByReason: Map.fromEntries(
        skipsByReason.entries.toList()
          ..sort((a, b) => b.value.compareTo(a.value)),
      ),
      consistency: _consistency(
        range: range,
        activeDays: activeDays,
        loggedDays: byDay.keys,
        truncated: truncated,
      ),
      truncated: truncated,
    );
  }

  final ReportRange range;
  final int completed;
  final int skipped;
  final int totalSets;
  final int currentStreak;
  final int longestStreak;
  final List<DailyActivity> daily;

  /// Sets × reps over completed logs. Skips add nothing; logs written
  /// before reps were recorded add nothing either.
  final int volume;

  /// Kilograms lifted over completed logs: reps × weight for each logged
  /// set. Bodyweight sets add nothing.
  final double volumeKg;

  /// True when a completed log in the range has no rep count, so [volume]
  /// understates those sessions. The screen footnotes it.
  final bool missingRepCounts;

  /// Completion per assignment, for plans with at least one log in range.
  final List<PlanCompletion> perPlan;

  /// Skips counted by reason, most frequent first.
  final Map<String, int> skipsByReason;

  /// Days with a completion over the days measured, 0 to 1.
  final double consistency;

  /// The query hit its cap: the earliest days of the range are missing.
  final bool truncated;

  int get totalLogged => completed + skipped;

  /// Share of finished exercises that were actually done, 0 to 1.
  ///
  /// The denominator is what the member got through, not what was
  /// assigned: an untouched exercise is still ahead of them and counting
  /// it as a failure would punish someone midway through a plan.
  double get completionRate => totalLogged == 0 ? 0 : completed / totalLogged;

  /// Days in the range with at least one completion.
  int get activeDays => daily.where((day) => day.hasActivity).length;

  bool get isEmpty => totalLogged == 0;

  /// Active days over the days measured: the whole range, or, when the
  /// query was cut short, the days from the earliest returned log to the
  /// end of the range.
  static double _consistency({
    required ReportRange range,
    required Set<DateTime> activeDays,
    required Iterable<DateTime> loggedDays,
    required bool truncated,
  }) {
    if (loggedDays.isEmpty) return 0;

    var days = range.days;
    if (truncated) {
      final earliest = loggedDays.reduce((a, b) => a.isBefore(b) ? a : b);
      final lastDay = startOfDay(range.end.subtract(const Duration(days: 1)));
      days = _daysBetween(earliest, lastDay) + 1;
    }
    if (days <= 0) return 0;
    return (activeDays.length / days).clamp(0, 1).toDouble();
  }

  /// Whole calendar days from [from] to [to], ignoring clock changes.
  static int _daysBetween(DateTime from, DateTime to) => DateTime.utc(
    to.year,
    to.month,
    to.day,
  ).difference(DateTime.utc(from.year, from.month, from.day)).inDays;

  /// Days up to and including today with at least one completion.
  ///
  /// A day that is still in progress does not break the run, so a streak
  /// counted before this evening's session reads the same as after it.
  static int _currentStreak(Set<DateTime> activeDays, DateTime today) {
    if (activeDays.isEmpty) return 0;

    var cursor = startOfDay(today);
    if (!activeDays.contains(cursor)) {
      cursor = _previousDay(cursor);
      if (!activeDays.contains(cursor)) return 0;
    }

    var streak = 0;
    while (activeDays.contains(cursor)) {
      streak++;
      cursor = _previousDay(cursor);
    }
    return streak;
  }

  /// The longest unbroken run of active days anywhere in the window.
  static int _longestStreak(Set<DateTime> activeDays) {
    if (activeDays.isEmpty) return 0;

    final sorted = activeDays.toList()..sort();
    var longest = 1;
    var run = 1;

    for (var i = 1; i < sorted.length; i++) {
      final gap = _daysBetween(sorted[i - 1], sorted[i]);
      run = gap == 1 ? run + 1 : 1;
      if (run > longest) longest = run;
    }
    return longest;
  }

  static DateTime _previousDay(DateTime day) =>
      DateTime(day.year, day.month, day.day - 1);
}

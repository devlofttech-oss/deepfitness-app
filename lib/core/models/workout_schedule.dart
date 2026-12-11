import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:deepfitness/core/models/base_fields.dart';
import 'package:deepfitness/core/utils/ist_time.dart';

/// Supported repeat presets for an assigned workout schedule.
enum ScheduleFrequency {
  daily,
  every3Days,
  every8Days,
  custom;

  static ScheduleFrequency fromName(Object? raw, {int intervalDays = 1}) {
    if (raw is String) {
      for (final value in ScheduleFrequency.values) {
        if (value.name == raw) return value;
      }
    }
    return switch (intervalDays) {
      1 => ScheduleFrequency.daily,
      3 => ScheduleFrequency.every3Days,
      8 => ScheduleFrequency.every8Days,
      _ => ScheduleFrequency.custom,
    };
  }

  int get defaultInterval => switch (this) {
    ScheduleFrequency.daily => 1,
    ScheduleFrequency.every3Days => 3,
    ScheduleFrequency.every8Days => 8,
    ScheduleFrequency.custom => 2,
  };

  String get shortLabel => switch (this) {
    ScheduleFrequency.daily => 'Daily',
    ScheduleFrequency.every3Days => 'Every 3 days',
    ScheduleFrequency.every8Days => 'Every 8 days',
    ScheduleFrequency.custom => 'Custom interval',
  };
}

/// Repeating schedule attached to an [AssignedPlan].
///
/// Dates are interpreted against India time (the gym's calendar clock) so a
/// workout repeating "daily for 30 days" covers 30 inclusive Mysore days
/// starting at [startDate].
class WorkoutSchedule {
  WorkoutSchedule({
    required this.frequency,
    required int intervalDays,
    required int durationDays,
    required DateTime startDate,
    DateTime? endDate,
  }) : intervalDays = intervalDays < 1 ? 1 : intervalDays,
       durationDays = durationDays < 1 ? 1 : durationDays,
       startDate = istDayStart(startDate),
       endDate = istDayStart(
         endDate ??
             istDayStart(startDate).add(
               Duration(days: (durationDays < 1 ? 1 : durationDays) - 1),
             ),
       );

  factory WorkoutSchedule.fromMap(Map<String, dynamic> data) {
    final interval = readInt(data['intervalDays'], 1);
    final duration = readInt(data['durationDays'], 30);
    final start = readTimestamp(data['startDate']) ?? DateTime.now();
    final end = readTimestamp(data['endDate']);
    return WorkoutSchedule(
      frequency: ScheduleFrequency.fromName(
        data['frequencyType'],
        intervalDays: interval,
      ),
      intervalDays: interval,
      durationDays: duration,
      startDate: start,
      endDate: end,
    );
  }

  static WorkoutSchedule? maybeFromMap(Object? raw) {
    if (raw is Map<String, dynamic>) {
      return WorkoutSchedule.fromMap(raw);
    }
    if (raw is Map) {
      return WorkoutSchedule.fromMap(
        raw.map((k, v) => MapEntry(k.toString(), v)),
      );
    }
    return null;
  }

  final ScheduleFrequency frequency;
  final int intervalDays;
  final int durationDays;
  final DateTime startDate;
  final DateTime endDate;

  /// Human summary, e.g. `Daily · 30 days` or `Every 3 days · 30 days`.
  String get summaryLabel {
    final freq = intervalDays == 1
        ? 'Daily'
        : 'Every $intervalDays days';
    return '$freq · $durationDays day${durationDays == 1 ? '' : 's'}';
  }

  int _daysFromStart(DateTime day) {
    final startIst = toIst(startDate);
    final targetIst = toIst(day);
    return DateTime.utc(
      targetIst.year,
      targetIst.month,
      targetIst.day,
    ).difference(DateTime.utc(startIst.year, startIst.month, startIst.day)).inDays;
  }

  /// Whether this workout is scheduled on the India calendar day of [date].
  bool isScheduledOn(DateTime date) {
    final diff = _daysFromStart(date);
    if (diff < 0 || diff >= durationDays) return false;
    final dayInstant = istDayStart(date);
    if (dayInstant.isAfter(endDate)) return false;
    return diff % intervalDays == 0;
  }

  /// Whether [date]'s India calendar day is past the final scheduled day.
  bool isEndedAt(DateTime date) => istDayStart(date).isAfter(endDate);

  /// Upcoming scheduled India-time dates starting on or after [from],
  /// capped at [limit] entries and bounded by [endDate] / [durationDays].
  List<DateTime> nextScheduledDates({DateTime? from, int limit = 5}) {
    if (limit <= 0) return const [];
    final anchor = istDayStart(from ?? DateTime.now());
    final diff = _daysFromStart(anchor);

    int firstK;
    if (diff <= 0) {
      firstK = 0;
    } else {
      firstK = (diff + intervalDays - 1) ~/ intervalDays;
    }

    final result = <DateTime>[];
    for (var k = firstK; result.length < limit; k++) {
      final offset = k * intervalDays;
      if (offset >= durationDays) break;
      final candidate = startDate.add(Duration(days: offset));
      if (candidate.isAfter(endDate)) break;
      result.add(candidate);
    }
    return List.unmodifiable(result);
  }

  /// Total number of scheduled workout sessions over [durationDays].
  int get totalSessions => ((durationDays - 1) ~/ intervalDays) + 1;

  Map<String, Object?> toMap() => {
    'frequencyType': frequency.name,
    'intervalDays': intervalDays,
    'durationDays': durationDays,
    'startDate': Timestamp.fromDate(startDate),
    'endDate': Timestamp.fromDate(endDate),
  };
}

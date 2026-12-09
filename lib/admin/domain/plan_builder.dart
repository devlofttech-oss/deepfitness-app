import 'package:deepfitness/core/models/workout_plan.dart';

/// Pure rules behind the dashboard's plan builder, kept free of widgets so
/// they can be tested on their own.
///
/// A member unlocks a plan one item at a time, in order, and the app reads
/// a "day" as a run of consecutive items sharing `(week, day)`. So the order
/// the builder saves is the order the member trains in, and items of one day
/// must sit together.

/// Sorts [items] by week, then day, keeping the trainer's order within a day
/// (the sort is stable). Two items of the same day that were apart are
/// brought together, so the day reads as one workout.
List<T> sortByWeekAndDay<T>(
  List<T> items, {
  required int Function(T) week,
  required int Function(T) day,
}) {
  final indexed = [for (var i = 0; i < items.length; i++) (i, items[i])];
  indexed.sort((a, b) {
    final byWeek = week(a.$2).compareTo(week(b.$2));
    if (byWeek != 0) return byWeek;
    final byDay = day(a.$2).compareTo(day(b.$2));
    if (byDay != 0) return byDay;
    return a.$1.compareTo(b.$1);
  });
  return [for (final entry in indexed) entry.$2];
}

/// The `(week, day)` a row dropped at [index] joins: the day of the row just
/// above it, or of the row below when it lands at the top. A row dropped
/// alone keeps [fallback].
(int, int) dayForDropAt<T>(
  List<T> items,
  int index, {
  required int Function(T) week,
  required int Function(T) day,
  required (int, int) fallback,
}) {
  if (index > 0) return (week(items[index - 1]), day(items[index - 1]));
  if (items.length > 1) return (week(items[1]), day(items[1]));
  return fallback;
}

/// The highest week used by [items], at least 1.
int lastWeekOf(List<PlanItem> items) =>
    items.fold(1, (max, item) => item.week > max ? item.week : max);

/// Every item of [fromWeek], copied into the week after the last one, in the
/// same day order. This is how a trainer builds an eight-week block without
/// entering each week by hand.
List<PlanItem> copyWeek(List<PlanItem> items, int fromWeek) {
  final target = lastWeekOf(items) + 1;
  return [
    for (final item in items)
      if (item.week == fromWeek)
        PlanItem(
          exerciseId: item.exerciseId,
          sets: item.sets,
          reps: item.reps,
          note: item.note,
          week: target,
          day: item.day,
          dayTitle: item.dayTitle,
          targetWeightKg: item.targetWeightKg,
          restSeconds: item.restSeconds,
          setTargets: item.setTargets,
        ),
  ];
}

/// Short text for a list of per-set targets: `12 · 12 @ 10 kg · failure`.
String describeSetTargets(List<SetTarget> targets) {
  String one(SetTarget t) {
    final reps = t.toFailure ? 'failure' : '${t.reps}';
    final weight = t.weightKg;
    if (weight == null) return reps;
    final kg = weight == weight.roundToDouble()
        ? weight.toStringAsFixed(0)
        : weight.toString();
    return '$reps @ $kg kg';
  }

  return targets.map(one).join(' · ');
}

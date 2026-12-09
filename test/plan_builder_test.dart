import 'package:deepfitness/admin/domain/plan_builder.dart';
import 'package:deepfitness/admin/presentation/admin_events_screen.dart'
    show isHttpUrl;
import 'package:deepfitness/core/models/assigned_plan.dart';
import 'package:deepfitness/core/models/base_fields.dart';
import 'package:deepfitness/core/models/workout_plan.dart';
import 'package:flutter_test/flutter_test.dart';

PlanItem item(String id, {int week = 1, int day = 1, String title = ''}) =>
    PlanItem(exerciseId: id, week: week, day: day, dayTitle: title);

List<String> ids(List<PlanItem> items) => [for (final i in items) i.exerciseId];

void main() {
  group('sortByWeekAndDay', () {
    List<PlanItem> sort(List<PlanItem> items) =>
        sortByWeekAndDay(items, week: (i) => i.week, day: (i) => i.day);

    test('orders by week then day', () {
      final sorted = sort([
        item('c', week: 2, day: 1),
        item('b', day: 2),
        item('a', day: 1),
      ]);
      expect(ids(sorted), ['a', 'b', 'c']);
    });

    test("keeps the trainer's order inside a day", () {
      final sorted = sort([
        item('squat', day: 2),
        item('bench', day: 1),
        item('lunge', day: 2),
        item('row', day: 1),
      ]);
      expect(ids(sorted), ['bench', 'row', 'squat', 'lunge']);
    });

    test('brings a split day back together, so it reads as one workout', () {
      final plan = AssignedPlan(
        base: const BaseFields(id: 'p'),
        memberId: 'm',
        planId: 't',
        title: 'Block',
        exercises: [
          for (final i in sort([
            item('a', day: 1),
            item('b', day: 2),
            item('c', day: 1),
          ]))
            PlanExercise(
              exerciseId: i.exerciseId,
              name: i.exerciseId,
              sets: 3,
              reps: 10,
              week: i.week,
              day: i.day,
            ),
        ],
        currentIndex: 0,
        status: AssignedPlanStatus.active,
      );
      expect(plan.dayGroups.length, 2);
      expect(
        [for (final e in plan.dayGroups.first.exercises) e.exerciseId],
        ['a', 'c'],
      );
    });
  });

  group('dayForDropAt', () {
    (int, int) drop(List<PlanItem> items, int index) => dayForDropAt(
      items,
      index,
      week: (i) => i.week,
      day: (i) => i.day,
      fallback: (9, 9),
    );

    test('joins the day of the row above', () {
      final items = [
        item('a', day: 1),
        item('moved', day: 3),
        item('b', day: 2),
      ];
      expect(drop(items, 1), (1, 1));
    });

    test('at the top, joins the day of the row below', () {
      final items = [item('moved', day: 3), item('a', week: 2, day: 2)];
      expect(drop(items, 0), (2, 2));
    });

    test('alone, keeps its own day', () {
      expect(drop([item('only')], 0), (9, 9));
    });
  });

  group('copyWeek', () {
    test('copies one week into the week after the last, overrides and all', () {
      const pressSets = [SetTarget(reps: 12, weightKg: 10), SetTarget(reps: 8)];
      final items = [
        PlanItem(
          exerciseId: 'press',
          sets: 2,
          reps: 12,
          note: 'Slow down',
          day: 1,
          dayTitle: 'Push',
          targetWeightKg: 10,
          restSeconds: 90,
          setTargets: pressSets,
        ),
        item('squat', day: 2, title: 'Legs'),
        item('later', week: 2, day: 1),
      ];

      final copies = copyWeek(items, 1);

      expect(ids(copies), ['press', 'squat']);
      expect(copies.every((c) => c.week == 3), isTrue);
      final press = copies.first;
      expect(press.day, 1);
      expect(press.dayTitle, 'Push');
      expect(press.note, 'Slow down');
      expect(press.targetWeightKg, 10);
      expect(press.restSeconds, 90);
      expect(press.setTargets, pressSets);
      expect(copies.last.dayTitle, 'Legs');
    });

    test('a week with nothing in it copies nothing', () {
      expect(copyWeek([item('a')], 4), isEmpty);
    });

    test('lastWeekOf is at least 1', () {
      expect(lastWeekOf(const []), 1);
      expect(lastWeekOf([item('a', week: 3), item('b')]), 3);
    });
  });

  test('set targets read as a short line', () {
    expect(
      describeSetTargets(const [
        SetTarget(reps: 12, weightKg: 10),
        SetTarget(reps: 12, weightKg: 12.5),
        SetTarget(reps: 12, weightKg: 12, toFailure: true),
        SetTarget(reps: 8),
      ]),
      '12 @ 10 kg · 12 @ 12.5 kg · failure @ 12 kg · 8',
    );
  });

  test('a saved plan keeps every builder field through a round trip', () {
    final plan = WorkoutPlan(
      base: const BaseFields(id: 'p'),
      title: 'Block',
      weeks: 2,
      items: const [
        PlanItem(
          exerciseId: 'press',
          sets: 2,
          reps: 12,
          week: 2,
          day: 3,
          dayTitle: 'Push',
          targetWeightKg: 10,
          restSeconds: 90,
          setTargets: [SetTarget(reps: 12, weightKg: 10, toFailure: true)],
        ),
      ],
    );
    final read = WorkoutPlan.fromMap(
      Map<String, dynamic>.from(plan.toFirestore()),
      'p',
    );
    final press = read.items.single;
    expect(read.weeks, 2);
    expect((press.week, press.day, press.dayTitle), (2, 3, 'Push'));
    expect((press.targetWeightKg, press.restSeconds), (10.0, 90));
    expect(press.setTargets.single.toFailure, isTrue);
  });

  test('map links must be http(s) with a host', () {
    expect(isHttpUrl('https://maps.app.goo.gl/abc'), isTrue);
    expect(isHttpUrl('http://maps.google.com/?q=Mysore'), isTrue);
    expect(isHttpUrl('maps.google.com'), isFalse);
    expect(isHttpUrl('javascript:alert(1)'), isFalse);
    expect(isHttpUrl('https://'), isFalse);
  });
}

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:deepfitness/admin/domain/plan_assignment.dart';
import 'package:deepfitness/core/models/assigned_plan.dart';
import 'package:deepfitness/core/models/base_fields.dart';
import 'package:deepfitness/core/models/exercise.dart';
import 'package:deepfitness/core/models/muscle_group.dart';
import 'package:deepfitness/core/models/workout_plan.dart';
import 'package:deepfitness/core/models/workout_schedule.dart';
import 'package:deepfitness/core/utils/ist_time.dart';
import 'package:flutter_test/flutter_test.dart';

Exercise exercise(String id, String name, {int sets = 3, int reps = 10}) {
  return Exercise(
    base: BaseFields(id: id),
    name: name,
    muscleGroup: 'Legs',
    description: 'Do it well',
    defaultSets: sets,
    defaultReps: reps,
  );
}

WorkoutPlan plan(List<String> refs) {
  return WorkoutPlan(
    base: const BaseFields(id: 'plan-1'),
    title: 'Leg day',
    exerciseRefs: refs,
  );
}

void main() {
  group('snapshotExercises', () {
    test('follows the order of the plan, not the library', () {
      // The order is the unlock order, so getting it from the library
      // would silently reshuffle what the member works through.
      final result = snapshotExercises(
        plan: plan(['c', 'a', 'b']),
        library: [
          exercise('a', 'Squat'),
          exercise('b', 'Lunge'),
          exercise('c', 'Deadlift'),
        ],
      );

      expect(result.map((item) => item.name).toList(), [
        'Deadlift',
        'Squat',
        'Lunge',
      ]);
    });

    test('copies the details rather than referencing them', () {
      final result = snapshotExercises(
        plan: plan(['a']),
        library: [exercise('a', 'Squat', sets: 4, reps: 8)],
      );

      expect(result.single.exerciseId, 'a');
      expect(result.single.name, 'Squat');
      expect(result.single.sets, 4);
      expect(result.single.reps, 8);
      expect(result.single.description, 'Do it well');
    });

    test('drops an exercise deleted from the library since', () {
      // Assigning a blank in its place would leave the member stuck on
      // an exercise with no name and no instructions.
      final result = snapshotExercises(
        plan: plan(['a', 'gone', 'b']),
        library: [exercise('a', 'Squat'), exercise('b', 'Lunge')],
      );

      expect(result.length, 2);
      expect(result.map((item) => item.name), ['Squat', 'Lunge']);
    });

    test('an empty library yields an empty assignment', () {
      expect(snapshotExercises(plan: plan(['a']), library: []), isEmpty);
    });

    test('round trips through the map it is stored as', () {
      final original = snapshotExercises(
        plan: plan(['a']),
        library: [exercise('a', 'Squat', sets: 5, reps: 5)],
      ).single;

      final restored = PlanExercise.fromMap(original.toMap());
      expect(restored.exerciseId, 'a');
      expect(restored.name, 'Squat');
      expect(restored.sets, 5);
      expect(restored.reps, 5);
    });
  });

  group('per-item overrides', () {
    WorkoutPlan withItems(List<PlanItem> items) => WorkoutPlan(
      base: const BaseFields(id: 'plan-1'),
      title: 'Leg day',
      items: items,
    );

    test('an item note and a non-default rep count survive the snapshot', () {
      final result = snapshotExercises(
        plan: withItems(const [
          PlanItem(exerciseId: 'a'),
          PlanItem(
            exerciseId: 'b',
            sets: 4,
            reps: 8,
            note: 'Slow on the way down',
          ),
        ]),
        library: [
          exercise('a', 'Squat', sets: 3, reps: 12),
          exercise('b', 'Lunge'),
        ],
      );

      expect(result[0].sets, 3, reason: 'no override keeps the default');
      expect(result[0].reps, 12);
      expect(result[0].note, '');
      expect(result[1].sets, 4);
      expect(result[1].reps, 8);
      expect(result[1].note, 'Slow on the way down');
    });

    test('a later change to the library does not reach a built snapshot', () {
      final library = [exercise('a', 'Squat', sets: 3, reps: 8)];
      final built = snapshotExercises(
        plan: withItems(const [PlanItem(exerciseId: 'a', note: 'Keep it')]),
        library: library,
      );

      // The library entry is edited afterwards: renamed, reps changed.
      library[0] = exercise('a', 'Back squat', sets: 5, reps: 15);

      expect(built.single.name, 'Squat');
      expect(built.single.reps, 8);
      expect(built.single.note, 'Keep it');
    });

    test('a later change to the template does not reach a built snapshot', () {
      final library = [exercise('a', 'Squat')];
      final built = snapshotExercises(
        plan: withItems(const [PlanItem(exerciseId: 'a', reps: 8)]),
        library: library,
      );
      final edited = snapshotExercises(
        plan: withItems(const [PlanItem(exerciseId: 'a', reps: 15)]),
        library: library,
      );

      expect(built.single.reps, 8);
      expect(edited.single.reps, 15);
    });

    test('a plan saved before items existed reads as items with defaults', () {
      final legacy = WorkoutPlan.fromMap(const {
        'title': 'Old plan',
        'exerciseRefs': ['a', 'b'],
      }, 'old-1');

      expect(legacy.items.map((item) => item.exerciseId), ['a', 'b']);
      expect(legacy.items.first.sets, isNull);

      final result = snapshotExercises(
        plan: legacy,
        library: [
          exercise('a', 'Squat', sets: 4, reps: 6),
          exercise('b', 'Lunge'),
        ],
      );
      expect(result.first.sets, 4);
      expect(result.first.reps, 6);
    });

    test('items are read in their stored order and written contiguously', () {
      final plan = WorkoutPlan.fromMap(const {
        'title': 'Mixed',
        'items': [
          {'exerciseId': 'b', 'order': 1, 'sets': 2, 'reps': 5},
          {'exerciseId': 'a', 'order': 0, 'sets': 3, 'reps': 8, 'note': 'x'},
        ],
        'exerciseRefs': ['stale'],
      }, 'p');

      expect(plan.exerciseRefs, ['a', 'b'], reason: 'items win over refs');

      final written = plan.toFirestore();
      final items = written['items']! as List;
      expect([for (final item in items) (item as Map)['order']], [0, 1]);
      expect(written['exerciseRefs'], ['a', 'b']);
      expect((items.first as Map)['note'], 'x');
    });
  });

  group('assignmentDocuments', () {
    final library = [exercise('a', 'Squat', reps: 8)];

    test('one plan to two members makes two independent assignments', () {
      final docs = assignmentDocuments(
        plan: plan(['a']),
        library: library,
        memberIds: ['m1', 'm2'],
        authorId: 'admin-1',
      );

      expect(docs.map((doc) => doc['memberId']), ['m1', 'm2']);
      for (final doc in docs) {
        expect(doc['currentIndex'], 0);
        expect(doc['status'], 'active');
        expect(doc['assignedBy'], 'admin-1');
        expect((doc['exercises']! as List).single['reps'], 8);
      }
      expect(identical(docs[0], docs[1]), isFalse);
    });

    test('the same member twice in one call is assigned once', () {
      final docs = assignmentDocuments(
        plan: plan(['a']),
        library: library,
        memberIds: ['m1', ' m1 ', 'm2'],
        authorId: 'admin-1',
      );
      expect(docs.length, 2);
    });

    test('no members, or more than the cap, is refused', () {
      expect(
        () => assignmentDocuments(
          plan: plan(['a']),
          library: library,
          memberIds: const [],
          authorId: 'admin-1',
        ),
        throwsArgumentError,
      );
      expect(
        () => assignmentDocuments(
          plan: plan(['a']),
          library: library,
          memberIds: [for (var i = 0; i <= kMaxAssignMembers; i++) 'm$i'],
          authorId: 'admin-1',
        ),
        throwsArgumentError,
      );
      expect(
        assignmentDocuments(
          plan: plan(['a']),
          library: library,
          memberIds: [for (var i = 0; i < kMaxAssignMembers; i++) 'm$i'],
          authorId: 'admin-1',
        ).length,
        kMaxAssignMembers,
      );
    });
  });

  group('coach and dates on an assignment', () {
    test('a block ends on its last day, the start counting as day one', () {
      final monday = DateTime.utc(2026, 12, 7, 4);
      expect(planEndsAt(monday, 1), DateTime.utc(2026, 12, 13, 4));
      expect(planEndsAt(monday, 8), DateTime.utc(2027, 1, 31, 4));
      // A plan saved with no weeks reads as one.
      expect(planEndsAt(monday, 0), DateTime.utc(2026, 12, 13, 4));
    });

    test('the coach name and dates are written for each member', () {
      final start = DateTime.utc(2026, 12, 7, 4);
      final docs = assignmentDocuments(
        plan: plan(['sq']),
        library: [exercise('sq', 'Squat')],
        memberIds: ['m1', 'm2'],
        authorId: 'admin-1',
        assignedByName: 'Coach Vinay',
        startedAt: start,
        endsAt: planEndsAt(start, 1),
      );
      for (final doc in docs) {
        expect(doc['assignedBy'], 'admin-1');
        expect(doc['assignedByName'], 'Coach Vinay');
        expect((doc['startedAt']! as Timestamp).toDate().toUtc(), start);
        expect(
          (doc['endsAt']! as Timestamp).toDate().toUtc(),
          DateTime.utc(2026, 12, 13, 4),
        );
      }
    });

    test('a blank coach name is left off', () {
      final [doc] = assignmentDocuments(
        plan: plan(['sq']),
        library: [exercise('sq', 'Squat')],
        memberIds: ['m1'],
        authorId: 'admin-1',
        assignedByName: '',
      );
      expect(doc.containsKey('assignedByName'), isFalse);
    });
  });

  group('editing an assigned plan', () {
    AssignedPlan assigned(List<PlanExercise> exercises) {
      return AssignedPlan(
        base: const BaseFields(id: 'assign-1'),
        memberId: 'member-1',
        planId: 'plan-1',
        title: 'Leg day',
        exercises: exercises,
        currentIndex: 1,
        status: AssignedPlanStatus.active,
        weeks: 4,
      );
    }

    PlanExercise copy(String id, String name) => PlanExercise(
      exerciseId: id,
      name: name,
      sets: 3,
      reps: 10,
      note: 'Keep the copy',
    );

    test('the builder sees the member copy, still tied to the template id', () {
      final template = templateFromAssignment(
        assigned([
          copy('a', 'Squat'),
          PlanExercise(
            exerciseId: 'b',
            name: 'Lunge',
            sets: 4,
            reps: 8,
            note: 'Slow',
            week: 2,
            day: 3,
            dayTitle: 'Quads',
          ),
        ]),
      );

      expect(template.id, 'plan-1');
      expect(template.title, 'Leg day');
      expect(template.weeks, 4);
      expect(template.items.map((item) => item.exerciseId), ['a', 'b']);
      expect(template.items[1].sets, 4);
      expect(template.items[1].reps, 8);
      expect(template.items[1].note, 'Slow');
      expect(template.items[1].week, 2);
      expect(template.items[1].day, 3);
      expect(template.items[1].dayTitle, 'Quads');
    });

    test(
      'a renamed library exercise is snapshotted again, in the new order',
      () {
        final result = exercisesForAssignmentUpdate(
          edited: WorkoutPlan(
            base: const BaseFields(id: 'plan-1'),
            title: 'Leg day',
            items: const [
              PlanItem(exerciseId: 'b', sets: 2, reps: 12),
              PlanItem(exerciseId: 'a', sets: 5, reps: 5),
            ],
          ),
          library: [
            exercise('a', 'Back squat', sets: 3, reps: 8),
            exercise('b', 'Walking lunge'),
          ],
          previous: [copy('a', 'Squat'), copy('b', 'Lunge')],
        );

        expect(result.map((item) => item.exerciseId), ['b', 'a']);
        expect(result[0].name, 'Walking lunge');
        expect(result[0].sets, 2);
        expect(result[1].name, 'Back squat');
        expect(result[1].sets, 5);
        expect(result[1].reps, 5);
      },
    );

    test('an exercise gone from the library keeps the copy the member has', () {
      final kept = copy('gone', 'Old move');
      final result = exercisesForAssignmentUpdate(
        edited: WorkoutPlan(
          base: const BaseFields(id: 'plan-1'),
          title: 'Leg day',
          items: const [
            PlanItem(exerciseId: 'gone', sets: 9, reps: 9),
            PlanItem(exerciseId: 'a'),
          ],
        ),
        library: [exercise('a', 'Squat')],
        previous: [kept],
      );

      expect(result.map((item) => item.name), ['Old move', 'Squat']);
      expect(result.first.sets, 3);
      expect(result.first.note, 'Keep the copy');
    });

    test('an exercise in neither the library nor the copy is left out', () {
      final result = exercisesForAssignmentUpdate(
        edited: WorkoutPlan(
          base: const BaseFields(id: 'plan-1'),
          title: 'Leg day',
          items: const [PlanItem(exerciseId: 'missing')],
        ),
        library: const [],
        previous: const [],
      );

      expect(result, isEmpty);
    });
  });

  group('WorkoutSchedule and scheduled assignments', () {
    test('computes Daily, Every 3 days, Every 8 days and upcoming dates', () {
      final start = fromIstWallClock(2026, 12, 11);
      final daily = WorkoutSchedule(
        frequency: ScheduleFrequency.daily,
        intervalDays: 1,
        durationDays: 30,
        startDate: start,
      );
      expect(daily.isScheduledOn(start), isTrue);
      expect(daily.isScheduledOn(start.add(const Duration(days: 29))), isTrue);
      expect(daily.isScheduledOn(start.add(const Duration(days: 30))), isFalse);
      expect(daily.nextScheduledDates(from: start, limit: 5).length, 5);

      final every3 = WorkoutSchedule(
        frequency: ScheduleFrequency.every3Days,
        intervalDays: 3,
        durationDays: 30,
        startDate: start,
      );
      expect(every3.isScheduledOn(start), isTrue);
      expect(every3.isScheduledOn(start.add(const Duration(days: 1))), isFalse);
      expect(every3.isScheduledOn(start.add(const Duration(days: 3))), isTrue);
      expect(
        every3.nextScheduledDates(from: start, limit: 4).map(istDateKey),
        ['2026-12-11', '2026-12-14', '2026-12-17', '2026-12-20'],
      );

      final every8 = WorkoutSchedule(
        frequency: ScheduleFrequency.every8Days,
        intervalDays: 8,
        durationDays: 60,
        startDate: start,
      );
      expect(
        every8.nextScheduledDates(from: start, limit: 4).map(istDateKey),
        ['2026-12-11', '2026-12-19', '2026-12-27', '2027-01-04'],
      );
    });

    test('assignmentDocuments embeds schedule and category', () {
      final start = fromIstWallClock(2026, 12, 11);
      final schedule = WorkoutSchedule(
        frequency: ScheduleFrequency.every3Days,
        intervalDays: 3,
        durationDays: 30,
        startDate: start,
      );
      final docs = assignmentDocuments(
        plan: WorkoutPlan(
          base: const BaseFields(id: 'plan-1'),
          title: 'Biceps Workout',
          category: 'Biceps',
          exerciseRefs: ['a'],
        ),
        library: [exercise('a', 'Barbell Curl')],
        memberIds: ['m1'],
        authorId: 'staff-1',
        schedule: schedule,
      );
      expect(docs.single['category'], 'Biceps');
      expect((docs.single['schedule'] as Map)['intervalDays'], 3);
      expect((docs.single['schedule'] as Map)['durationDays'], 30);
    });

    test('scheduled AssignedPlan wraps currentIndex until endDate', () {
      final start = fromIstWallClock(2026, 12, 11);
      final assigned = AssignedPlan(
        base: const BaseFields(id: 'ap-1'),
        memberId: 'm1',
        planId: 'p1',
        title: 'Chest Daily',
        exercises: const [PlanExercise(exerciseId: 'a', name: 'Bench Press')],
        currentIndex: 0,
        status: AssignedPlanStatus.active,
        schedule: WorkoutSchedule(
          frequency: ScheduleFrequency.daily,
          intervalDays: 1,
          durationDays: 30,
          startDate: start,
        ),
      );
      final updateDay1 = assigned.advanceUpdate(start);
      expect(updateDay1['currentIndex'], 0);
      expect(updateDay1['status'], AssignedPlanStatus.active.name);
      expect(updateDay1['lastCompletedDateKey'], '2026-12-11');
      expect(kDefaultWorkoutCategories, containsAll(['Biceps', 'Cardio', 'Abs']));
    });
  });
}

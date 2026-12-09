import 'package:deepfitness/admin/domain/plan_assignment.dart';
import 'package:deepfitness/core/models/assigned_plan.dart';
import 'package:deepfitness/core/models/base_fields.dart';
import 'package:deepfitness/core/models/completion_log.dart';
import 'package:deepfitness/core/models/exercise.dart';
import 'package:deepfitness/core/models/workout_plan.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('WorkoutPlan & AssignedPlan v2 week/day grouping & targets', () {
    test('legacy assigned plan defaults to week 1, day 1 and keeps sequential lock', () {
      final legacy = AssignedPlan.fromMap({
        'memberId': 'm1',
        'title': 'Push',
        'exercises': [
          {'exerciseId': 'ex-1', 'name': 'Bench'},
          {'exerciseId': 'ex-2', 'name': 'Press'},
        ],
        'currentIndex': 0,
        'status': 'active',
      }, 'p1');

      expect(legacy.weeks, 1);
      expect(legacy.currentWeek, 1);
      expect(legacy.currentDay, 1);
      expect(legacy.dayGroups, hasLength(1));
      expect(legacy.dayGroups.single.exercises, hasLength(2));
      expect(legacy.dayGroups.single.isCurrent, isTrue);
      expect(legacy.exercises.first.restSeconds, 60);
      expect(legacy.exercises.first.effectiveSetTargets, hasLength(3));
      expect(legacy.isLocked(0), isFalse);
      expect(legacy.isLocked(1), isTrue);
    });

    test('multi-day plan groups days and unlocks day 2 after day 1 finishes', () {
      final template = WorkoutPlan(
        base: const BaseFields(id: 'tpl-1'),
        title: 'Hypertrophy Block',
        weeks: 4,
        items: const [
          PlanItem(
            exerciseId: 'a',
            week: 1,
            day: 1,
            dayTitle: 'Push · Chest & Tri',
            sets: 4,
            reps: 12,
            targetWeightKg: 10,
            restSeconds: 60,
            setTargets: [
              SetTarget(reps: 12, weightKg: 10),
              SetTarget(reps: 12, weightKg: 12),
              SetTarget(reps: 10, weightKg: 12, toFailure: true),
            ],
          ),
          PlanItem(
            exerciseId: 'b',
            week: 1,
            day: 1,
            dayTitle: 'Push · Chest & Tri',
          ),
          PlanItem(
            exerciseId: 'c',
            week: 1,
            day: 2,
            dayTitle: 'Pull · Back & Bi',
            restSeconds: 90,
          ),
        ],
      );

      final library = const [
        Exercise(
          base: BaseFields(id: 'a'),
          name: 'Mace 360 Swing',
          equipment: 'Steel mace',
          difficulty: 'intermediate',
        ),
        Exercise(
          base: BaseFields(id: 'b'),
          name: 'Push Up',
          equipment: 'Body weight',
          difficulty: 'beginner',
        ),
        Exercise(
          base: BaseFields(id: 'c'),
          name: 'Row',
          equipment: 'Dumbbell',
          difficulty: 'intermediate',
        ),
      ];

      final docs = assignmentDocuments(
        plan: template,
        library: library,
        memberIds: const ['m1'],
        authorId: 'trainer-1',
        assignedByName: 'Coach Vinay',
      );
      final assigned = AssignedPlan.fromMap(
        docs.single.cast<String, dynamic>(),
        'ap-1',
      );

      expect(assigned.weeks, 4);
      expect(assigned.assignedByName, 'Coach Vinay');
      expect(assigned.exercises.first.equipment, 'Steel mace');
      expect(assigned.exercises.first.difficulty, 'intermediate');
      expect(assigned.exercises.first.setTargets, hasLength(3));
      expect(assigned.exercises.first.setTargets.last.toFailure, isTrue);

      final groups = assigned.dayGroups;
      expect(groups, hasLength(2));
      expect(groups[0].title, 'Push · Chest & Tri');
      expect(groups[0].isCurrent, isTrue);
      expect(groups[0].isLocked, isFalse);
      expect(groups[1].title, 'Pull · Back & Bi');
      expect(groups[1].isLocked, isTrue);
      expect(assigned.isDayLocked(1, 1), isFalse);
      expect(assigned.isDayLocked(1, 2), isTrue);

      // Advance past Day 1 (indices 0 and 1) -> Day 2 unlocks.
      final day2 = AssignedPlan.fromMap({
        ...docs.single.cast<String, dynamic>(),
        'currentIndex': 2,
      }, 'ap-1');
      expect(day2.currentDay, 2);
      expect(day2.currentDayTitle, 'Pull · Back & Bi');
      expect(day2.dayGroups[0].isDone, isTrue);
      expect(day2.dayGroups[1].isCurrent, isTrue);
      expect(day2.isDayLocked(1, 2), isFalse);
    });
  });

  group('CompletionLog v2 per-set logging & duration', () {
    test('computes volumeKg from logged sets and keeps legacy volume intact', () {
      final started = DateTime(2026, 12, 8, 7, 0);
      final map = CompletionLog.create(
        memberId: 'm1',
        assignedPlanId: 'ap-1',
        exerciseName: 'Mace 360 Swing',
        exerciseId: 'a',
        exerciseIndex: 0,
        planTitle: 'Hypertrophy Block',
        setsDone: 3,
        repsDone: 12,
        skipped: false,
        week: 1,
        day: 1,
        workoutSessionId: 'ws-1',
        startedAt: started,
        sets: [
          LoggedSet(reps: 12, weightKg: 10, completedAt: started),
          LoggedSet(reps: 12, weightKg: 12, completedAt: started),
          LoggedSet(reps: 10, weightKg: 12, toFailure: true, completedAt: started),
        ],
      );

      expect(map['volumeKg'], closeTo(12 * 10 + 12 * 12 + 10 * 12, 0.001));
      expect(map['week'], 1);
      expect(map['day'], 1);
      expect(map['workoutSessionId'], 'ws-1');

      final parsed = CompletionLog.fromMap(
        map.cast<String, dynamic>(),
        'ap-1_0',
      );
      expect(parsed.sets, hasLength(3));
      expect(parsed.sets.last.toFailure, isTrue);
      expect(parsed.totalVolumeKg, closeTo(384, 0.001));
      expect(parsed.volume, 36);
      expect(parsed.isPersonalBest, isFalse);
    });

    test('a skipped exercise records zero volumeKg and drops sets', () {
      final map = CompletionLog.create(
        memberId: 'm1',
        assignedPlanId: 'ap-1',
        exerciseName: 'Squat',
        exerciseId: 'a',
        exerciseIndex: 0,
        planTitle: 'Leg day',
        setsDone: 3,
        repsDone: 10,
        skipped: true,
        skipReason: 'Injury',
        sets: const [LoggedSet(reps: 10, weightKg: 50)],
      );
      expect(map['volumeKg'], 0.0);
      expect(map.containsKey('sets'), isFalse);
    });
  });
}

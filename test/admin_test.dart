import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:deepfitness/admin/domain/plan_assignment.dart';
import 'package:deepfitness/admin/presentation/admin_member_detail_screen.dart';
import 'package:deepfitness/app/router.dart';
import 'package:deepfitness/core/models/assigned_plan.dart';
import 'package:deepfitness/core/models/base_fields.dart';
import 'package:deepfitness/core/models/completion_log.dart';
import 'package:deepfitness/core/models/exercise.dart';
import 'package:deepfitness/core/models/member.dart';
import 'package:deepfitness/core/models/muscle_group.dart';
import 'package:deepfitness/core/models/workout_plan.dart';
import 'package:deepfitness/features/workout_report/domain/report_range.dart';
import 'package:flutter_test/flutter_test.dart';

Exercise _exercise(String id, {int sets = 3, int reps = 10}) => Exercise(
  base: BaseFields(id: id),
  name: id.toUpperCase(),
  defaultSets: sets,
  defaultReps: reps,
);

void main() {
  group('staffGate', () {
    test('a member on a dashboard path is sent to the denied page', () {
      expect(staffGate('/admin/members', UserRole.member), staffDeniedPath);
      expect(staffGate('/admin', UserRole.member), staffDeniedPath);
      expect(staffGate('/admin/members/abc', UserRole.member), staffDeniedPath);
    });

    test('the denied page itself never redirects', () {
      expect(staffGate(staffDeniedPath, UserRole.member), isNull);
      expect(staffGate(staffDeniedPath, UserRole.trainer), isNull);
    });

    test('admins and trainers pass; notices stays admin-only', () {
      expect(staffGate('/admin/members', UserRole.trainer), isNull);
      expect(staffGate('/admin/members', UserRole.admin), isNull);
      expect(
        staffGate('/admin/announcements', UserRole.trainer),
        '/admin/members',
      );
      expect(staffGate('/admin/announcements', UserRole.admin), isNull);
    });

    test('member paths are not the gate\'s business', () {
      expect(staffGate('/', UserRole.member), isNull);
      expect(staffGate('/classes', UserRole.member), isNull);
    });

    test('only /admin and /admin/… count as dashboard paths', () {
      expect(isAdminPath('/admin'), isTrue);
      expect(isAdminPath('/admin/plans'), isTrue);
      expect(isAdminPath('/admin-anything'), isFalse);
      expect(isAdminPath(staffDeniedPath), isFalse);
    });
  });

  group('audit stamps', () {
    test('onUpdate with no uid writes no updatedBy at all', () {
      expect(BaseFields.onUpdate().keys, ['updatedAt']);
      expect(BaseFields.onUpdate(by: '').containsKey('updatedBy'), isFalse);
    });

    test('onUpdate with a uid stamps it', () {
      expect(BaseFields.onUpdate(by: 'staff-1')['updatedBy'], 'staff-1');
    });

    test('onDelete records the deleter and the time', () {
      final data = BaseFields.onDelete(by: 'staff-1');
      expect(data['deletedBy'], 'staff-1');
      expect(data['deletedAt'], isA<FieldValue>());
    });

    test('onRestore clears both delete fields', () {
      final data = BaseFields.onRestore(by: 'staff-1');
      expect(data['deletedAt'], isNull);
      expect(data.containsKey('deletedAt'), isTrue);
      expect(data['deletedBy'], isNull);
      expect(data['updatedBy'], 'staff-1');
    });

    test('old documents read the stamps as null', () {
      final base = BaseFields.fromMap('x', const {});
      expect(base.updatedBy, isNull);
      expect(base.deletedBy, isNull);
      expect(
        BaseFields.fromMap('x', const {
          'updatedBy': 'u',
          'deletedBy': 'd',
        }).updatedBy,
        'u',
      );
    });

    test('the member progress write still carries only its three keys', () {
      final plan = AssignedPlan.fromMap({
        'memberId': 'member-1',
        'title': 'Plan',
        'exercises': [
          {'exerciseId': 'a', 'name': 'A'},
          {'exerciseId': 'b', 'name': 'B'},
        ],
        'currentIndex': 0,
        'status': 'active',
      }, 'p');
      expect(plan.advanceUpdate().keys.toSet(), {
        'currentIndex',
        'status',
        'updatedAt',
      });
    });
  });

  group('duplicatePlanFrom', () {
    final library = [_exercise('a', sets: 4, reps: 8), _exercise('b')];

    test('a plan with items is copied whole under a new title', () {
      final plan = WorkoutPlan(
        base: const BaseFields(id: 'p1'),
        title: 'Legs',
        description: 'Heavy day',
        items: const [
          PlanItem(exerciseId: 'a', sets: 5, reps: 5, note: 'Slow'),
          PlanItem(exerciseId: 'b', note: ''),
        ],
      );
      final copy = duplicatePlanFrom(plan: plan, library: library);

      expect(copy.title, 'Copy of Legs');
      expect(copy.id, isEmpty);
      expect(copy.description, 'Heavy day');
      expect(copy.items.first.sets, 5);
      expect(copy.items.first.note, 'Slow');
      // An item with no override takes the library default.
      expect(copy.items.last.sets, 3);
      expect(copy.items.last.reps, 10);
    });

    test('a plan with only exerciseRefs gets one filled item per ref', () {
      final old = WorkoutPlan.fromMap({
        'title': 'Old plan',
        'exerciseRefs': ['a', 'b'],
      }, 'p2');
      final copy = duplicatePlanFrom(plan: old, library: library);
      final data = copy.toFirestore();

      expect(copy.items, hasLength(2));
      expect(data['items'], isNotEmpty);
      expect(data['exerciseRefs'], ['a', 'b']);
      expect(copy.items.first.sets, 4);
      expect(copy.items.first.reps, 8);
    });

    test('the copy assigns the same exercises as the original', () {
      final old = WorkoutPlan.fromMap({
        'title': 'Old plan',
        'exerciseRefs': ['a', 'b'],
      }, 'p2');
      final copy = duplicatePlanFrom(plan: old, library: library);

      List<Map<String, Object?>> snap(WorkoutPlan plan) => [
        for (final exercise in snapshotExercises(plan: plan, library: library))
          exercise.toMap(),
      ];
      expect(snap(copy), snap(old));
    });

    test('an exercise gone from the library is kept, not dropped', () {
      final plan = WorkoutPlan(
        base: const BaseFields(id: 'p3'),
        title: 'Mixed',
        exerciseRefs: const ['a', 'gone'],
      );
      final copy = duplicatePlanFrom(plan: plan, library: library);
      expect(copy.exerciseRefs, ['a', 'gone']);
      expect(copy.items.last.sets, isNull);
    });
  });

  group('muscle groups', () {
    MuscleGroup group(String name, int order) => MuscleGroup(
      base: BaseFields(id: name),
      name: name,
      sortOrder: order,
    );

    test('the picker lists groups by sort order, then name', () {
      expect(
        muscleGroupChoices([
          group('Legs', 2),
          group('Back', 1),
          group('Arms', 1),
        ], ''),
        ['Arms', 'Back', 'Legs'],
      );
    });

    test('an exercise keeps a value the list no longer has', () {
      expect(muscleGroupChoices([group('Back', 0)], 'Glutes'), [
        'Glutes',
        'Back',
      ]);
      expect(muscleGroupChoices([group('Back', 0)], 'Back'), ['Back']);
    });
  });

  group('member detail report', () {
    final range = ReportRange.month(DateTime(2026, 12, 3));
    CompletionLog log(DateTime at) => CompletionLog(
      base: BaseFields(id: 'l${at.millisecondsSinceEpoch}'),
      memberId: 'm',
      assignedPlanId: 'p',
      exerciseName: 'Squat',
      setsDone: 3,
      skipped: false,
      completedAt: at,
      repsDone: 10,
    );

    test('only logs inside the range are counted', () {
      final report = reportFromHistory(
        range: range,
        logs: [log(DateTime(2026, 12, 2)), log(DateTime(2026, 10, 1))],
        capped: false,
      );
      expect(report.completed, 1);
      expect(report.truncated, isFalse);
    });

    test('a capped page that ends inside the range is marked truncated', () {
      final report = reportFromHistory(
        range: range,
        logs: [log(DateTime(2026, 12, 2)), log(DateTime(2026, 11, 20))],
        capped: true,
      );
      expect(report.truncated, isTrue);
    });

    test('a capped page that reaches past the range start is complete', () {
      final report = reportFromHistory(
        range: range,
        logs: [log(DateTime(2026, 12, 2)), log(DateTime(2026, 10, 1))],
        capped: true,
      );
      expect(report.truncated, isFalse);
    });
  });
}

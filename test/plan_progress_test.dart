import 'package:deepfitness/core/models/assigned_plan.dart';
import 'package:deepfitness/core/models/base_fields.dart';
import 'package:deepfitness/core/repositories/repository_failure.dart';
import 'package:deepfitness/features/workout_plan/domain/plan_progress.dart';
import 'package:flutter_test/flutter_test.dart';

/// The checks `recordOutcome` runs inside its transaction, against the plan
/// as Firestore holds it at that moment.
void main() {
  AssignedPlan live({
    int currentIndex = 0,
    AssignedPlanStatus status = AssignedPlanStatus.active,
  }) {
    return AssignedPlan(
      base: const BaseFields(id: 'plan-1'),
      memberId: 'member-1',
      planId: 'tpl-1',
      title: 'Push',
      exercises: const [
        PlanExercise(exerciseId: 'a', name: 'A'),
        PlanExercise(exerciseId: 'b', name: 'B'),
      ],
      currentIndex: currentIndex,
      status: status,
    );
  }

  test('the exercise at currentIndex, not yet recorded, may be recorded', () {
    expect(
      checkRecordable(
        live: live(),
        exerciseIndex: 0,
        exerciseId: 'a',
        progressExists: false,
      ),
      isNull,
    );
  });

  test('a second record at the same index is a conflict', () {
    final refusal = checkRecordable(
      live: live(),
      exerciseIndex: 0,
      exerciseId: 'a',
      progressExists: true,
    );
    expect(refusal?.kind, FailureKind.conflict);
  });

  test('an exercise the plan has already moved past is a conflict', () {
    // Another device recorded it first and the index moved on.
    final refusal = checkRecordable(
      live: live(currentIndex: 1),
      exerciseIndex: 0,
      exerciseId: 'a',
      progressExists: false,
    );
    expect(refusal?.kind, FailureKind.conflict);
  });

  test('a locked exercise cannot be recorded', () {
    final refusal = checkRecordable(
      live: live(),
      exerciseIndex: 1,
      exerciseId: 'b',
      progressExists: false,
    );
    expect(refusal?.kind, FailureKind.conflict);
  });

  test('a mismatched exercise at the index is refused', () {
    final refusal = checkRecordable(
      live: live(),
      exerciseIndex: 0,
      exerciseId: 'b',
      progressExists: false,
    );
    expect(refusal, isNotNull);
  });

  test('a finished or cancelled plan records nothing', () {
    expect(
      checkRecordable(
        live: live(currentIndex: 2, status: AssignedPlanStatus.completed),
        exerciseIndex: 2,
        exerciseId: 'a',
        progressExists: false,
      ),
      isNotNull,
    );
    expect(
      checkRecordable(
        live: live(status: AssignedPlanStatus.cancelled),
        exerciseIndex: 0,
        exerciseId: 'a',
        progressExists: false,
      ),
      isNotNull,
    );
  });

  test('the progress record carries what the rules check', () {
    final doc = progressDocument(
      memberId: 'member-1',
      exerciseIndex: 0,
      exercise: const PlanExercise(
        exerciseId: 'a',
        name: 'A',
        reps: 8,
        note: 'Slow',
      ),
      skipped: false,
      setsDone: 3,
      repsDone: 8,
    );
    expect(doc['memberId'], 'member-1');
    expect(doc['exerciseIndex'], 0);
    expect(doc['outcome'], 'completed');
    expect(doc['repsDone'], 8);
    expect(doc['note'], 'Slow');
    expect(doc['skipReason'], isNull);
  });
}

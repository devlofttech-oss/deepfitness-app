import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:deepfitness/core/models/assigned_plan.dart';
import 'package:deepfitness/core/models/completion_log.dart';
import 'package:deepfitness/core/repositories/base_repository.dart';
import 'package:deepfitness/core/repositories/repository_failure.dart';
import 'package:deepfitness/features/auth/data/member_repository.dart';
import 'package:deepfitness/features/workout_plan/domain/plan_progress.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final assignedPlanRepositoryProvider = Provider<AssignedPlanRepository>(
  (ref) => AssignedPlanRepository(ref.watch(firestoreProvider)),
);

/// Reads a member's assigned plans and records their progress through one.
class AssignedPlanRepository extends BaseRepository {
  const AssignedPlanRepository(super.firestore);

  Query<Map<String, dynamic>> _forMember(String memberId) {
    return notDeleted(
      firestore
          .collection(Collections.assignedPlans)
          .where('memberId', isEqualTo: memberId),
    ).orderBy('assignedAt', descending: true);
  }

  /// Most active plans the home screen renders. One more is requested so a
  /// member over the cap is told, rather than a plan silently going missing.
  static const activeCap = 20;

  /// Watches the member's active plans, newest first, up to
  /// [activeCap] + 1 documents.
  Stream<List<AssignedPlan>> watchActive(String memberId) {
    return notDeleted(
          firestore
              .collection(Collections.assignedPlans)
              .where('memberId', isEqualTo: memberId)
              .where('status', isEqualTo: AssignedPlanStatus.active.name),
        )
        .orderBy('assignedAt', descending: true)
        .limit(activeCap + 1)
        .snapshots()
        .map(
          (snapshot) => snapshot.docs
              .map((doc) => AssignedPlan.fromFirestore(doc, null))
              .toList(growable: false),
        );
  }

  /// Watches one assignment, so the plan a member picked on the home screen
  /// stays on screen as it advances, including once it completes.
  Stream<AssignedPlan?> watchById(String assignedPlanId) {
    return firestore
        .collection(Collections.assignedPlans)
        .doc(assignedPlanId)
        .snapshots()
        .map((snapshot) {
          if (!snapshot.exists) return null;
          final plan = AssignedPlan.fromFirestore(snapshot, null);
          return plan.base.isDeleted ? null : plan;
        });
  }

  /// Watches the member's newest plan of any status.
  ///
  /// The fallback when nothing is active, so a member who has just finished
  /// their only plan still sees it rather than an empty screen.
  Stream<AssignedPlan?> watchCurrent(String memberId) {
    return _forMember(memberId).limit(1).snapshots().map((snapshot) {
      if (snapshot.docs.isEmpty) return null;
      return AssignedPlan.fromFirestore(snapshot.docs.first, null);
    });
  }

  /// One page of the member's plan history, newest first.
  Future<Page<AssignedPlan>> history(
    String memberId, {
    int limit = 20,
    DocumentSnapshot<Map<String, dynamic>>? startAfter,
  }) {
    return paginate<AssignedPlan>(
      _forMember(memberId),
      map: (doc) => AssignedPlan.fromFirestore(doc, null),
      limit: limit,
      startAfter: startAfter,
    );
  }

  /// The logs written against one plan, oldest first.
  ///
  /// The plan document stores progress as a single index, so which of the
  /// finished exercises were skipped rather than completed is only known
  /// from the logs. The plan screen needs it to show the two apart.
  Stream<List<CompletionLog>> watchLogsForPlan({
    required String memberId,
    required String assignedPlanId,
  }) {
    return firestore
        .collection(Collections.completionLogs)
        .where('memberId', isEqualTo: memberId)
        .where('assignedPlanId', isEqualTo: assignedPlanId)
        .orderBy('completedAt')
        .snapshots()
        .map(
          (snapshot) => snapshot.docs
              .map((doc) => CompletionLog.fromFirestore(doc, null))
              .toList(growable: false),
        );
  }

  /// Records an exercise as completed or skipped and moves the unlock on.
  ///
  /// One transaction writes the completion log, the progress document and
  /// the advance, after re-reading the plan: the exercise must be the one
  /// at `currentIndex` and not already recorded. Nothing is queued, so with
  /// no connection the transaction fails and the plan does not move — a
  /// dropped connection can never advance the plan without logging it.
  ///
  /// The log and progress ids are fixed per exercise, so a retry cannot
  /// count it twice. The rules also refuse a lapsed member.
  ///
  /// A skip still advances. The member is never stuck on an exercise they
  /// cannot do, which is why the reason is required rather than the skip
  /// being refused.
  Future<void> recordOutcome({
    required AssignedPlan plan,
    required String memberId,
    required PlanExercise exercise,
    required int setsDone,
    required bool skipped,
    String? skipReason,
  }) {
    return guard(() async {
      if (skipped && (skipReason == null || skipReason.trim().isEmpty)) {
        throw const RepositoryFailure(
          FailureKind.invalidInput,
          'Pick a reason for skipping.',
        );
      }

      final exerciseIndex = plan.currentIndex;
      final planRef = firestore
          .collection(Collections.assignedPlans)
          .doc(plan.id);
      final progressRef = planRef
          .collection(Collections.progress)
          .doc('$exerciseIndex');
      final logRef = firestore
          .collection(Collections.completionLogs)
          .doc(
            CompletionLog.docId(
              assignedPlanId: plan.id,
              exerciseIndex: exerciseIndex,
            ),
          );

      await firestore.runTransaction((tx) async {
        final planSnapshot = await tx.get(planRef);
        if (!planSnapshot.exists) {
          throw const RepositoryFailure(
            FailureKind.notFound,
            'This plan is no longer available.',
          );
        }
        final live = AssignedPlan.fromFirestore(planSnapshot, null);
        final progressSnapshot = await tx.get(progressRef);

        final refusal = checkRecordable(
          live: live,
          exerciseIndex: exerciseIndex,
          exerciseId: exercise.exerciseId,
          progressExists: progressSnapshot.exists,
        );
        if (refusal != null) throw refusal;

        // The live snapshot, not the one the screen held.
        final recorded = live.exercises[exerciseIndex];
        final reason = skipped ? skipReason?.trim() : null;

        tx.set(
          logRef,
          CompletionLog.create(
            memberId: memberId,
            assignedPlanId: plan.id,
            exerciseName: recorded.name,
            exerciseId: recorded.exerciseId,
            exerciseIndex: exerciseIndex,
            planTitle: live.title,
            setsDone: setsDone,
            repsDone: recorded.reps,
            skipped: skipped,
            skipReason: reason,
          ),
        );
        tx.set(
          progressRef,
          progressDocument(
            memberId: memberId,
            exerciseIndex: exerciseIndex,
            exercise: recorded,
            skipped: skipped,
            setsDone: setsDone,
            repsDone: recorded.reps,
            skipReason: reason,
          ),
        );
        tx.update(planRef, live.advanceUpdate());
      });
    });
  }
}

import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:deepfitness/core/models/assigned_plan.dart';
import 'package:deepfitness/core/models/completion_log.dart';
import 'package:deepfitness/core/repositories/base_repository.dart';
import 'package:deepfitness/core/repositories/repository_failure.dart';
import 'package:deepfitness/core/services/analytics_events.dart';
import 'package:deepfitness/core/services/connectivity_service.dart';
import 'package:deepfitness/core/utils/ist_time.dart';
import 'package:deepfitness/features/auth/data/member_repository.dart';
import 'package:deepfitness/features/workout_plan/domain/plan_progress.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final assignedPlanRepositoryProvider = Provider<AssignedPlanRepository>((ref) {
  final connectivity = ref.watch(connectivityMonitorProvider);
  return AssignedPlanRepository(
    ref.watch(firestoreProvider),
    isOffline: () => connectivity.isOffline,
    analytics: ref.watch(analyticsEventsProvider),
  );
});

/// The analytics for one recorded outcome: `plan_started` for the first
/// exercise, then completed or skipped. Called only after the write
/// committed, so a failed attempt logs nothing.
void recordOutcomeEvents(
  AnalyticsEvents analytics, {
  required String assignedPlanId,
  required int exerciseIndex,
  required bool skipped,
}) {
  if (exerciseIndex == 0) analytics.planStarted(assignedPlanId);
  if (skipped) {
    analytics.exerciseSkipped(assignedPlanId);
  } else {
    analytics.exerciseCompleted(assignedPlanId, exerciseIndex);
  }
}

/// Reads a member's assigned plans and records their progress through one.
class AssignedPlanRepository extends BaseRepository {
  const AssignedPlanRepository(
    super.firestore, {
    this._isOffline,
    this.analytics = const AnalyticsEvents.disabled(),
  });

  /// Whether the device says it has no network. Null reads as online.
  final bool Function()? _isOffline;

  final AnalyticsEvents analytics;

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

  /// The most recent non-skipped completion log for [exerciseId], for the
  /// "Last time" card on Exercise Detail and Active Workout.
  Future<CompletionLog?> lastLogForExercise({
    required String memberId,
    required String exerciseId,
  }) {
    if (exerciseId.trim().isEmpty) return Future.value(null);
    return guard(() async {
      final snapshot = await firestore
          .collection(Collections.completionLogs)
          .where('memberId', isEqualTo: memberId)
          .where('exerciseId', isEqualTo: exerciseId)
          .orderBy('completedAt', descending: true)
          .limit(5)
          .get();
      for (final doc in snapshot.docs) {
        final log = CompletionLog.fromFirestore(doc, null);
        if (!log.skipped) return log;
      }
      return null;
    });
  }

  /// Records an exercise as completed or skipped and moves the unlock on.
  ///
  /// Uses a [WriteBatch] so workout logging queues seamlessly in Firestore's
  /// offline persistence cache and syncs on reconnection. Deterministic doc
  /// ids (`{planId}_{index}` and `progress/{index}`) combined with create-only
  /// security rules guarantee an offline retry cannot count an exercise twice.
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
    String? skipNote,
    List<LoggedSet> sets = const [],
    DateTime? startedAt,
    String? workoutSessionId,
  }) async {
    final exerciseIndex = plan.currentIndex;
    final offline = _isOffline?.call() ?? false;

    await guard(operation: 'recordOutcome', () async {
      if (skipped && (skipReason == null || skipReason.trim().isEmpty)) {
        throw const RepositoryFailure(
          FailureKind.invalidInput,
          'Pick a reason for skipping.',
        );
      }

      final now = DateTime.now();
      final scheduledDateKey = plan.isScheduled ? istDateKey(now) : null;
      final refusal = checkRecordable(
        live: plan,
        exerciseIndex: exerciseIndex,
        exerciseId: exercise.exerciseId,
        progressExists: false,
        now: now,
      );
      if (refusal != null) throw refusal;

      final recorded = plan.exercises[exerciseIndex];
      final reason = skipped ? skipReason?.trim() : null;
      final note = skipped ? skipNote?.trim() : null;
      final cleanNote = note == null || note.isEmpty ? null : note;

      final planRef = firestore
          .collection(Collections.assignedPlans)
          .doc(plan.id);
      final progressDocId = scheduledDateKey == null
          ? '$exerciseIndex'
          : '${scheduledDateKey}_$exerciseIndex';
      final progressRef = planRef
          .collection(Collections.progress)
          .doc(progressDocId);
      final logRef = firestore
          .collection(Collections.completionLogs)
          .doc(
            CompletionLog.docId(
              assignedPlanId: plan.id,
              exerciseIndex: exerciseIndex,
              scheduledDateKey: scheduledDateKey,
            ),
          );

      final effectiveSetsDone = !skipped && sets.isNotEmpty
          ? sets.length
          : setsDone;
      final effectiveRepsDone = !skipped && sets.isNotEmpty
          ? (sets.fold<int>(0, (acc, s) => acc + s.reps) / sets.length).round()
          : recorded.reps;

      final batch = firestore.batch();
      batch.set(
        logRef,
        CompletionLog.create(
          memberId: memberId,
          assignedPlanId: plan.id,
          exerciseName: recorded.name,
          exerciseId: recorded.exerciseId,
          exerciseIndex: exerciseIndex,
          planTitle: plan.title,
          setsDone: effectiveSetsDone,
          repsDone: effectiveRepsDone,
          skipped: skipped,
          skipReason: reason,
          skipNote: cleanNote,
          planSize: plan.exercises.length,
          sets: sets,
          week: recorded.week,
          day: recorded.day,
          workoutSessionId: workoutSessionId,
          scheduledDateKey: scheduledDateKey,
          startedAt: startedAt,
        ),
      );
      batch.set(
        progressRef,
        progressDocument(
          memberId: memberId,
          exerciseIndex: exerciseIndex,
          exercise: recorded,
          skipped: skipped,
          setsDone: effectiveSetsDone,
          repsDone: effectiveRepsDone,
          skipReason: reason,
          skipNote: cleanNote,
          scheduledDateKey: scheduledDateKey,
        ),
      );
      batch.update(planRef, plan.advanceUpdate(now));

      if (offline) {
        // Queued into Firestore local persistence; do not block the UI on
        // server acknowledgment while offline.
        unawaited(
          batch.commit().then(
            (_) => recordOutcomeEvents(
              analytics,
              assignedPlanId: plan.id,
              exerciseIndex: exerciseIndex,
              skipped: skipped,
            ),
            onError: (Object _, StackTrace _) {},
          ),
        );
        return;
      }

      await batch.commit();
    });

    if (!offline) {
      recordOutcomeEvents(
        analytics,
        assignedPlanId: plan.id,
        exerciseIndex: exerciseIndex,
        skipped: skipped,
      );
    }
  }
}

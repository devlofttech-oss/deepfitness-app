import 'dart:async';

import 'package:deepfitness/core/constants/app_constants.dart';
import 'package:deepfitness/core/models/assigned_plan.dart';
import 'package:deepfitness/core/models/completion_log.dart';
import 'package:deepfitness/core/repositories/repository_failure.dart';
import 'package:deepfitness/features/auth/application/auth_controller.dart';
import 'package:deepfitness/features/workout_plan/data/assigned_plan_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The member's active plans, newest first: at most
/// [AssignedPlanRepository.activeCap] + 1, so the screen can tell when some
/// were left out.
final activePlansProvider = StreamProvider<List<AssignedPlan>>((ref) {
  final memberId = ref.watch(authControllerProvider).value?.member?.id;
  if (memberId == null) return Stream.value(const []);
  return ref.watch(assignedPlanRepositoryProvider).watchActive(memberId);
});

/// The newest plan of any status, the fallback when none is active.
final latestPlanProvider = StreamProvider<AssignedPlan?>((ref) {
  final memberId = ref.watch(authControllerProvider).value?.member?.id;
  if (memberId == null) return Stream.value(null);
  return ref.watch(assignedPlanRepositoryProvider).watchCurrent(memberId);
});

/// The member's default plan: the newest active one, or the newest of any
/// status when none is active. What `/plan` opens when nothing was picked.
final currentPlanProvider = Provider<AsyncValue<AssignedPlan?>>((ref) {
  final active = ref.watch(activePlansProvider);
  return switch (active) {
    AsyncData(:final value) when value.isNotEmpty => AsyncData(value.first),
    AsyncData() => ref.watch(latestPlanProvider),
    AsyncError(:final error, :final stackTrace) => AsyncError(
      error,
      stackTrace,
    ),
    _ => const AsyncLoading(),
  };
});

/// The assignment the member opened from the home screen, or null for the
/// default. Selection lives here rather than in the route, so `/plan` and
/// `/plan/exercise` keep working as plain links.
final selectedPlanIdProvider = NotifierProvider<SelectedPlanId, String?>(
  SelectedPlanId.new,
);

class SelectedPlanId extends Notifier<String?> {
  @override
  String? build() => null;

  void select(String? assignedPlanId) => state = assignedPlanId;
}

/// One assignment, watched by id.
final assignedPlanByIdProvider = StreamProvider.family<AssignedPlan?, String>(
  (ref, id) => ref.watch(assignedPlanRepositoryProvider).watchById(id),
);

/// The plan the plan and exercise screens show: the one picked, otherwise
/// the default. Completing one plan therefore never advances another.
final planOnScreenProvider = Provider<AsyncValue<AssignedPlan?>>((ref) {
  final selected = ref.watch(selectedPlanIdProvider);
  if (selected == null) return ref.watch(currentPlanProvider);
  return ref.watch(assignedPlanByIdProvider(selected));
});

/// Every plan the member has been assigned, newest first.
final planHistoryProvider = FutureProvider<List<AssignedPlan>>((ref) async {
  final memberId = ref.watch(authControllerProvider).value?.member?.id;
  if (memberId == null) return const [];
  final page = await ref
      .watch(assignedPlanRepositoryProvider)
      .history(memberId);
  return page.items;
});

final planProgressControllerProvider =
    AsyncNotifierProvider<PlanProgressController, void>(
      PlanProgressController.new,
    );

/// Records completions and skips against the current plan.
class PlanProgressController extends AsyncNotifier<void> {
  @override
  FutureOr<void> build() {}

  Future<bool> complete({
    required AssignedPlan plan,
    required PlanExercise exercise,
    required int setsDone,
    List<LoggedSet> sets = const [],
    DateTime? startedAt,
    String? workoutSessionId,
  }) {
    return _record(
      plan: plan,
      exercise: exercise,
      setsDone: setsDone,
      skipped: false,
      sets: sets,
      startedAt: startedAt,
      workoutSessionId: workoutSessionId,
    );
  }

  /// Skips the current exercise. The reason is required by the document:
  /// it is what makes a skipped exercise readable in a report rather than
  /// an unexplained gap.
  Future<bool> skip({
    required AssignedPlan plan,
    required PlanExercise exercise,
    required String reason,
    String? note,
    DateTime? startedAt,
    String? workoutSessionId,
  }) {
    if (reason.trim().isEmpty) return Future.value(false);
    return _record(
      plan: plan,
      exercise: exercise,
      setsDone: 0,
      skipped: true,
      skipReason: reason,
      skipNote: note,
      startedAt: startedAt,
      workoutSessionId: workoutSessionId,
    );
  }

  Future<bool> _record({
    required AssignedPlan plan,
    required PlanExercise exercise,
    required int setsDone,
    required bool skipped,
    String? skipReason,
    String? skipNote,
    List<LoggedSet> sets = const [],
    DateTime? startedAt,
    String? workoutSessionId,
  }) async {
    final session = ref.read(authControllerProvider).value;
    final memberId = session?.member?.id;
    if (memberId == null) return false;
    if (session?.isLapsed ?? false) {
      state = AsyncError(
        const RepositoryFailure(
          FailureKind.permissionDenied,
          AppConstants.lapsedActionMessage,
        ),
        StackTrace.current,
      );
      return false;
    }

    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      await ref
          .read(assignedPlanRepositoryProvider)
          .recordOutcome(
            plan: plan,
            memberId: memberId,
            exercise: exercise,
            setsDone: setsDone,
            skipped: skipped,
            skipReason: skipReason,
            skipNote: skipNote,
            sets: sets,
            startedAt: startedAt,
            workoutSessionId: workoutSessionId,
          );
    });

    return !state.hasError;
  }
}

/// The logs for the plan on screen, so a finished exercise can be shown as
/// completed or skipped rather than just "done".
final planLogsProvider = StreamProvider.family<List<CompletionLog>, String>((
  ref,
  assignedPlanId,
) {
  final memberId = ref.watch(authControllerProvider).value?.member?.id;
  if (memberId == null) return Stream.value(const []);
  return ref
      .watch(assignedPlanRepositoryProvider)
      .watchLogsForPlan(memberId: memberId, assignedPlanId: assignedPlanId);
});

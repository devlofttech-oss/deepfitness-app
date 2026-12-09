import 'package:deepfitness/core/models/completion_log.dart';
import 'package:deepfitness/core/models/member_stats.dart';
import 'package:deepfitness/features/auth/application/auth_controller.dart';
import 'package:deepfitness/features/progress/data/progress_repository.dart';
import 'package:deepfitness/features/workout_plan/data/assigned_plan_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Client-side PB beat detected immediately during a session before the
/// Cloud Function writes `statsAppliedAt` back.
class SessionPersonalBestHit {
  const SessionPersonalBestHit({
    required this.exerciseName,
    required this.reps,
    required this.weightKg,
    this.previousReps,
    this.previousWeightKg,
    this.previousAchievedAt,
  });

  final String exerciseName;
  final int reps;
  final double weightKg;
  final int? previousReps;
  final double? previousWeightKg;

  /// When the best this beat was set, for "Beat your 28 October best".
  final DateTime? previousAchievedAt;
}

/// Accumulated totals for the in-progress workout day so `PlanCompleteScreen`
/// can display duration, sets, volume, and PB highlights immediately, even
/// while offline.
class ActiveWorkoutSummary {
  const ActiveWorkoutSummary({
    required this.workoutSessionId,
    required this.startedAt,
    this.dayLabel = '',
    this.nextUnlockedLabel = '',
    this.setsDone = 0,
    this.volumeKg = 0,
    this.exercisesCompleted = 0,
    this.exercisesSkipped = 0,
    this.bestHit,
  });

  final String workoutSessionId;
  final DateTime startedAt;
  final String dayLabel;
  final String nextUnlockedLabel;
  final int setsDone;
  final double volumeKg;
  final int exercisesCompleted;
  final int exercisesSkipped;
  final SessionPersonalBestHit? bestHit;

  ActiveWorkoutSummary copyWith({
    String? workoutSessionId,
    DateTime? startedAt,
    String? dayLabel,
    String? nextUnlockedLabel,
    int? setsDone,
    double? volumeKg,
    int? exercisesCompleted,
    int? exercisesSkipped,
    SessionPersonalBestHit? bestHit,
  }) {
    return ActiveWorkoutSummary(
      workoutSessionId: workoutSessionId ?? this.workoutSessionId,
      startedAt: startedAt ?? this.startedAt,
      dayLabel: dayLabel ?? this.dayLabel,
      nextUnlockedLabel: nextUnlockedLabel ?? this.nextUnlockedLabel,
      setsDone: setsDone ?? this.setsDone,
      volumeKg: volumeKg ?? this.volumeKg,
      exercisesCompleted: exercisesCompleted ?? this.exercisesCompleted,
      exercisesSkipped: exercisesSkipped ?? this.exercisesSkipped,
      bestHit: bestHit ?? this.bestHit,
    );
  }
}

final activeWorkoutSessionProvider =
    NotifierProvider<ActiveWorkoutSessionController, ActiveWorkoutSummary?>(
      ActiveWorkoutSessionController.new,
    );

class ActiveWorkoutSessionController extends Notifier<ActiveWorkoutSummary?> {
  @override
  ActiveWorkoutSummary? build() => null;

  ActiveWorkoutSummary ensureStarted({
    required String planId,
    required String dayLabel,
  }) {
    final current = state;
    if (current != null && current.workoutSessionId.startsWith('${planId}_')) {
      return current;
    }
    final next = ActiveWorkoutSummary(
      workoutSessionId: '${planId}_${DateTime.now().millisecondsSinceEpoch}',
      startedAt: DateTime.now(),
      dayLabel: dayLabel,
    );
    state = next;
    return next;
  }

  void recordCompletedExercise({
    required String exerciseName,
    required String exerciseId,
    required List<LoggedSet> sets,
    required String dayLabel,
    String nextUnlockedLabel = '',
    MemberStats? currentStats,
  }) {
    final session = ensureStarted(planId: exerciseId, dayLabel: dayLabel);
    final addedSets = sets.length;
    final addedVolume = sets.fold<double>(0, (acc, s) => acc + s.volumeKg);

    final candidateBest = _evaluateBest(
      exerciseName: exerciseName,
      exerciseId: exerciseId,
      sets: sets,
      currentStats: currentStats,
      existingHit: session.bestHit,
    );

    state = session.copyWith(
      dayLabel: dayLabel,
      nextUnlockedLabel: nextUnlockedLabel,
      setsDone: session.setsDone + addedSets,
      volumeKg: session.volumeKg + addedVolume,
      exercisesCompleted: session.exercisesCompleted + 1,
      bestHit: candidateBest,
    );
  }

  void recordSkippedExercise({
    required String dayLabel,
    String nextUnlockedLabel = '',
  }) {
    final session = state;
    if (session == null) return;
    state = session.copyWith(
      dayLabel: dayLabel,
      nextUnlockedLabel: nextUnlockedLabel,
      exercisesSkipped: session.exercisesSkipped + 1,
    );
  }

  void reset() => state = null;

  static SessionPersonalBestHit? _evaluateBest({
    required String exerciseName,
    required String exerciseId,
    required List<LoggedSet> sets,
    MemberStats? currentStats,
    SessionPersonalBestHit? existingHit,
  }) {
    if (sets.isEmpty) return existingHit;
    LoggedSet? top;
    for (final s in sets) {
      if (top == null ||
          s.weightKg > top.weightKg ||
          (s.weightKg == top.weightKg && s.reps > top.reps)) {
        top = s;
      }
    }
    if (top == null || (top.weightKg <= 0 && top.reps <= 0)) return existingHit;

    final prev = currentStats?.personalBests[exerciseId];
    final beats =
        prev == null ||
        top.weightKg > prev.weightKg ||
        (top.weightKg == prev.weightKg && top.reps > prev.reps);
    if (!beats) return existingHit;

    if (existingHit != null &&
        existingHit.weightKg >= top.weightKg &&
        existingHit.reps >= top.reps) {
      return existingHit;
    }

    return SessionPersonalBestHit(
      exerciseName: exerciseName,
      reps: top.reps,
      weightKg: top.weightKg,
      previousReps: prev?.reps,
      previousWeightKg: prev?.weightKg,
      previousAchievedAt: prev?.achievedAt,
    );
  }
}

/// Fetches the most recent non-skipped completion log for [exerciseId] so
/// Exercise Detail and Active Workout can show "Last time".
final lastLogForExerciseProvider =
    FutureProvider.family<CompletionLog?, String>((ref, exerciseId) {
      final memberId = ref.watch(authControllerProvider).value?.member?.id;
      if (memberId == null || exerciseId.isEmpty) return Future.value(null);
      return ref
          .read(assignedPlanRepositoryProvider)
          .lastLogForExercise(memberId: memberId, exerciseId: exerciseId);
    });

/// Saves or clears a personal cue note against an exercise.
Future<void> saveMemberExerciseNote(
  WidgetRef ref, {
  required String memberId,
  required String exerciseId,
  required String text,
}) {
  return ref
      .read(progressRepositoryProvider)
      .saveExerciseNote(uid: memberId, exerciseId: exerciseId, text: text);
}

import 'package:deepfitness/core/models/member_stats.dart';
import 'package:deepfitness/core/models/progress_items.dart';
import 'package:deepfitness/features/auth/application/auth_controller.dart';
import 'package:deepfitness/features/progress/data/progress_repository.dart';
import 'package:deepfitness/features/progress/data/stats_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Live per-member stats (`member_stats/{uid}`).
final memberStatsProvider = StreamProvider<MemberStats>((ref) {
  final memberId = ref.watch(authControllerProvider).value?.member?.id;
  if (memberId == null) return Stream.value(const MemberStats(uid: ''));
  return ref.watch(statsRepositoryProvider).watchStats(memberId);
});

/// Current IST month leaderboard entries.
final monthlyLeaderboardProvider = StreamProvider<List<LeaderboardEntry>>((
  ref,
) {
  final memberId = ref.watch(authControllerProvider).value?.member?.id;
  if (memberId == null) return Stream.value(const []);
  return ref.watch(statsRepositoryProvider).watchLeaderboard();
});

/// All-time leaderboard entries.
final allTimeLeaderboardProvider = StreamProvider<List<LeaderboardEntry>>((
  ref,
) {
  final memberId = ref.watch(authControllerProvider).value?.member?.id;
  if (memberId == null) return Stream.value(const []);
  return ref.watch(statsRepositoryProvider).watchAllTimeLeaderboard();
});

/// Member weight log (`measurements`), newest first.
final measurementsProvider = StreamProvider<List<Measurement>>((ref) {
  final memberId = ref.watch(authControllerProvider).value?.member?.id;
  if (memberId == null) return Stream.value(const []);
  return ref.watch(progressRepositoryProvider).watchMeasurements(memberId);
});

/// Private progress photos (`progress_photos`), newest first.
final progressPhotosProvider = StreamProvider<List<ProgressPhoto>>((ref) {
  final memberId = ref.watch(authControllerProvider).value?.member?.id;
  if (memberId == null) return Stream.value(const []);
  return ref.watch(progressRepositoryProvider).watchProgressPhotos(memberId);
});

/// Resolves a private progress photo's signed download URL cleanly once per path.
final progressPhotoUrlProvider = FutureProvider.family<String, String>((
  ref,
  storagePath,
) {
  return ref.watch(progressRepositoryProvider).getProgressPhotoUrl(storagePath);
});

/// Single personal exercise note for [exerciseId].
final exerciseNoteProvider = StreamProvider.family<ExerciseNote?, String>((
  ref,
  exerciseId,
) {
  final memberId = ref.watch(authControllerProvider).value?.member?.id;
  if (memberId == null) return Stream.value(null);
  return ref
      .watch(progressRepositoryProvider)
      .watchExerciseNote(memberId, exerciseId);
});

/// All personal exercise notes for the signed-in member.
final exerciseNotesProvider = StreamProvider<List<ExerciseNote>>((ref) {
  final memberId = ref.watch(authControllerProvider).value?.member?.id;
  if (memberId == null) return Stream.value(const []);
  return ref.watch(progressRepositoryProvider).watchExerciseNotes(memberId);
});

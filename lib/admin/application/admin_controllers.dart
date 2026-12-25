import 'package:deepfitness/admin/application/exercise_search.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:deepfitness/admin/data/admin_repository.dart';
import 'package:deepfitness/core/repositories/base_repository.dart';
import 'package:deepfitness/core/models/completion_log.dart';
import 'package:deepfitness/core/models/exercise.dart';
import 'package:deepfitness/core/models/member.dart';
import 'package:deepfitness/core/models/muscle_group.dart';
import 'package:deepfitness/core/models/workout_plan.dart';
import 'package:deepfitness/features/auth/application/auth_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';

/// The uid writes are attributed to, for `createdBy`.
final adminAuthorIdProvider = Provider<String>(
  (ref) => ref.watch(authControllerProvider).value?.user?.uid ?? '',
);

/// A dashboard list that holds one page and can ask for the next.
///
/// The repositories have always paged; this is what lets the screens use
/// it, so a gym with a thousand members does not pull the lot to render
/// the first screenful.
abstract class PagedAdminList<T> extends AsyncNotifier<List<T>> {
  Page<T>? _lastPage;

  /// Fetches one page, starting after [startAfter] when given.
  Future<Page<T>> fetch(
    AdminRepository repository, {
    DocumentSnapshot<Map<String, dynamic>>? startAfter,
  });

  @override
  Future<List<T>> build() async {
    // Rebuilt when the signed-in user changes, so after one staff member
    // signs out and another signs in on the same browser, nothing the
    // first one loaded is shown to the second.
    ref.watch(authControllerProvider.select((s) => s.value?.user?.uid));
    final page = await fetch(ref.watch(adminRepositoryProvider));
    _lastPage = page;
    return page.items;
  }

  bool get hasMore => _lastPage?.hasMore ?? false;

  Future<void> loadMore() async {
    final cursor = _lastPage;
    if (cursor == null || !cursor.hasMore || state.isLoading) return;

    final current = state.value ?? const [];
    final next = await fetch(
      ref.read(adminRepositoryProvider),
      startAfter: cursor.lastDocument,
    );

    _lastPage = next;
    state = AsyncData([...current, ...next.items]);
  }
}

final adminMembersProvider =
    AsyncNotifierProvider<AdminMembersList, List<Member>>(AdminMembersList.new);

class AdminMembersList extends PagedAdminList<Member> {
  @override
  Future<Page<Member>> fetch(
    AdminRepository repository, {
    DocumentSnapshot<Map<String, dynamic>>? startAfter,
  }) => repository.members(startAfter: startAfter);
}

/// Every member, for the search and filters on the Members screen, which
/// have to cover the whole gym and not only the pages loaded so far. Read
/// when first needed and dropped with the screen, so it does not go stale.
final adminAllMembersProvider = FutureProvider.autoDispose<List<Member>>((ref) {
  // Not carried over to the next person who signs in on this browser.
  ref.watch(authControllerProvider.select((s) => s.value?.user?.uid));
  return ref.watch(adminRepositoryProvider).allMembers();
});

final adminExercisesProvider =
    AsyncNotifierProvider<AdminExercisesList, List<Exercise>>(
      AdminExercisesList.new,
    );

class AdminExercisesList extends PagedAdminList<Exercise> {
  @override
  Future<Page<Exercise>> fetch(
    AdminRepository repository, {
    DocumentSnapshot<Map<String, dynamic>>? startAfter,
  }) => repository.exercises(
    startAfter: startAfter,
    // The whole library in one read, so search covers all of it.
    limit: kExerciseLibraryLimit,
  );
}

/// Trainers and admins, for the coach picker when assigning a plan.
final adminStaffProvider = FutureProvider<List<Member>>(
  (ref) => ref.watch(adminRepositoryProvider).staff(),
);

final adminPlansProvider =
    AsyncNotifierProvider<AdminPlansList, List<WorkoutPlan>>(
      AdminPlansList.new,
    );

class AdminPlansList extends PagedAdminList<WorkoutPlan> {
  @override
  Future<Page<WorkoutPlan>> fetch(
    AdminRepository repository, {
    DocumentSnapshot<Map<String, dynamic>>? startAfter,
  }) => repository.plans(startAfter: startAfter);
}

final memberHistoryProvider =
    FutureProvider.family<List<CompletionLog>, String>(
      (ref, memberId) async =>
          (await ref.watch(adminRepositoryProvider).memberHistory(memberId))
              .items,
    );

final adminActionProvider = AsyncNotifierProvider<AdminActionController, void>(
  AdminActionController.new,
);

/// Runs a dashboard write and refreshes whatever it changed.
///
/// One controller rather than one per screen: every action here is the
/// same shape — do the write, show the outcome, reload the list.
class AdminActionController extends AsyncNotifier<void> {
  @override
  Future<void> build() async {}

  Future<bool> run(
    Future<void> Function(AdminRepository repository) action, {
    List<ProviderOrFamily> refresh = const [],
  }) async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(
      () => action(ref.read(adminRepositoryProvider)),
    );

    if (state.hasError) return false;
    for (final provider in refresh) {
      ref.invalidate(provider);
    }
    return true;
  }
}

/// Whether the signed-in staff member is an admin, not only a trainer.
/// Role changes and notices are admin-only on the server; the dashboard
/// hides those controls from a trainer rather than letting them fail.
final isAdminProvider = Provider<bool>(
  (ref) => ref.watch(authControllerProvider).value?.role == UserRole.admin,
);

/// Everything the dashboard has sent, newest first, any audience.
final sentNoticesProvider = FutureProvider<List<SentNotice>>(
  (ref) => ref.watch(adminRepositoryProvider).sentNotices(),
);

/// The managed muscle groups, live, in picker order.
final muscleGroupsProvider = StreamProvider<List<MuscleGroup>>(
  (ref) => ref.watch(adminRepositoryProvider).watchMuscleGroups(),
);

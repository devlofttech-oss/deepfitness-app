import 'dart:async';

import 'package:deepfitness/core/constants/app_constants.dart';
import 'package:deepfitness/core/models/event.dart';
import 'package:deepfitness/core/repositories/base_repository.dart';
import 'package:deepfitness/core/repositories/repository_failure.dart';
import 'package:deepfitness/features/auth/application/auth_controller.dart';
import 'package:deepfitness/features/events/data/event_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Upcoming events. One page; the list asks for more as it is scrolled.
final upcomingEventsProvider =
    AsyncNotifierProvider<UpcomingEventsController, List<Event>>(
      UpcomingEventsController.new,
    );

class UpcomingEventsController extends AsyncNotifier<List<Event>> {
  Page<Event>? _lastPage;

  @override
  Future<List<Event>> build() async {
    final page = await ref.watch(eventRepositoryProvider).upcoming();
    _lastPage = page;
    return page.items;
  }

  bool get hasMore => _lastPage?.hasMore ?? false;

  /// Appends the next page. Never a full collection read.
  Future<void> loadMore() async {
    final cursor = _lastPage;
    if (cursor == null || !cursor.hasMore || state.isLoading) return;

    final current = state.value ?? const <Event>[];
    final next = await ref
        .read(eventRepositoryProvider)
        .upcoming(startAfter: cursor.lastDocument);

    _lastPage = next;
    state = AsyncData([...current, ...next.items]);
  }
}

/// One event by id, so the detail screen works from a deep link.
final eventProvider = FutureProvider.family<Event?, String>(
  (ref, id) => ref.watch(eventRepositoryProvider).find(id),
);

/// The events this member has said they are coming to.
final myRsvpsProvider = StreamProvider<Set<String>>((ref) {
  final memberId = ref.watch(authControllerProvider).value?.member?.id;
  if (memberId == null) return Stream.value(const {});
  return ref.watch(eventRepositoryProvider).watchMyRsvps(memberId);
});

final rsvpControllerProvider = AsyncNotifierProvider<RsvpController, void>(
  RsvpController.new,
);

class RsvpController extends AsyncNotifier<void> {
  @override
  FutureOr<void> build() {}

  /// Toggles the member's RSVP for one event.
  Future<bool> toggle({required String eventId, required bool going}) async {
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

    final repository = ref.read(eventRepositoryProvider);
    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      if (going) {
        await repository.cancelRsvp(eventId: eventId, memberId: memberId);
      } else {
        await repository.rsvp(eventId: eventId, memberId: memberId);
      }
    });
    return !state.hasError;
  }
}

import 'dart:async';

import 'package:deepfitness/core/constants/app_constants.dart';
import 'package:deepfitness/core/models/event.dart';
import 'package:deepfitness/core/repositories/repository_failure.dart';
import 'package:deepfitness/features/auth/application/auth_controller.dart';
import 'package:deepfitness/features/events/data/event_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Events not yet over, soonest first: one capped list, not pages.
final upcomingEventsProvider =
    AsyncNotifierProvider<UpcomingEventsController, List<Event>>(
      UpcomingEventsController.new,
    );

class UpcomingEventsController extends AsyncNotifier<List<Event>> {
  bool _capped = false;

  @override
  Future<List<Event>> build() async {
    final result = await ref.watch(eventRepositoryProvider).upcoming();
    _capped = result.capped;
    return result.events;
  }

  /// A query hit [EventRepository.listCap], so an event may be missing.
  bool get capped => _capped;

  /// The list is loaded whole, so there is never another page.
  bool get hasMore => false;

  /// Kept so existing callers compile; there is nothing more to load.
  Future<void> loadMore() async {}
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
  ///
  /// Refused once the event has started ([startsAt], checked against
  /// [now]); the rules refuse it too, against the server clock.
  Future<bool> toggle({
    required String eventId,
    required bool going,
    DateTime? startsAt,
    DateTime? now,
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
    final windowStatus = rsvpWindowStatus(startsAt, now ?? DateTime.now());
    if (startsAt != null && !windowStatus.isOpen) {
      state = AsyncError(
        RepositoryFailure(
          FailureKind.permissionDenied,
          windowStatus == RsvpWindowStatus.notOpenYet
              ? AppConstants.rsvpNotOpenYetMessage
              : AppConstants.rsvpClosedMessage,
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
    if (!state.hasError) {
      ref.invalidate(upcomingEventsProvider);
    }
    return !state.hasError;
  }
}

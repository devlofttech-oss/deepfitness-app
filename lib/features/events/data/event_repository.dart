import 'package:deepfitness/core/models/event.dart';
import 'package:deepfitness/core/repositories/base_repository.dart';
import 'package:deepfitness/core/services/analytics_events.dart';
import 'package:deepfitness/features/auth/data/member_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final eventRepositoryProvider = Provider<EventRepository>(
  (ref) => EventRepository(
    ref.watch(firestoreProvider),
    analytics: ref.watch(analyticsEventsProvider),
  ),
);

/// Upcoming events, and the member's own RSVPs.
class EventRepository extends BaseRepository {
  const EventRepository(
    super.firestore, {
    this.analytics = const AnalyticsEvents.disabled(),
  });

  final AnalyticsEvents analytics;

  /// Most events either upcoming query reads. The whole list, not a page.
  static const listCap = 50;

  /// Events not yet over, soonest first: those still to start, and those
  /// in progress (started, `endsAt` still ahead).
  ///
  /// Two capped reads merged in memory rather than one cursor page: the
  /// in-progress events exist only on the `endsAt` query, and a cursor
  /// from one query is not a cursor for the other. At one gym's scale the
  /// whole list fits under the cap; `capped` says when it might not.
  /// Events saved before `endsAt` existed appear until they start.
  Future<({List<Event> events, bool capped})> upcoming({DateTime? now}) {
    return guard(() async {
      final at = now ?? DateTime.now();
      final events = notDeleted(firestore.collection(Collections.events));

      final results = await Future.wait([
        events
            .where('startsAt', isGreaterThanOrEqualTo: at)
            .orderBy('startsAt')
            .limit(listCap)
            .get(),
        events
            .where('endsAt', isGreaterThanOrEqualTo: at)
            .orderBy('endsAt')
            .limit(listCap)
            .get(),
      ]);

      final byId = <String, Event>{};
      for (final snapshot in results) {
        for (final doc in snapshot.docs) {
          final event = Event.fromFirestore(doc, null);
          // Checked again after the merge, so a rules change can never
          // let a deleted event through.
          if (event.base.isDeleted) continue;
          byId[event.id] = event;
        }
      }

      final merged = byId.values.toList()
        ..sort((a, b) {
          final x = a.startsAt, y = b.startsAt;
          if (x == null && y == null) return 0;
          if (x == null || y == null) return x == null ? 1 : -1;
          return x.compareTo(y);
        });

      return (
        events: merged,
        capped: results.any((snapshot) => snapshot.docs.length >= listCap),
      );
    });
  }

  /// One event, for a deep link straight into the detail screen.
  Future<Event?> find(String id) {
    return guard(() async {
      final snapshot = await firestore
          .collection(Collections.events)
          .doc(id)
          .get();
      if (!snapshot.exists) return null;
      final event = Event.fromFirestore(snapshot, null);
      return event.base.isDeleted ? null : event;
    });
  }

  /// The ids of the events this member has said they are coming to.
  Stream<Set<String>> watchMyRsvps(String memberId) {
    return firestore
        .collection(Collections.eventRsvps)
        .where('memberId', isEqualTo: memberId)
        .snapshots()
        .map(
          (snapshot) => snapshot.docs
              .map((doc) => (doc.data()['eventId'] as String?) ?? '')
              .where((id) => id.isNotEmpty)
              .toSet(),
        );
  }

  /// Says the member is coming. Writing to a derived id makes a second
  /// tap idempotent rather than a duplicate.
  Future<void> rsvp({required String eventId, required String memberId}) async {
    await guard(operation: 'rsvp', () async {
      await firestore
          .collection(Collections.eventRsvps)
          .doc(EventRsvp.idFor(eventId: eventId, memberId: memberId))
          .set(EventRsvp.create(eventId: eventId, memberId: memberId));
    });
    analytics.eventRsvp(eventId);
  }

  /// Withdraws the RSVP. A hard delete, because the rules allow a member
  /// to remove only their own and there is no history worth keeping.
  Future<void> cancelRsvp({required String eventId, required String memberId}) {
    return guard(operation: 'cancelRsvp', () async {
      await firestore
          .collection(Collections.eventRsvps)
          .doc(EventRsvp.idFor(eventId: eventId, memberId: memberId))
          .delete();
    });
  }
}

import 'package:cloud_functions/cloud_functions.dart';
import 'package:deepfitness/core/constants/app_constants.dart';
import 'package:deepfitness/core/models/booking.dart';
import 'package:deepfitness/core/models/class_session.dart';
import 'package:deepfitness/core/repositories/base_repository.dart';
import 'package:deepfitness/core/repositories/functions_failure.dart';
import 'package:deepfitness/core/repositories/repository_failure.dart';
import 'package:deepfitness/core/services/analytics_events.dart';
import 'package:deepfitness/core/services/connectivity_service.dart';
import 'package:deepfitness/core/services/functions_provider.dart';
import 'package:deepfitness/features/auth/data/member_repository.dart';
import 'package:deepfitness/features/group_classes/domain/booking_decision.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final bookingRepositoryProvider = Provider<BookingRepository>((ref) {
  final connectivity = ref.watch(connectivityMonitorProvider);
  return BookingRepository(
    ref.watch(firestoreProvider),
    ref.watch(functionsProvider),
    isOffline: () => connectivity.isOffline,
    analytics: ref.watch(analyticsEventsProvider),
  );
});

/// Booking a place in a class session, and giving it back.
///
/// Both go through the server's `bookSession` / `cancelBooking` callables,
/// which decide capacity, promote and renumber the waitlist. The client
/// only reads the timetable and its own bookings.
class BookingRepository extends BaseRepository {
  BookingRepository(
    super.firestore,
    this._functions, {
    bool Function()? isOffline,
    this.analytics = const AnalyticsEvents.disabled(),
  }) : _isOffline = isOffline ?? _never;

  static bool _never() => false;

  final FirebaseFunctions _functions;

  /// Whether the device says it has no network. Booking and cancelling are
  /// never queued, so with none they fail at once instead of hanging.
  final bool Function() _isOffline;

  final AnalyticsEvents analytics;

  /// Throws the offline failure when the device has no network.
  ///
  /// Only the platform's "offline" short-circuits; a false "online" still
  /// tries the call, which then fails with the same message.
  void _requireOnline() {
    if (_isOffline()) {
      throw const RepositoryFailure(
        FailureKind.network,
        AppConstants.offlineActionMessage,
      );
    }
  }

  Future<Object?> _call(String name, Map<String, Object?> data) async {
    try {
      final result = await _functions.httpsCallable(name).call<Object?>(data);
      return result.data;
    } on FirebaseFunctionsException catch (error) {
      throw failureFromFunctions(
        error,
        fallback: 'Could not update that booking. Try again.',
      );
    }
  }

  /// Upcoming sessions for one class, soonest first.
  Stream<List<ClassSession>> watchSessions(String classId, {DateTime? now}) {
    return notDeleted(
          firestore
              .collection(Collections.classSessions)
              .where('classId', isEqualTo: classId),
        )
        .where('startsAt', isGreaterThanOrEqualTo: now ?? DateTime.now())
        .orderBy('startsAt')
        .limit(50)
        .snapshots()
        .map(
          (snapshot) => scheduledOnly(
            snapshot.docs.map((doc) => ClassSession.fromFirestore(doc, null)),
          ),
        );
  }

  /// Every upcoming session, across all classes, soonest first.
  ///
  /// The timetable is read as one list and bucketed by day on the
  /// device: a query per day would be a dozen reads to draw one screen.
  Stream<List<ClassSession>> watchUpcomingSessions({
    DateTime? from,
    int limit = 100,
  }) {
    return notDeleted(firestore.collection(Collections.classSessions))
        .where('startsAt', isGreaterThanOrEqualTo: from ?? DateTime.now())
        .orderBy('startsAt')
        .limit(limit)
        .snapshots()
        .map(
          (snapshot) => scheduledOnly(
            snapshot.docs.map((doc) => ClassSession.fromFirestore(doc, null)),
          ),
        );
  }

  /// The member's active bookings, by session id.
  Stream<Map<String, Booking>> watchMyBookings(String memberId) {
    return firestore
        .collection(Collections.bookings)
        .where('memberId', isEqualTo: memberId)
        .snapshots()
        .map((snapshot) {
          final bookings = <String, Booking>{};
          for (final doc in snapshot.docs) {
            final booking = Booking.fromFirestore(doc, null);
            if (booking.isActive) bookings[booking.sessionId] = booking;
          }
          return bookings;
        });
  }

  /// All of the member's bookings (upcoming, waitlisted, attended, cancelled)
  /// sorted soonest/most recent first using the denormalized `startsAt` when
  /// present, without dropping older bookings that lack `startsAt`.
  Stream<List<Booking>> watchAllMyBookings(String memberId) {
    return firestore
        .collection(Collections.bookings)
        .where('memberId', isEqualTo: memberId)
        .snapshots()
        .map((snapshot) {
          final list = snapshot.docs
              .map((doc) => Booking.fromFirestore(doc, null))
              .toList(growable: false);
          list.sort((a, b) {
            final at = a.startsAt ?? a.base.createdAt;
            final bt = b.startsAt ?? b.base.createdAt;
            if (at == null && bt == null) return 0;
            if (at == null || bt == null) return at == null ? 1 : -1;
            return bt.compareTo(at);
          });
          return list;
        });
  }

  /// Books a place, or joins the waitlist when the session is full.
  ///
  /// The server decides, in the `bookSession` callable's transaction: it
  /// reads the counter against the capacity and either confirms the place
  /// or adds a waitlist entry at the next position. The app never reads the
  /// count and decides for itself, and the rules refuse any booking or
  /// counter write from a client. The member is taken from the sign-in
  /// token; no member id is sent.
  ///
  /// Returns what the server committed, so the screen can say which of the
  /// two happened. [memberId] is kept so call sites need not change.
  Future<BookingDecision> book({
    required String sessionId,
    required String memberId,
  }) async {
    _requireOnline();
    final decision = await guard(
      () async => decisionFromCallable(
        await _call('bookSession', {'sessionId': sessionId}),
      ),
      operation: 'bookSession',
    );
    analytics.classBooked(sessionId, decision.status.name);
    return decision;
  }

  /// Gives a place back.
  ///
  /// The `cancelBooking` callable frees the place and, in the same
  /// transaction, promotes the first waitlisted member and renumbers the
  /// queue, then pushes the promoted member once it has committed.
  Future<void> cancel({
    required String sessionId,
    required String memberId,
  }) async {
    _requireOnline();
    await guard(
      () => _call('cancelBooking', {'sessionId': sessionId}),
      operation: 'cancelBooking',
    );
    analytics.classCancelled(sessionId);
  }
}

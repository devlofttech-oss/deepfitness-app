import 'package:deepfitness/core/constants/app_constants.dart';
import 'package:deepfitness/core/models/booking.dart';
import 'package:deepfitness/core/models/class_session.dart';
import 'package:deepfitness/core/models/event.dart'
    show RsvpWindowStatus, rsvpWindowStatus;
import 'package:deepfitness/core/repositories/repository_failure.dart';

/// What a booking attempt should write.
///
/// Kept apart from Firestore so the capacity rule — the thing that decides
/// whether two members tapping at once can oversell the last place — can
/// be tested on its own.
class BookingDecision {
  const BookingDecision({
    required this.status,
    required this.position,
    required this.bookedDelta,
    required this.waitlistDelta,
  });

  final BookingStatus status;

  /// Place in the queue, 1-based; zero for a confirmed booking.
  final int position;

  final int bookedDelta;
  final int waitlistDelta;

  bool get isWaitlisted => status == BookingStatus.waitlisted;

  /// Decides from the session as it was read *inside* the transaction.
  ///
  /// The counters must come from the transactional read, not from a
  /// snapshot the screen is holding: the whole point is that a stale
  /// `bookedCount` cannot be used to claim a place that has gone.
  static BookingDecision book(ClassSession session) {
    if (session.bookedCount < session.capacity) {
      return const BookingDecision(
        status: BookingStatus.booked,
        position: 0,
        bookedDelta: 1,
        waitlistDelta: 0,
      );
    }

    return BookingDecision(
      status: BookingStatus.waitlisted,
      position: session.waitlistCount + 1,
      bookedDelta: 0,
      waitlistDelta: 1,
    );
  }

  /// Decides what cancelling releases.
  ///
  /// Giving up a booked place moves no counter here. The
  /// `onBookingCancelled` trigger owns `bookedCount` on a cancellation,
  /// because only it can see the waitlist in the same transaction: with
  /// somebody waiting the place is handed straight on and the count does
  /// not change, and with nobody waiting the trigger releases it. If this
  /// decremented as well the two would both act on the same place and the
  /// session would oversell.
  ///
  /// Leaving a waitlist is different: no trigger watches it, so the queue
  /// counter is this client's to move.
  static BookingDecision cancel(Booking booking) {
    return BookingDecision(
      status: BookingStatus.cancelled,
      position: 0,
      bookedDelta: 0,
      waitlistDelta: booking.status == BookingStatus.waitlisted ? -1 : 0,
    );
  }
}

/// Shown when a member tries to book, or cancel on, a cancelled session.
const sessionCancelledMessage = 'That class was cancelled.';

/// Refuses a cancelled or outside-window session before calling `bookSession`.
void checkSessionBookable(ClassSession session, {DateTime? now}) {
  if (session.isCancelled) {
    throw const RepositoryFailure(
      FailureKind.conflict,
      sessionCancelledMessage,
    );
  }
  final startsAt = session.startsAt;
  if (startsAt != null) {
    final status = rsvpWindowStatus(startsAt, now ?? DateTime.now());
    if (status == RsvpWindowStatus.notOpenYet) {
      throw const RepositoryFailure(
        FailureKind.permissionDenied,
        AppConstants.rsvpNotOpenYetMessage,
      );
    }
    if (status == RsvpWindowStatus.closed) {
      throw const RepositoryFailure(
        FailureKind.permissionDenied,
        AppConstants.rsvpClosedMessage,
      );
    }
  }
}

/// Evaluates the `[startsAt - 24h, startsAt - 15m]` RSVP/cancellation window
/// for an upcoming class session.
RsvpWindowStatus classRsvpWindowStatus(DateTime? startsAt, DateTime now) =>
    rsvpWindowStatus(startsAt, now);

/// The timetable without cancelled sessions.
///
/// Filtered on the device, not with a query: documents written before
/// `status` existed have no such field and a `where` would drop them.
List<ClassSession> scheduledOnly(Iterable<ClassSession> sessions) =>
    sessions.where((session) => !session.isCancelled).toList(growable: false);

/// The decision the `bookSession` callable reports back.
BookingDecision decisionFromCallable(Object? data) {
  final map = data is Map ? data : const {};
  final waitlisted = map['status'] == BookingStatus.waitlisted.name;
  final position = map['position'];
  return BookingDecision(
    status: waitlisted ? BookingStatus.waitlisted : BookingStatus.booked,
    position: waitlisted && position is num ? position.toInt() : 0,
    bookedDelta: waitlisted ? 0 : 1,
    waitlistDelta: waitlisted ? 1 : 0,
  );
}

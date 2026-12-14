import 'package:deepfitness/core/models/booking.dart';
import 'package:deepfitness/core/models/class_session.dart';
import 'package:deepfitness/core/models/event.dart'
    show RsvpWindowStatus, rsvpWindowStatus;

/// The words the Classes screens show, kept apart from the widgets so each
/// can be checked without building a screen.

/// `Coach Vinay`. Staff type the instructor freely, so the title is added
/// only when it is not there already.
String coachLabel(String name) {
  final trimmed = name.trim();
  if (trimmed.isEmpty) return '';
  return trimmed.toLowerCase().startsWith('coach') ? trimmed : 'Coach $trimmed';
}

/// `1st`, `2nd`, `3rd`, `11th`.
String _ordinal(int n) {
  final lastTwo = n % 100;
  if (lastTwo >= 11 && lastTwo <= 13) return '${n}th';
  return switch (n % 10) {
    1 => '${n}st',
    2 => '${n}nd',
    3 => '${n}rd',
    _ => '${n}th',
  };
}

const _ordinalWords = [
  'first',
  'second',
  'third',
  'fourth',
  'fifth',
  'sixth',
  'seventh',
  'eighth',
  'ninth',
  'tenth',
];

/// `second` up to ten, then `14th`.
String _ordinalWord(int n) =>
    n >= 1 && n <= _ordinalWords.length ? _ordinalWords[n - 1] : _ordinal(n);

/// The state part of a timetable row: `attended`, `4 places left`,
/// `you are 2nd in queue`, `full`, `ended`, `cancelled`.
String sessionStatusNote(ClassSession session, Booking? booking, DateTime now) {
  final starts = session.startsAt;
  if (session.isCancelled) return 'cancelled';
  if (starts != null && starts.isBefore(now)) {
    return (booking?.isAttendedAt(now) ?? false) ? 'attended' : 'ended';
  }
  if (booking?.status == BookingStatus.waitlisted) {
    final position = booking!.position;
    return position > 0
        ? 'you are ${_ordinal(position)} in queue'
        : 'on the waitlist';
  }
  final window = rsvpWindowStatus(starts, now);
  if (window == RsvpWindowStatus.notOpenYet) {
    return 'RSVP opens 24h before';
  }
  if (window == RsvpWindowStatus.closed) {
    return 'RSVP closed';
  }
  final left = (session.capacity - session.bookedCount).clamp(
    0,
    session.capacity,
  );
  if (left == 0) return 'full';
  return '$left place${left == 1 ? '' : 's'} left';
}

/// A timetable row's line: `Kettlebell flow · Coach Vinay · 4 places left`.
String sessionRowMeta(
  ClassSession session,
  Booking? booking,
  DateTime now, {
  String fallbackCategory = '',
}) {
  final category = session.category.trim().isNotEmpty
      ? session.category.trim()
      : fallbackCategory.trim();
  final coach = coachLabel(session.instructor);
  return [
    if (category.isNotEmpty) category,
    if (coach.isNotEmpty) coach,
    sessionStatusNote(session, booking, now),
  ].join(' · ');
}

/// Under a waitlisted booking: where the member stands and what happens.
String waitlistNote(int position) {
  final where = position > 0
      ? 'You are ${_ordinalWord(position)} in the queue.'
      : 'You are on the waitlist.';
  return '$where If someone cancels you are moved in automatically and get a push.';
}

/// The bookings header: `2 upcoming · 1 waitlisted`.
String bookingsSubtitle({required int upcoming, required int waitlisted}) {
  if (upcoming == 0 && waitlisted == 0) return 'Nothing booked yet';
  return [
    if (upcoming > 0) '$upcoming upcoming',
    if (waitlisted > 0) '$waitlisted waitlisted',
  ].join(' · ');
}

/// The featured video's tag: `NEW THIS WEEK` only for a class published in
/// the last seven days.
String featuredTag(DateTime? createdAt, DateTime now) {
  if (createdAt != null &&
      !createdAt.isAfter(now) &&
      now.difference(createdAt) < const Duration(days: 7)) {
    return 'NEW THIS WEEK';
  }
  return 'FEATURED';
}

const _daysUpper = [
  'MONDAY',
  'TUESDAY',
  'WEDNESDAY',
  'THURSDAY',
  'FRIDAY',
  'SATURDAY',
  'SUNDAY',
];

const _monthsUpper = [
  'JANUARY',
  'FEBRUARY',
  'MARCH',
  'APRIL',
  'MAY',
  'JUNE',
  'JULY',
  'AUGUST',
  'SEPTEMBER',
  'OCTOBER',
  'NOVEMBER',
  'DECEMBER',
];

/// The schedule's day heading, `TUESDAY · 16 DECEMBER`, for a calendar day
/// already in India time.
String scheduleDayHeading(DateTime istDay) =>
    '${_daysUpper[istDay.weekday - 1]} · ${istDay.day} '
    '${_monthsUpper[istDay.month - 1]}';

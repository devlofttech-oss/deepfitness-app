import 'package:deepfitness/core/models/base_fields.dart';
import 'package:deepfitness/core/models/booking.dart';
import 'package:deepfitness/core/models/class_session.dart';
import 'package:deepfitness/core/widgets/v2/bottom_nav.dart';
import 'package:deepfitness/features/group_classes/domain/class_copy.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final now = DateTime(2026, 12, 16, 12);

  ClassSession session({
    int capacity = 12,
    int booked = 8,
    DateTime? startsAt,
    SessionStatus status = SessionStatus.scheduled,
    String instructor = 'Vinay',
    String category = 'Kettlebell flow',
  }) => ClassSession(
    base: const BaseFields(id: 's1'),
    classId: 'c1',
    instructor: instructor,
    category: category,
    capacity: capacity,
    bookedCount: booked,
    status: status,
    startsAt: startsAt ?? now.add(const Duration(hours: 5)),
  );

  Booking booking(BookingStatus status, {int position = 0, DateTime? at}) =>
      Booking(
        base: const BaseFields(id: 'b1'),
        sessionId: 's1',
        memberId: 'm1',
        status: status,
        position: position,
        startsAt: at ?? now.add(const Duration(hours: 5)),
      );

  test('coach names get the title once', () {
    expect(coachLabel('Vinay'), 'Coach Vinay');
    expect(coachLabel('Coach Vinay'), 'Coach Vinay');
    expect(coachLabel('coach nisha'), 'coach nisha');
    expect(coachLabel('  '), '');
  });

  test('timetable rows say how many places are left, or where you stand', () {
    expect(
      sessionRowMeta(session(), null, now),
      'Kettlebell flow · Coach Vinay · 4 places left',
    );
    expect(sessionStatusNote(session(booked: 11), null, now), '1 place left');
    expect(sessionStatusNote(session(booked: 12), null, now), 'full');
    expect(
      sessionStatusNote(
        session(booked: 12),
        booking(BookingStatus.waitlisted, position: 2),
        now,
      ),
      'you are 2nd in queue',
    );
    expect(
      sessionStatusNote(session(status: SessionStatus.cancelled), null, now),
      'cancelled',
    );
    expect(
      sessionStatusNote(
        session(startsAt: now.add(const Duration(hours: 30))),
        null,
        now,
      ),
      'RSVP opens 24h before',
    );
    expect(
      sessionStatusNote(
        session(startsAt: now.add(const Duration(minutes: 10))),
        null,
        now,
      ),
      'RSVP closed',
    );
  });

  test('a finished class reads attended only when the member was booked', () {
    final earlier = now.subtract(const Duration(hours: 3));
    final past = session(startsAt: earlier);
    expect(
      sessionStatusNote(past, booking(BookingStatus.booked, at: earlier), now),
      'attended',
    );
    expect(sessionStatusNote(past, null, now), 'ended');
  });

  test('the waitlist note names the place in words', () {
    expect(
      waitlistNote(2),
      'You are second in the queue. If someone cancels you are moved in '
      'automatically and get a push.',
    );
    expect(waitlistNote(14), startsWith('You are 14th in the queue.'));
  });

  test('the bookings header leaves out empty counts', () {
    expect(
      bookingsSubtitle(upcoming: 2, waitlisted: 1),
      '2 upcoming · 1 waitlisted',
    );
    expect(bookingsSubtitle(upcoming: 2, waitlisted: 0), '2 upcoming');
    expect(bookingsSubtitle(upcoming: 0, waitlisted: 1), '1 waitlisted');
    expect(bookingsSubtitle(upcoming: 0, waitlisted: 0), 'Nothing booked yet');
  });

  test('a video is new this week only for seven days', () {
    expect(
      featuredTag(now.subtract(const Duration(days: 2)), now),
      'NEW THIS WEEK',
    );
    expect(featuredTag(now.subtract(const Duration(days: 8)), now), 'FEATURED');
    expect(featuredTag(null, now), 'FEATURED');
  });

  test('the schedule heading spells out the day', () {
    expect(
      scheduleDayHeading(DateTime(2026, 12, 16)),
      'WEDNESDAY · 16 DECEMBER',
    );
  });

  test('bookings and on-demand keep the Classes tab lit', () {
    expect(navTabForLocation('/classes/bookings'), NavTab.classes);
    expect(navTabForLocation('/on-demand'), NavTab.classes);
  });
}

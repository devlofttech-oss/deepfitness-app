import 'package:deepfitness/core/models/base_fields.dart';
import 'package:deepfitness/core/models/event.dart';
import 'package:deepfitness/features/events/domain/event_copy.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // 01:30 UTC is 7:00 AM in Mysore.
  final start = DateTime.utc(2026, 12, 19, 1, 30); // Saturday
  Event event({DateTime? endsAt, int reminder = 1440}) => Event(
    base: const BaseFields(id: 'e1'),
    title: 'Kettlebell Throwdown',
    startsAt: start,
    endsAt: endsAt,
    reminderMinutesBefore: reminder,
  );

  test('dates read the way the poster shows them', () {
    expect(eventDateLine(event()), 'Saturday 19 December · 7:00 AM');
    expect(eventDay(start), 'Saturday 19 December');
  });

  test('the time range says when it ends, and on which day if later', () {
    expect(eventTimeRange(event()), 'Starts 7:00 AM');
    expect(
      eventTimeRange(event(endsAt: start.add(const Duration(hours: 2)))),
      '7:00 AM – 9:00 AM',
    );
    expect(
      eventTimeRange(event(endsAt: start.add(const Duration(days: 1)))),
      '7:00 AM – 20 Dec, 7:00 AM',
    );
  });

  test('the countdown counts India-time days', () {
    final now = DateTime.utc(2026, 12, 5, 6); // 5 Dec, 11:30 AM IST
    expect(eventCountdown(event(), now), 'IN 14 DAYS');
    expect(eventCountdown(event(), DateTime.utc(2026, 12, 18, 6)), 'TOMORROW');
  });

  test('the reminder note follows the event offset within the open window', () {
    final openNow = start.subtract(const Duration(hours: 6));
    expect(reminderOffset(1440), '24 hours');
    expect(reminderOffset(60), '1 hour');
    expect(reminderOffset(90), '90 minutes');
    expect(reminderOffset(2880), '2 days');
    expect(
      reminderNote(event(reminder: 120), going: true, now: openNow),
      'You will get a reminder 2 hours before. Change that in notification settings.',
    );
    expect(
      reminderNote(event(), going: false, now: openNow),
      startsWith('RSVP and you will get a reminder 24 hours before.'),
    );
    expect(
      reminderNote(
        event(),
        going: false,
        now: start.subtract(const Duration(hours: 30)),
      ),
      startsWith('RSVP opens 24h before start'),
    );
    expect(
      reminderNote(
        event(),
        going: false,
        now: start.subtract(const Duration(minutes: 10)),
      ),
      'RSVP closed 15 minutes before this event starts.',
    );
  });
}

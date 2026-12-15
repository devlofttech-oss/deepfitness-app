import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:deepfitness/core/models/booking.dart';
import 'package:deepfitness/core/models/class_session.dart';
import 'package:deepfitness/core/models/event.dart';
import 'package:deepfitness/core/models/group_class.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Booking reads denormalized class metadata and evaluates attendance', () {
    final startsAt = DateTime.utc(2026, 12, 8, 1, 30); // 07:00 IST
    final pastBooking = Booking.fromMap('s1_m1', {
      'sessionId': 's1',
      'memberId': 'm1',
      'status': 'booked',
      'position': 0,
      'startsAt': Timestamp.fromDate(startsAt),
      'classId': 'c1',
      'classTitle': 'Kettlebell flow',
      'instructor': 'Rohan',
      'durationMins': 45,
      'category': 'Strength',
    });

    expect(pastBooking.classTitle, 'Kettlebell flow');
    expect(pastBooking.instructor, 'Rohan');
    expect(pastBooking.durationMins, 45);
    expect(pastBooking.category, 'Strength');
    expect(pastBooking.isAttendedAt(DateTime.utc(2026, 12, 8, 3, 0)), isTrue);
    expect(pastBooking.isAttendedAt(DateTime.utc(2026, 12, 8, 1, 0)), isFalse);

    final noShow = Booking.fromMap('s2_m1', {
      'sessionId': 's2',
      'memberId': 'm1',
      'status': 'booked',
      'startsAt': Timestamp.fromDate(startsAt),
      'attended': false,
    });
    expect(noShow.isAttendedAt(DateTime.utc(2026, 12, 8, 3, 0)), isFalse);
  });

  test('Event parses capacity, rsvpCount, venueDetail, mapsUrl, and omits rsvpCount on write', () {
    final event = Event.fromMap({
      'title': 'Mysore 5K Run',
      'startsAt': Timestamp.fromDate(DateTime.utc(2027, 1, 10, 1)),
      'venue': 'Kukkarahalli Lake',
      'venueDetail': 'Main Gate 2',
      'mapsUrl': 'https://maps.google.com/?q=12.3,76.6',
      'audienceNote': 'Open to all levels',
      'capacity': 30,
      'rsvpCount': 18,
    }, 'e1');

    expect(event.venueDetail, 'Main Gate 2');
    expect(event.mapsUrl, contains('maps.google.com'));
    expect(event.audienceNote, 'Open to all levels');
    expect(event.hasCapacity, isTrue);
    expect(event.spotsLeft, 12);
    expect(event.isFull, isFalse);
    expect(event.rsvpOpenAt(DateTime.utc(2027, 1, 9, 12)), isTrue);

    final written = event.toFirestore();
    expect(written.containsKey('rsvpCount'), isFalse);
    expect(written['capacity'], 30);
    expect(written['venueDetail'], 'Main Gate 2');
  });

  test('GroupClass, ClassSession, SavedVideo, and VideoProgress parse v2 fields', () {
    final gc = GroupClass.fromMap('c1', {
      'title': 'Kettlebell flow',
      'category': 'Kettlebell flow',
      'level': 'Beginner friendly',
      'durationMins': 30,
    });
    expect(gc.category, 'Kettlebell flow');
    expect(gc.level, 'Beginner friendly');

    final session = ClassSession.fromMap('s1', {
      'classId': 'c1',
      'classTitle': 'Kettlebell flow',
      'category': 'Kettlebell flow',
      'level': 'Beginner friendly',
      'durationMins': 30,
    });
    expect(session.category, 'Kettlebell flow');
    expect(session.durationMins, 30);

    final saved = SavedVideo.fromMap('m1_c1', {
      'memberId': 'm1',
      'classId': 'c1',
      'savedAt': Timestamp.fromDate(DateTime.utc(2026, 12, 8)),
    });
    expect(SavedVideo.docId('m1', 'c1'), 'm1_c1');
    expect(saved.classId, 'c1');

    final progress = VideoProgress.fromMap('m1_c1', {
      'memberId': 'm1',
      'classId': 'c1',
      'positionSeconds': 450,
      'durationSeconds': 900,
    });
    expect(progress.fraction, closeTo(0.5, 0.001));
    expect(progress.hasProgress, isTrue);
  });
}

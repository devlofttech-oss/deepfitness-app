import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:deepfitness/core/models/base_fields.dart';

/// Whether a session will run. A document with no `status` is scheduled:
/// sessions written before the field existed must stay on the timetable.
enum SessionStatus {
  scheduled,
  cancelled;

  static SessionStatus fromName(Object? value) =>
      value == 'cancelled' ? SessionStatus.cancelled : SessionStatus.scheduled;
}

/// A session's reminder offset when staff set none: two hours, as the
/// specification gives.
const kDefaultClassReminderMinutes = 120;

/// A scheduled run of a class, with a capacity and a waitlist.
class ClassSession {
  const ClassSession({
    required this.base,
    required this.classId,
    this.instructor = '',
    this.startsAt,
    this.capacity = 0,
    this.bookedCount = 0,
    this.waitlistCount = 0,
    this.status = SessionStatus.scheduled,
    this.classTitle = '',
    this.reminderMinutesBefore = kDefaultClassReminderMinutes,
    this.category = '',
    this.level = '',
    this.durationMins = 0,
    this.published = true,
  });

  factory ClassSession.fromFirestore(
    DocumentSnapshot<Map<String, dynamic>> snapshot,
    SnapshotOptions? _,
  ) {
    return ClassSession.fromMap(
      snapshot.id,
      snapshot.data() ?? const <String, dynamic>{},
    );
  }

  factory ClassSession.fromMap(String id, Map<String, dynamic> data) {
    return ClassSession(
      base: BaseFields.fromMap(id, data),
      classId: (data['classId'] as String?) ?? '',
      instructor: (data['instructor'] as String?) ?? '',
      startsAt: readTimestamp(data['startsAt']),
      capacity: readInt(data['capacity'], 0),
      reminderMinutesBefore: readInt(
        data['reminderMinutesBefore'],
        kDefaultClassReminderMinutes,
      ),
      bookedCount: readInt(data['bookedCount'], 0),
      waitlistCount: readInt(data['waitlistCount'], 0),
      status: SessionStatus.fromName(data['status']),
      classTitle: (data['classTitle'] as String?) ?? '',
      category: (data['category'] as String?) ?? '',
      level: (data['level'] as String?) ?? '',
      durationMins: readInt(data['durationMins'], 0),
      published: data['published'] != false,
    );
  }

  final BaseFields base;
  final String classId;
  final String instructor;
  final DateTime? startsAt;
  final int capacity;

  /// How long before the start booked members are reminded.
  final int reminderMinutesBefore;
  final int bookedCount;
  final int waitlistCount;
  final SessionStatus status;

  /// The class title, copied on when the session is created so pushes can
  /// name it. Empty on sessions created before that.
  final String classTitle;

  /// Optional class tags copied on from the parent `group_classes` doc.
  final String category;
  final String level;
  final int durationMins;
  final bool published;

  String get id => base.id;

  bool get isCancelled => status == SessionStatus.cancelled;

  bool get isFull => bookedCount >= capacity;

  int get placesLeft => (capacity - bookedCount).clamp(0, capacity);
}

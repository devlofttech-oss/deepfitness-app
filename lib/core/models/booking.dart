import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:deepfitness/core/models/base_fields.dart';

enum BookingStatus {
  booked,
  waitlisted,
  cancelled;

  static BookingStatus fromName(Object? value) {
    return BookingStatus.values.firstWhere(
      (status) => status.name == value,
      orElse: () => BookingStatus.cancelled,
    );
  }
}

/// A member's place in a class session, or their place in the queue for
/// one. Always written inside a transaction with the session counters.
class Booking {
  const Booking({
    required this.base,
    required this.sessionId,
    required this.memberId,
    required this.status,
    this.position = 0,
    this.startsAt,
    this.classId = '',
    this.classTitle = '',
    this.instructor = '',
    this.durationMins = 0,
    this.category = '',
    this.attended,
  });

  factory Booking.fromFirestore(
    DocumentSnapshot<Map<String, dynamic>> snapshot,
    SnapshotOptions? _,
  ) {
    return Booking.fromMap(
      snapshot.id,
      snapshot.data() ?? const <String, dynamic>{},
    );
  }

  factory Booking.fromMap(String id, Map<String, dynamic> data) {
    final rawAttended = data['attended'];
    return Booking(
      base: BaseFields.fromMap(id, data),
      sessionId: (data['sessionId'] as String?) ?? '',
      memberId: (data['memberId'] as String?) ?? '',
      status: BookingStatus.fromName(data['status']),
      position: readInt(data['position'], 0),
      startsAt: readTimestamp(data['startsAt']),
      classId: (data['classId'] as String?) ?? '',
      classTitle: (data['classTitle'] as String?) ?? '',
      instructor: (data['instructor'] as String?) ?? '',
      durationMins: readInt(data['durationMins'], 0),
      category: (data['category'] as String?) ?? '',
      attended: rawAttended is bool ? rawAttended : null,
    );
  }

  final BaseFields base;
  final String sessionId;
  final String memberId;
  final BookingStatus status;

  /// Place in the waitlist, 1-based. Zero for a confirmed booking.
  final int position;

  /// Denormalized session metadata copied at booking time so My Bookings
  /// renders cleanly without extra session reads. Empty/null on pre-v2 docs
  /// until backfilled.
  final DateTime? startsAt;
  final String classId;
  final String classTitle;
  final String instructor;
  final int durationMins;
  final String category;

  /// Explicit staff override when set; null means past uncancelled bookings
  /// count as attended by default.
  final bool? attended;

  String get id => base.id;

  bool get isActive => status != BookingStatus.cancelled;

  /// Whether this booking counts as attended at [now]. Past uncancelled
  /// confirmed bookings count as attended unless explicitly marked `false`.
  bool isAttendedAt(DateTime now) {
    if (attended != null) return attended! && status == BookingStatus.booked;
    final starts = startsAt;
    if (status != BookingStatus.booked || starts == null) return false;
    return !now.isBefore(starts);
  }

  /// One booking per member per session, made structural by deriving the
  /// id rather than leaving a duplicate for the rules to catch.
  static String idFor({required String sessionId, required String memberId}) =>
      '${sessionId}_$memberId';

  static Map<String, Object?> create({
    required String sessionId,
    required String memberId,
    required BookingStatus status,
    required int position,
  }) {
    return {
      'sessionId': sessionId,
      'memberId': memberId,
      'status': status.name,
      'position': position,
      ...BaseFields.onCreate(createdBy: memberId),
    };
  }
}

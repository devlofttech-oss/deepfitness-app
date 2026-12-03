import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:deepfitness/core/models/base_fields.dart';

/// Reminder offset used when an event does not set one: 24 hours.
const int kDefaultReminderMinutes = 1440;

/// Shortest and longest reminder offsets an event may set: 15 minutes to
/// seven days. The reminder job looks a week ahead, so a longer offset
/// could never be honoured.
const int kMinReminderMinutes = 15;
const int kMaxReminderMinutes = 10080;

/// How long an event lasts when staff leave the end blank.
const Duration kDefaultEventLength = Duration(hours: 2);

/// Clamps a stored or entered offset into the allowed range.
int clampReminderMinutes(int minutes) =>
    minutes.clamp(kMinReminderMinutes, kMaxReminderMinutes);

/// Whether a member may still RSVP or withdraw: only before the event
/// starts. Once it has begun the list is closed, even while it runs.
///
/// The security rules make the same comparison against the server clock;
/// this one disables the button before the round trip.
bool rsvpWindowOpen(DateTime? startsAt, DateTime now) =>
    startsAt != null && now.isBefore(startsAt);

/// A gym event, public to every signed-in member.
class Event {
  const Event({
    required this.base,
    required this.title,
    this.description = '',
    this.imageUrl,
    this.startsAt,
    this.endsAt,
    this.reminderMinutesBefore = kDefaultReminderMinutes,
    this.venue = '',
  });

  factory Event.fromFirestore(
    DocumentSnapshot<Map<String, dynamic>> snapshot,
    SnapshotOptions? _,
  ) {
    return Event.fromMap(
      snapshot.data() ?? const <String, dynamic>{},
      snapshot.id,
    );
  }

  /// Builds an event from a plain document map, so parsing is testable
  /// without a snapshot. Events saved before `endsAt` existed read it as
  /// null and are treated as a point in time.
  factory Event.fromMap(Map<String, dynamic> data, String id) {
    return Event(
      base: BaseFields.fromMap(id, data),
      title: (data['title'] as String?) ?? '',
      description: (data['description'] as String?) ?? '',
      imageUrl: data['imageUrl'] as String?,
      startsAt: readTimestamp(data['startsAt']),
      endsAt: readTimestamp(data['endsAt']),
      reminderMinutesBefore: clampReminderMinutes(
        readInt(data['reminderMinutesBefore'], kDefaultReminderMinutes),
      ),
      venue: (data['venue'] as String?) ?? '',
    );
  }

  final BaseFields base;
  final String title;
  final String description;
  final String? imageUrl;
  final DateTime? startsAt;

  /// When the event finishes. Null on events saved before it existed,
  /// which are treated as a point event at [startsAt].
  final DateTime? endsAt;

  /// How long before [startsAt] the reminder goes to everyone going.
  final int reminderMinutesBefore;

  final String venue;

  String get id => base.id;

  /// Whether RSVPs are still open at [now].
  bool rsvpOpenAt(DateTime now) => rsvpWindowOpen(startsAt, now);

  /// Started but not yet over. Always false for a point event.
  bool isInProgressAt(DateTime now) {
    final starts = startsAt;
    final ends = endsAt;
    if (starts == null || ends == null) return false;
    return !now.isBefore(starts) && now.isBefore(ends);
  }

  Map<String, Object?> toFirestore() => {
    'title': title,
    'description': description,
    'imageUrl': imageUrl,
    'startsAt': startsAt,
    'endsAt': endsAt,
    'reminderMinutesBefore': clampReminderMinutes(reminderMinutesBefore),
    'venue': venue,
  };
}

/// When an event is on, for display: `3/12/2026 at 18:00 – 20:00`, or the
/// start alone for a point event. Times are shown as the device holds them.
String eventWhenLabel(Event event) {
  final starts = event.startsAt;
  if (starts == null) return '';

  String two(int value) => value.toString().padLeft(2, '0');
  String time(DateTime t) => '${two(t.hour)}:${two(t.minute)}';
  String date(DateTime t) => '${t.day}/${t.month}/${t.year}';

  final start = '${date(starts)} at ${time(starts)}';
  final ends = event.endsAt;
  if (ends == null || !ends.isAfter(starts)) return start;

  final sameDay =
      ends.year == starts.year &&
      ends.month == starts.month &&
      ends.day == starts.day;
  return sameDay
      ? '$start – ${time(ends)}'
      : '$start – ${date(ends)} at ${time(ends)}';
}

/// One member saying they are coming. One document per member per event.
class EventRsvp {
  const EventRsvp({
    required this.base,
    required this.eventId,
    required this.memberId,
  });

  factory EventRsvp.fromFirestore(
    DocumentSnapshot<Map<String, dynamic>> snapshot,
    SnapshotOptions? _,
  ) {
    final data = snapshot.data() ?? const <String, dynamic>{};
    return EventRsvp(
      base: BaseFields.fromMap(snapshot.id, data),
      eventId: (data['eventId'] as String?) ?? '',
      memberId: (data['memberId'] as String?) ?? '',
    );
  }

  final BaseFields base;
  final String eventId;
  final String memberId;

  String get id => base.id;

  /// The document id, derived rather than random.
  ///
  /// One RSVP per member per event is a rule, and a deterministic id makes
  /// it structural: a second tap overwrites the same document instead of
  /// creating a duplicate the rules would have to catch.
  static String idFor({required String eventId, required String memberId}) =>
      '${eventId}_$memberId';

  static Map<String, Object?> create({
    required String eventId,
    required String memberId,
  }) {
    return {
      'eventId': eventId,
      'memberId': memberId,
      ...BaseFields.onCreate(createdBy: memberId),
    };
  }
}

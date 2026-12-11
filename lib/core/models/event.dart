import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:deepfitness/core/models/base_fields.dart';
import 'package:deepfitness/core/utils/ist_time.dart';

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

/// Bounded RSVP window for events and upcoming classes:
/// opens 24 hours before `startsAt` and closes 15 minutes before `startsAt`.
const Duration kRsvpOpensBefore = Duration(hours: 24);
const Duration kRsvpClosesBefore = Duration(minutes: 15);

enum RsvpWindowStatus {
  notOpenYet,
  open,
  closed;

  bool get isOpen => this == RsvpWindowStatus.open;
}

/// Evaluates whether [now] falls within `[startsAt - 24h, startsAt - 15m]`.
RsvpWindowStatus rsvpWindowStatus(DateTime? startsAt, DateTime now) {
  if (startsAt == null) return RsvpWindowStatus.closed;
  final opensAt = startsAt.subtract(kRsvpOpensBefore);
  if (now.isBefore(opensAt)) return RsvpWindowStatus.notOpenYet;
  final closesAt = startsAt.subtract(kRsvpClosesBefore);
  if (now.isAfter(closesAt)) return RsvpWindowStatus.closed;
  return RsvpWindowStatus.open;
}

/// Whether a member may still RSVP or withdraw: only between 24 hours and
/// 15 minutes before [startsAt].
///
/// The security rules (`event_rsvps`) and `bookSession`/`cancelBooking`
/// callables enforce the exact same window against the server clock.
bool rsvpWindowOpen(DateTime? startsAt, DateTime now) =>
    rsvpWindowStatus(startsAt, now).isOpen;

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
    this.venueDetail,
    this.mapsUrl,
    this.audienceNote,
    this.capacity,
    this.rsvpCount = 0,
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
    final rawCapacity = data['capacity'];
    final parsedCapacity =
        rawCapacity == null ? null : readInt(rawCapacity, 0);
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
      venueDetail: data['venueDetail'] as String?,
      mapsUrl: data['mapsUrl'] as String?,
      audienceNote: data['audienceNote'] as String?,
      capacity: parsedCapacity != null && parsedCapacity > 0
          ? parsedCapacity
          : null,
      rsvpCount: readInt(data['rsvpCount'], 0),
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
  final String? venueDetail;
  final String? mapsUrl;
  final String? audienceNote;
  final int? capacity;

  /// Maintained on the server by `onEventRsvpCreated` / `onEventRsvpDeleted`
  /// so members see the attendee count without reading other members' RSVPs.
  final int rsvpCount;

  String get id => base.id;

  bool get hasCapacity => capacity != null && capacity! > 0;

  bool get isFull => hasCapacity && rsvpCount >= capacity!;

  int? get spotsLeft =>
      hasCapacity ? (capacity! - rsvpCount).clamp(0, capacity!) : null;

  /// Whether RSVPs are still open at [now] (and still under capacity if set).
  bool rsvpOpenAt(DateTime now) => rsvpWindowOpen(startsAt, now) && !isFull;

  /// Current RSVP window state at [now].
  RsvpWindowStatus rsvpStatusAt(DateTime now) =>
      rsvpWindowStatus(startsAt, now);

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
    'venueDetail': venueDetail,
    'mapsUrl': mapsUrl,
    'audienceNote': audienceNote,
    'capacity': capacity,
  };
}

/// When an event is on, for display: `3 Dec, 18:00 – 20:00`, or the start
/// alone for a point event. Always India time, the gym's clock, whatever
/// zone the device is set to.
String eventWhenLabel(Event event) {
  final starts = event.startsAt;
  if (starts == null) return '';

  final start = formatIst(starts);
  final ends = event.endsAt;
  if (ends == null || !ends.isAfter(starts)) return start;

  return sameIstDay(starts, ends)
      ? '$start – ${formatIstTime(ends)}'
      : '$start – ${formatIst(ends)}';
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

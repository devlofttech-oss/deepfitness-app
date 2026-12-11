import 'package:deepfitness/core/models/event.dart';
import 'package:deepfitness/core/utils/ist_time.dart';

/// The words the Events screens show, kept apart from the widgets so each
/// can be checked without building a screen.

/// The poster tag: `HAPPENING NOW`, `TODAY`, `TOMORROW`, `IN 14 DAYS`.
String eventCountdown(Event event, [DateTime? now]) {
  final current = now ?? DateTime.now();
  if (event.isInProgressAt(current)) return 'HAPPENING NOW';
  final starts = event.startsAt;
  if (starts == null) return 'UPCOMING';
  final startIst = toIst(starts);
  final days = DateTime(
    startIst.year,
    startIst.month,
    startIst.day,
  ).difference(istToday(current)).inDays;
  if (days <= 0) return 'TODAY';
  if (days == 1) return 'TOMORROW';
  return 'IN $days DAYS';
}

/// `Saturday 21 December`, in India time.
String eventDay(DateTime at) =>
    '${formatIstWeekday(at)} ${formatIstDateLong(at)}';

/// The list card's date line: `Saturday 21 December · 7:00 AM`.
String eventDateLine(Event event) {
  final starts = event.startsAt;
  if (starts == null) return 'Date to be announced';
  return '${eventDay(starts)} · ${formatIstTime12(starts)}';
}

/// Under the date on the detail page: `7:00 AM – 9:00 AM`, or the end day
/// too when the event runs past midnight.
String eventTimeRange(Event event) {
  final starts = event.startsAt;
  if (starts == null) return 'Time to be announced';
  final ends = event.endsAt;
  final from = formatIstTime12(starts);
  if (ends == null || !ends.isAfter(starts)) return 'Starts $from';
  final to = sameIstDay(starts, ends)
      ? formatIstTime12(ends)
      : '${formatIstDate(ends)}, ${formatIstTime12(ends)}';
  return '$from – $to';
}

/// A reminder offset in words: `24 hours`, `1 hour`, `90 minutes`, `2 days`.
String reminderOffset(int minutes) {
  if (minutes % 1440 == 0 && minutes > 1440) return '${minutes ~/ 1440} days';
  if (minutes % 60 == 0) {
    final hours = minutes ~/ 60;
    return hours == 1 ? '1 hour' : '$hours hours';
  }
  return '$minutes minutes';
}

/// The reminder note on the detail page, true to the event's own offset.
String reminderNote(Event event, {required bool going, DateTime? now}) {
  final current = now ?? DateTime.now();
  final status = event.rsvpStatusAt(current);
  final startsAt = event.startsAt;
  if (status == RsvpWindowStatus.notOpenYet && startsAt != null) {
    final opensAt = startsAt.subtract(kRsvpOpensBefore);
    return 'RSVP opens 24h before start (${formatIst(opensAt)} IST).';
  }
  if (status == RsvpWindowStatus.closed) {
    return going
        ? 'You are registered. RSVPs and cancellations close 15 minutes before start.'
        : 'RSVP closed 15 minutes before this event starts.';
  }
  final when = reminderOffset(event.reminderMinutesBefore);
  return going
      ? 'You will get a reminder $when before. Change that in notification settings.'
      : 'RSVP and you will get a reminder $when before. Change that in notification settings.';
}

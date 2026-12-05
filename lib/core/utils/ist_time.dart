/// Clock times for the gym, which is in Mysore.
///
/// Class and event times are always shown in India time (UTC+05:30, no
/// daylight saving), whatever zone the phone or the staff browser is set
/// to. A member travelling abroad still sees the time the class starts at
/// the gym.
const Duration istOffset = Duration(hours: 5, minutes: 30);

const _months = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

String _two(int value) => value.toString().padLeft(2, '0');

/// [value] moved to India time. The result is a UTC [DateTime] whose fields
/// read as the India wall clock; use it for display only.
DateTime toIst(DateTime value) => value.toUtc().add(istOffset);

/// `1 Jun, 09:00` in India time.
String formatIst(DateTime value) {
  final t = toIst(value);
  return '${t.day} ${_months[t.month - 1]}, ${_two(t.hour)}:${_two(t.minute)}';
}

/// `09:00` in India time.
String formatIstTime(DateTime value) {
  final t = toIst(value);
  return '${_two(t.hour)}:${_two(t.minute)}';
}

/// `1 Jun` in India time.
String formatIstDate(DateTime value) {
  final t = toIst(value);
  return '${t.day} ${_months[t.month - 1]}';
}

/// Whether [a] and [b] fall on the same India calendar day.
bool sameIstDay(DateTime a, DateTime b) {
  final x = toIst(a);
  final y = toIst(b);
  return x.year == y.year && x.month == y.month && x.day == y.day;
}

/// The instant at which India's clock reads the given date and time.
///
/// The dashboard's pickers hand back a wall-clock date and time; staff mean
/// the gym's clock, so the pick is read as India time even when the browser
/// is set to another zone.
DateTime fromIstWallClock(
  int year,
  int month,
  int day, [
  int hour = 0,
  int minute = 0,
]) => DateTime.utc(year, month, day, hour, minute).subtract(istOffset);

/// Today's date on India's clock, as a plain date for a date picker.
DateTime istToday([DateTime? now]) {
  final t = toIst(now ?? DateTime.now());
  return DateTime(t.year, t.month, t.day);
}

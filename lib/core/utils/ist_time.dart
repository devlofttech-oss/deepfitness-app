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

/// `5:30 PM` in India time, the clock style the member app shows.
String formatIstTime12(DateTime value) {
  final t = toIst(value);
  final hour = t.hour % 12 == 0 ? 12 : t.hour % 12;
  final suffix = t.hour < 12 ? 'AM' : 'PM';
  return '$hour:${_two(t.minute)} $suffix';
}

/// `1 Jun` in India time.
String formatIstDate(DateTime value) {
  final t = toIst(value);
  return '${t.day} ${_months[t.month - 1]}';
}

const _monthsLong = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

/// `4 January` in India time, for sentences such as "ends 4 January".
String formatIstDateLong(DateTime value) {
  final t = toIst(value);
  return '${t.day} ${_monthsLong[t.month - 1]}';
}

/// `December`: the India-time month [value] falls in.
String formatIstMonth(DateTime value) => _monthsLong[toIst(value).month - 1];

const _weekdaysLong = [
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
];

/// `Sunday`: the India-time weekday [value] falls on.
String formatIstWeekday(DateTime value) =>
    _weekdaysLong[toIst(value).weekday - 1];

/// How long ago [value] was, for an inbox row: `Just now`, `12 minutes ago`,
/// `2 hours ago`, `Yesterday · 7:40 PM`, `3 days ago`, `1 week ago`, and a
/// plain `9 Dec` (with the year when it differs) after that.
///
/// Calendar days are India days, so "Yesterday" flips at midnight in Mysore.
String formatIstRelative(DateTime value, [DateTime? now]) {
  final current = now ?? DateTime.now();
  final diff = current.difference(value);
  String plural(int n, String unit) => '$n $unit${n == 1 ? '' : 's'} ago';

  if (diff.inMinutes < 1) return 'Just now';
  if (diff.inMinutes < 60) return plural(diff.inMinutes, 'minute');
  if (sameIstDay(value, current)) return plural(diff.inHours, 'hour');

  final today = toIst(current);
  final then = toIst(value);
  final days = DateTime.utc(
    today.year,
    today.month,
    today.day,
  ).difference(DateTime.utc(then.year, then.month, then.day)).inDays;
  if (days == 1) return 'Yesterday · ${formatIstTime12(value)}';
  if (days < 7) return plural(days, 'day');
  if (days < 35) return plural(days ~/ 7, 'week');
  return then.year == today.year
      ? formatIstDate(value)
      : '${formatIstDate(value)} ${then.year}';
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

/// YYYY-MM-DD key for [value]'s calendar day in India time.
String istDateKey([DateTime? value]) {
  final t = toIst(value ?? DateTime.now());
  return '${t.year.toString().padLeft(4, '0')}-${_two(t.month)}-${_two(t.day)}';
}

/// Start of [value]'s India calendar day expressed as an instant.
DateTime istDayStart(DateTime value) {
  final t = toIst(value);
  return fromIstWallClock(t.year, t.month, t.day);
}

import 'package:deepfitness/core/utils/ist_time.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a UTC time is shown in India time', () {
    expect(formatIst(DateTime.utc(2026, 6, 1, 3, 30)), '1 Jun, 09:00');
  });

  test('a time written with the India offset reads the same', () {
    expect(
      formatIst(DateTime.parse('2026-06-01T09:00:00+05:30')),
      '1 Jun, 09:00',
    );
  });

  test('late UTC evening is the next morning in India', () {
    expect(formatIst(DateTime.utc(2026, 6, 1, 23, 30)), '2 Jun, 05:00');
    expect(formatIstTime(DateTime.utc(2026, 6, 1, 23, 30)), '05:00');
    expect(formatIstDate(DateTime.utc(2026, 6, 1, 23, 30)), '2 Jun');
  });

  test('the same India day is judged in India, not UTC', () {
    expect(
      sameIstDay(DateTime.utc(2026, 6, 1, 19), DateTime.utc(2026, 6, 2, 1)),
      isTrue,
    );
    expect(
      sameIstDay(DateTime.utc(2026, 6, 1, 18), DateTime.utc(2026, 6, 1, 19)),
      isFalse,
    );
  });

  test("a dashboard pick is read on India's clock", () {
    final instant = fromIstWallClock(2026, 6, 1, 9);
    expect(instant, DateTime.utc(2026, 6, 1, 3, 30));
    expect(formatIst(instant), '1 Jun, 09:00');
  });

  test("India's today can be ahead of UTC's", () {
    expect(istToday(DateTime.utc(2026, 6, 1, 20)), DateTime(2026, 6, 2));
  });

  test('12-hour clock reads the India time with AM and PM', () {
    // 00:00 UTC is 05:30 in India.
    expect(formatIstTime12(DateTime.utc(2026, 12, 20)), '5:30 AM');
    expect(formatIstTime12(DateTime.utc(2026, 12, 20, 12)), '5:30 PM');
    // 18:30 UTC is midnight in India, 06:30 UTC is noon.
    expect(formatIstTime12(DateTime.utc(2026, 12, 19, 18, 30)), '12:00 AM');
    expect(formatIstTime12(DateTime.utc(2026, 12, 20, 6, 30)), '12:00 PM');
  });

  group('formatIstRelative', () {
    // 14:30 UTC is 20:00 in India on 9 December.
    final now = DateTime.utc(2026, 12, 9, 14, 30);

    test('minutes and hours on the same India day', () {
      expect(formatIstRelative(now.subtract(const Duration(seconds: 20)), now),
          'Just now');
      expect(formatIstRelative(now.subtract(const Duration(minutes: 1)), now),
          '1 minute ago');
      expect(formatIstRelative(now.subtract(const Duration(minutes: 12)), now),
          '12 minutes ago');
      expect(formatIstRelative(now.subtract(const Duration(hours: 1)), now),
          '1 hour ago');
      expect(formatIstRelative(now.subtract(const Duration(hours: 2)), now),
          '2 hours ago');
    });

    test('yesterday is judged on the India calendar', () {
      // 8 Dec 19:40 India.
      expect(formatIstRelative(DateTime.utc(2026, 12, 8, 14, 10), now),
          'Yesterday · 7:40 PM');
      // 23:50 India on 8 Dec, only 20 hours earlier: still yesterday.
      expect(formatIstRelative(DateTime.utc(2026, 12, 8, 18, 20), now),
          'Yesterday · 11:50 PM');
    });

    test('days, weeks, then a date', () {
      expect(formatIstRelative(DateTime.utc(2026, 12, 6, 6), now), '3 days ago');
      expect(formatIstRelative(DateTime.utc(2026, 12, 2, 6), now), '1 week ago');
      expect(formatIstRelative(DateTime.utc(2026, 11, 18, 6), now), '3 weeks ago');
      expect(formatIstRelative(DateTime.utc(2026, 10, 1, 6), now), '1 Oct');
      expect(formatIstRelative(DateTime.utc(2025, 10, 1, 6), now), '1 Oct 2025');
    });
  });
}

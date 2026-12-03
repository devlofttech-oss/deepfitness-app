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
}

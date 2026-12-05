import 'package:deepfitness/core/models/app_notification.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('AppNotification', () {
    test('a row the functions wrote reads back whole', () {
      final row = AppNotification.fromMap({
        'memberId': 'member-1',
        'title': "You're booked",
        'body': 'Your place in Yoga is confirmed.',
        'type': 'booking_confirmed',
        'route': '/classes',
        'essential': true,
        'readAt': null,
        'createdAt': DateTime(2026, 12, 3, 9),
      }, 'n-1');

      expect(row.id, 'n-1');
      expect(row.type, 'booking_confirmed');
      expect(row.route, '/classes');
      expect(row.essential, isTrue);
      expect(row.isUnread, isTrue);
      expect(row.createdAt, DateTime(2026, 12, 3, 9));
    });

    test('missing fields fall back to the notices list', () {
      final row = AppNotification.fromMap({'title': 'Hello'}, 'n-2');
      expect(row.type, 'general');
      expect(row.route, '/notices');
      expect(row.essential, isFalse);
    });

    test('a route that is not an in-app path is not followed', () {
      final row = AppNotification.fromMap({
        'title': 'x',
        'route': 'https://evil.example',
      }, 'n-3');
      expect(row.route, '/notices');
    });

    test('the badge counts only unread rows', () {
      final rows = [
        AppNotification.fromMap({'title': 'a'}, '1'),
        AppNotification.fromMap({'title': 'b', 'readAt': DateTime(2026)}, '2'),
        AppNotification.fromMap({'title': 'c'}, '3'),
      ];
      expect(unreadCount(rows), 2);
      expect(unreadCount(const []), 0);
    });
  });
}

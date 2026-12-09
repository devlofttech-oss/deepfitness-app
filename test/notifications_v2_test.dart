import 'package:deepfitness/core/models/app_notification.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('AppNotification reads category and falls back for legacy rows', () {
    final categorized = AppNotification.fromMap({
      'memberId': 'm1',
      'title': 'New PB!',
      'type': 'personal_best',
      'category': 'leaderboard',
      'essential': false,
    }, 'n1');
    expect(categorized.category, 'leaderboard');
    expect(categorized.isUnread, isTrue);

    final legacyEssential = AppNotification.fromMap({
      'memberId': 'm1',
      'title': "You're booked",
      'type': 'booking_confirmed',
      'essential': true,
    }, 'n2');
    expect(legacyEssential.category, 'essential');
  });
}

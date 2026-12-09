import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:deepfitness/core/models/gym_info.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('GymInfo parses hours and checks IST open status accurately', () {
    final gym = GymInfo.fromMap({
      'name': 'Deep Fitness',
      'headline': 'Deep Fitness Mysore',
      'address': 'Saraswathipuram, Mysuru 570009',
      'lat': 12.3016,
      'lng': 76.6335,
      'hours': [
        {
          'day': 'Monday – Friday',
          'time': '5:00 AM – 10:00 PM',
          'days': [1, 2, 3, 4, 5],
          'openMinutes': 300,
          'closeMinutes': 1320,
          'isHoliday': false,
        },
        {
          'day': 'Sunday',
          'time': '7:00 AM – 1:00 PM',
          'days': [7],
          'openMinutes': 420,
          'closeMinutes': 780,
          'isHoliday': false,
        },
      ],
    });

    expect(gym.hours.length, 2);
    // Tuesday 2026-12-08 08:00 IST == 02:30 UTC -> open
    expect(gym.isOpenAt(DateTime.utc(2026, 12, 8, 2, 30)), isTrue);
    // Tuesday 2026-12-08 22:30 IST == 17:00 UTC -> closed
    expect(gym.isOpenAt(DateTime.utc(2026, 12, 8, 17, 0)), isFalse);
    // Sunday 2026-12-13 09:00 IST == 03:30 UTC -> open
    expect(gym.isOpenAt(DateTime.utc(2026, 12, 13, 3, 30)), isTrue);
  });

  test('FaqItem.listFromMap sorts by order and filters empty questions', () {
    final faqs = FaqItem.listFromMap({
      'items': [
        {'order': 2, 'question': 'Second?', 'answer': 'B'},
        {'order': 1, 'question': 'First?', 'answer': 'A'},
        {'order': 3, 'question': '', 'answer': 'Skipped'},
      ],
    });
    expect(faqs.map((f) => f.question).toList(), ['First?', 'Second?']);
  });

  test('StaffMember and MemberFeedback parse cleanly', () {
    final staff = StaffMember.fromMap('t1', {
      'name': 'Coach Vinay',
      'phone': '+919900000001',
      'whatsapp': '+919900000001',
      'role': 'trainer',
    });
    expect(staff.name, 'Coach Vinay');
    expect(staff.role, 'trainer');

    final fb = MemberFeedback.fromMap('f1', {
      'memberId': 'm1',
      'category': 'classes',
      'rating': 5,
      'message': 'Loved kettlebell flow',
      'contactOk': true,
      'createdAt': Timestamp.fromDate(DateTime.utc(2026, 12, 8)),
    });
    expect(fb.category, FeedbackCategory.classes);
    expect(fb.rating, 5);
    expect(fb.contactOk, isTrue);
  });
}

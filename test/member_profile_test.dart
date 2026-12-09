import 'package:deepfitness/core/models/base_fields.dart';
import 'package:deepfitness/core/models/member.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Member v2 profile fields & defaults', () {
    test('legacy document without v2 fields parses cleanly with safe defaults', () {
      final legacy = Member.fromMap({
        'name': 'Asha',
        'membershipStatus': 'active',
        'notificationsEnabled': false,
      }, 'uid-legacy');

      expect(legacy.name, 'Asha');
      expect(legacy.memberNumber, isNull);
      expect(legacy.planLabel, isNull);
      expect(legacy.effectivePlanLabel, 'Member');
      expect(legacy.goal, '');
      expect(legacy.heightCm, 0);
      expect(legacy.currentWeight, 0);
      expect(legacy.bmi, isNull);
      expect(legacy.bmiCategory, isNull);
      expect(legacy.emergencyContact, isNull);
      expect(legacy.preferredUnit, WeightUnit.kg);
      expect(legacy.themeMode, AppThemeMode.dark);
      // Falls back all three categories to legacy notificationsEnabled=false.
      expect(legacy.notificationPrefs.reminders, isFalse);
      expect(legacy.notificationPrefs.announcements, isFalse);
      expect(legacy.notificationPrefs.leaderboard, isFalse);
      expect(legacy.showOnLeaderboard, isFalse);
      expect(legacy.referralCode, isNull);
      expect(legacy.hasCompletedBodyProfile, isFalse);
    });

    test('full v2 document parses all fields and computes BMI & plan label', () {
      final member = Member.fromMap({
        'name': 'Arjun Rao',
        'membershipStatus': 'active',
        'joinedAt': DateTime(2026, 1, 1),
        'expiryDate': DateTime(2027, 1, 1),
        'memberNumber': 1042,
        'goal': MemberGoal.buildMuscle,
        'heightCm': 172,
        'currentWeight': 69.2,
        'trainerId': 'trainer-1',
        'trainerName': 'Coach Vinay',
        'emergencyContact': {
          'name': 'Priya Rao',
          'relationship': 'Sister',
          'phone': '+919876543210',
        },
        'preferredUnit': 'lb',
        'themeMode': 'light',
        'notificationPrefs': {
          'reminders': true,
          'announcements': false,
          'leaderboard': true,
        },
        'showOnLeaderboard': true,
        'referralCode': 'ARJUN1042',
        'profileCompletedAt': DateTime(2026, 1, 2),
      }, 'uid-1');

      expect(member.memberNumber, 1042);
      expect(member.effectivePlanLabel, 'Annual');
      expect(member.goal, 'build_muscle');
      expect(MemberGoal.labelFor(member.goal), 'Build muscle');
      expect(member.heightCm, 172);
      expect(member.currentWeight, 69.2);
      expect(member.bmi, closeTo(23.39, 0.05));
      expect(member.bmiCategory, 'Healthy');
      expect(member.trainerId, 'trainer-1');
      expect(member.trainerName, 'Coach Vinay');
      expect(member.emergencyContact?.name, 'Priya Rao');
      expect(member.emergencyContact?.relationship, 'Sister');
      expect(member.preferredUnit, WeightUnit.lb);
      expect(member.themeMode, AppThemeMode.light);
      expect(member.notificationPrefs.reminders, isTrue);
      expect(member.notificationPrefs.announcements, isFalse);
      expect(member.notificationPrefs.leaderboard, isTrue);
      expect(member.showOnLeaderboard, isTrue);
      expect(member.referralCode, 'ARJUN1042');
      expect(member.hasCompletedBodyProfile, isTrue);
    });

    test('explicit planLabel wins over derived expiry label', () {
      final member = Member(
        base: const BaseFields(id: 'm1'),
        name: 'Asha',
        membershipStatus: MembershipStatus.active,
        joinedAt: DateTime(2026, 1, 1),
        expiryDate: DateTime(2026, 2, 1),
        planLabel: 'Founders Pass',
      );
      expect(member.effectivePlanLabel, 'Founders Pass');
    });

    test('defensive numeric parsing handles string-encoded height and weight', () {
      final member = Member.fromMap({
        'name': 'Asha',
        'heightCm': '165',
        'currentWeight': '60.5 kg',
      }, 'm2');
      expect(member.heightCm, 165);
      expect(member.currentWeight, 60.5);
    });
  });
}

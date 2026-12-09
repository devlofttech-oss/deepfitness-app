import 'package:deepfitness/app/v2_theme.dart';
import 'package:deepfitness/core/widgets/v2/v2_kit.dart';
import 'package:deepfitness/core/models/base_fields.dart';
import 'package:deepfitness/core/models/gym_info.dart';
import 'package:deepfitness/core/models/member.dart';
import 'package:deepfitness/core/models/member_stats.dart';
import 'package:deepfitness/core/services/auth_service.dart';
import 'package:deepfitness/core/services/messaging_service.dart';
import 'package:deepfitness/core/services/storage_service.dart';
import 'package:deepfitness/features/auth/application/auth_controller.dart';
import 'package:deepfitness/features/auth/data/member_repository.dart';
import 'package:deepfitness/features/info/application/info_providers.dart';
import 'package:deepfitness/features/info/data/info_repository.dart';
import 'package:deepfitness/features/info/presentation/feedback_screen.dart';
import 'package:deepfitness/features/info/presentation/gym_info_screen.dart';
import 'package:deepfitness/features/info/presentation/help_faq_screen.dart';
import 'package:deepfitness/features/profile/presentation/edit_profile_screen.dart';
import 'package:deepfitness/features/profile/presentation/profile_screen.dart';
import 'package:deepfitness/features/profile/presentation/refer_friend_screen.dart';
import 'package:deepfitness/features/profile/presentation/settings_screen.dart';
import 'package:deepfitness/features/progress/application/progress_providers.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _StubAuthController extends AuthController {
  _StubAuthController(this._session);

  final AuthSession _session;

  @override
  Future<AuthSession> build() async => _session;

  @override
  Future<void> signOut() async {}
}

class _FakeUser implements User {
  @override
  String get uid => 'm1';

  @override
  String? get email => 'arjun@deepfitness.in';

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _StubAuthService implements AuthService {
  @override
  User? get currentUser => _FakeUser();

  @override
  bool get hasPasswordProvider => true;

  @override
  Future<void> updateDisplayName(String displayName) async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _StubStorageService implements StorageService {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _RecordingMemberRepo implements MemberRepository {
  AppThemeMode? savedTheme;
  WeightUnit? savedUnit;
  NotificationPrefs? savedPrefs;
  bool? savedLeaderboard;
  String? updatedGoal;
  double? updatedWeightKg;
  EmergencyContact? updatedEmergency;

  @override
  Future<void> setThemeMode({
    required String uid,
    required AppThemeMode themeMode,
  }) async {
    savedTheme = themeMode;
  }

  @override
  Future<void> setPreferredUnit({
    required String uid,
    required WeightUnit unit,
  }) async {
    savedUnit = unit;
  }

  @override
  Future<void> setNotificationPrefs({
    required String uid,
    required NotificationPrefs prefs,
  }) async {
    savedPrefs = prefs;
  }

  @override
  Future<void> setShowOnLeaderboard({
    required String uid,
    required bool show,
  }) async {
    savedLeaderboard = show;
  }

  @override
  Future<void> updateProfile({
    required String uid,
    required String name,
    String? phone,
    String? email,
    String? photoUrl,
    String? goal,
    double? heightCm,
    double? currentWeight,
    EmergencyContact? emergencyContact,
  }) async {
    updatedGoal = goal;
    updatedWeightKg = currentWeight;
    updatedEmergency = emergencyContact;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _RecordingMessaging implements MessagingService {
  bool? topicSubscribed;

  @override
  Future<void> syncAnnouncementsTopic(bool subscribed) async {
    topicSubscribed = subscribed;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _RecordingInfoRepo implements InfoRepository {
  FeedbackCategory? lastCategory;
  int? lastRating;
  String? lastMessage;
  bool? lastContactOk;

  @override
  Future<String> submitFeedback({
    required String memberId,
    required FeedbackCategory category,
    required int rating,
    required String message,
    required bool contactOk,
    String? appVersion,
    String? platform,
  }) async {
    lastCategory = category;
    lastRating = rating;
    lastMessage = message;
    lastContactOk = contactOk;
    return 'fb-1';
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

final _session = AuthSession(
  stage: AuthStage.ready,
  user: _FakeUser(),
  member: Member(
    base: const BaseFields(id: 'm1'),
    name: 'Arjun Rao',
    email: 'arjun@deepfitness.in',
    phone: '+919876543210',
    membershipStatus: MembershipStatus.active,
    joinedAt: DateTime(2025, 4, 10),
    expiryDate: DateTime.now().add(const Duration(days: 60)),
    memberNumber: 1042,
    goal: MemberGoal.buildMuscle,
    heightCm: 172,
    currentWeight: 70,
    trainerId: 't1',
    trainerName: 'Coach Vinay',
    referralCode: 'ARJUN1042',
    emergencyContact: const EmergencyContact(
      name: 'Priya Rao',
      relationship: 'Sister',
      phone: '+919900112233',
    ),
  ),
);

void main() {
  testWidgets('ProfileScreen shows member metrics, goal, and staff trainer card', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authControllerProvider.overrideWith(() => _StubAuthController(_session)),
          memberStatsProvider.overrideWith(
            (ref) => Stream.value(const MemberStats(uid: 'm1', totalSessions: 48)),
          ),
          staffMemberProvider('t1').overrideWith(
            (ref) => Stream.value(
              const StaffMember(
                id: 't1',
                name: 'Coach Vinay',
                role: 'Head Coach',
                phone: '+919845000001',
                whatsapp: '+919845000001',
              ),
            ),
          ),
        ],
        child: MaterialApp(
          theme: DfTheme.dark,
          home: const ProfileScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('ARJUN RAO'), findsOneWidget);
    expect(find.text('48'), findsOneWidget);
    expect(find.text('BUILD MUSCLE'), findsOneWidget);
    expect(find.text('COACH VINAY'), findsOneWidget);
    expect(find.bySemanticsLabel('Call Coach Vinay'), findsOneWidget);
    expect(
      find.bySemanticsLabel('Message Coach Vinay on WhatsApp'),
      findsOneWidget,
    );
  });

  testWidgets('EditProfileScreen saves goal, body weight, and emergency contact', (
    tester,
  ) async {
    final repo = _RecordingMemberRepo();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authControllerProvider.overrideWith(() => _StubAuthController(_session)),
          memberRepositoryProvider.overrideWithValue(repo),
          authServiceProvider.overrideWithValue(_StubAuthService()),
          storageServiceProvider.overrideWithValue(_StubStorageService()),
        ],
        child: MaterialApp(
          theme: DfTheme.dark,
          home: const EditProfileScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Arjun Rao'), findsOneWidget);
    await tester.ensureVisible(find.text('Get stronger'));
    await tester.tap(find.text('Get stronger'));
    await tester.pump();
    await tester.tap(find.text('SAVE CHANGES'));
    await tester.pumpAndSettle();

    expect(repo.updatedGoal, MemberGoal.getStronger);
    expect(repo.updatedWeightKg, closeTo(70.0, 0.1));
    expect(repo.updatedEmergency?.name, 'Priya Rao');
  });

  testWidgets('SettingsScreen updates theme, units, notifications, and deletion modal', (
    tester,
  ) async {
    final repo = _RecordingMemberRepo();
    final msg = _RecordingMessaging();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authControllerProvider.overrideWith(() => _StubAuthController(_session)),
          memberRepositoryProvider.overrideWithValue(repo),
          messagingServiceProvider.overrideWithValue(msg),
        ],
        child: MaterialApp(
          theme: DfTheme.dark,
          home: const SettingsScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('LIGHT'));
    await tester.pump();
    expect(repo.savedTheme, AppThemeMode.light);

    await tester.tap(find.text('POUNDS'));
    await tester.pump();
    expect(repo.savedUnit, WeightUnit.lb);

    await tester.ensureVisible(find.text('Gym announcements'));
    await tester.tap(find.text('Gym announcements'));
    await tester.pumpAndSettle();
    expect(repo.savedPrefs?.announcements, isFalse);
    expect(msg.topicSubscribed, isFalse);

    await tester.ensureVisible(find.text('DELETE ACCOUNT'));
    await tester.tap(find.text('DELETE ACCOUNT'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('confirm-delete-account')), findsOneWidget);
  });

  testWidgets('GymInfoScreen displays opening hours, holiday note, and contact actions', (
    tester,
  ) async {
    const info = GymInfo(
      name: 'Deep Fitness Mysore',
      headline: 'Saraswathipuram, Mysore',
      address: '2nd Stage, Saraswathipuram, Mysuru',
      phone: '+91 821 2345678',
      whatsapp: '+91 9845000000',
      holidayHours: 'Open morning batch on public holidays',
      hours: [
        GymHoursEntry(
          day: 'Monday – Saturday',
          time: '5:30 AM – 9:30 PM',
          days: [1, 2, 3, 4, 5, 6],
          openMinutes: 0,
          closeMinutes: 1440,
        ),
      ],
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          gymInfoProvider.overrideWith((ref) => Stream.value(info)),
        ],
        child: MaterialApp(
          theme: DfTheme.dark,
          home: const GymInfoScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('SARASWATHIPURAM, MYSORE'), findsOneWidget);
    expect(find.text('Monday – Saturday'), findsOneWidget);
    expect(find.text('CALL THE FRONT DESK'), findsOneWidget);
    expect(find.text('WHATSAPP'), findsOneWidget);
  });

  testWidgets('HelpFaqScreen filters FAQs via live search', (tester) async {
    const faqs = [
      FaqItem(
        question: 'How do I pause my plan?',
        answer: 'Speak with the front desk before your billing cycle renews.',
        order: 1,
      ),
      FaqItem(
        question: 'When does waitlist promote me?',
        answer: 'Automatically when an athlete cancels.',
        order: 2,
      ),
    ];

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          faqsProvider.overrideWith((ref) => Stream.value(faqs)),
        ],
        child: MaterialApp(
          theme: DfTheme.dark,
          home: const HelpFaqScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('How do I pause my plan?'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'waitlist');
    await tester.pumpAndSettle();

    expect(find.text('How do I pause my plan?'), findsNothing);
    expect(find.text('When does waitlist promote me?'), findsOneWidget);
  });

  testWidgets('FeedbackScreen submits category, rating, and message', (
    tester,
  ) async {
    final repo = _RecordingInfoRepo();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authControllerProvider.overrideWith(() => _StubAuthController(_session)),
          infoRepositoryProvider.overrideWithValue(repo),
        ],
        child: MaterialApp(
          theme: DfTheme.dark,
          home: const FeedbackScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Classes'));
    await tester.pump();
    await tester.tap(find.text('4'));
    await tester.pump();
    await tester.ensureVisible(find.byType(TextFormField));
    await tester.enterText(find.byType(TextFormField), 'More Sunday kettlebell!');
    await tester.tap(find.widgetWithText(PrimaryButton, 'SEND FEEDBACK'));
    await tester.pumpAndSettle();

    expect(repo.lastCategory, FeedbackCategory.classes);
    expect(repo.lastRating, 4);
    expect(repo.lastMessage, 'More Sunday kettlebell!');
    expect(repo.lastContactOk, isTrue);
  });

  testWidgets('ReferFriendScreen displays code without v1-cut referral tracker', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authControllerProvider.overrideWith(() => _StubAuthController(_session)),
        ],
        child: MaterialApp(
          theme: DfTheme.dark,
          home: const ReferFriendScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('ARJUN1042'), findsOneWidget);
    expect(find.text('SHARE INVITE'), findsOneWidget);
    expect(find.textContaining('friends joined'), findsNothing);
  });
}

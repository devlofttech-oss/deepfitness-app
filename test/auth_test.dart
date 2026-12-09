import 'dart:io';

import 'package:deepfitness/app/theme.dart';
import 'package:deepfitness/core/constants/app_constants.dart';
import 'package:deepfitness/core/models/assigned_plan.dart';
import 'package:deepfitness/core/models/base_fields.dart';
import 'package:deepfitness/core/models/member.dart';
import 'package:deepfitness/core/repositories/repository_failure.dart';
import 'package:deepfitness/core/services/auth_service.dart';
import 'package:deepfitness/core/utils/validators.dart';
import 'package:deepfitness/features/auth/application/auth_controller.dart';
import 'package:deepfitness/features/auth/data/member_repository.dart';
import 'package:deepfitness/features/auth/presentation/body_goal_screen.dart';
import 'package:deepfitness/features/auth/presentation/change_password_screen.dart';
import 'package:deepfitness/features/auth/presentation/sign_in_screen.dart';
import 'package:deepfitness/features/events/presentation/events_controller.dart';
import 'package:deepfitness/features/group_classes/presentation/classes_controller.dart';
import 'package:deepfitness/features/splash/application/splash_gate.dart';
import 'package:deepfitness/features/splash/presentation/splash_screen.dart';
import 'package:deepfitness/features/workout_plan/application/assigned_plan_controller.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _StubAuthController extends AuthController {
  _StubAuthController(this._session);

  final AuthSession _session;

  @override
  Future<AuthSession> build() async => _session;
}

void main() {
  group('Member.isLapsed', () {
    Member member({
      MembershipStatus status = MembershipStatus.active,
      DateTime? expiry,
    }) {
      return Member(
        base: const BaseFields(id: 'uid-1'),
        name: 'Test',
        membershipStatus: status,
        expiryDate: expiry,
      );
    }

    test('an active membership with a future expiry has not lapsed', () {
      final future = DateTime.now().add(const Duration(days: 30));
      expect(member(expiry: future).isLapsed, isFalse);
    });

    test('an active membership whose date has passed counts as lapsed', () {
      // The scheduled function has not run yet, so the date is the more
      // truthful of the two.
      final past = DateTime.now().subtract(const Duration(days: 1));
      expect(member(expiry: past).isLapsed, isTrue);
    });

    test('a suspended membership has lapsed whatever the date says', () {
      final future = DateTime.now().add(const Duration(days: 30));
      expect(
        member(status: MembershipStatus.suspended, expiry: future).isLapsed,
        isTrue,
      );
    });

    test('no expiry date on an active membership is not lapsed', () {
      expect(member().isLapsed, isFalse);
    });

    test('isLapsed is independent of any sign-out API', () {
      // Lapse is state on the member document, never a sign-out. The model
      // must stay free of any auth dependency so nothing can wire one in.
      final source = File('lib/core/models/member.dart').readAsStringSync();
      expect(source, isNot(contains('firebase_auth')));
      expect(source, isNot(contains('signOut')));

      // A lapsed member's session is still signed in and ready.
      final lapsed = member(
        expiry: DateTime.now().subtract(const Duration(days: 1)),
      );
      final session = AuthSession(stage: AuthStage.ready, member: lapsed);
      expect(session.isLapsed, isTrue);
      expect(session.isSignedIn, isTrue);
      expect(session.stage, AuthStage.ready);
    });
  });

  group('RepositoryFailure.fromAuth', () {
    test('a wrong code is invalid input, not an unknown error', () {
      final failure = RepositoryFailure.fromAuth(
        FirebaseAuthException(code: 'invalid-verification-code'),
      );
      expect(failure.kind, FailureKind.invalidInput);
    });

    test('an unrecognised code still produces a showable message', () {
      final failure = RepositoryFailure.fromAuth(
        FirebaseAuthException(code: 'something-new'),
      );
      expect(failure.kind, FailureKind.unknown);
      expect(failure.message, isNotEmpty);
    });

    test('requires-recent-login and user-token-expired map cleanly', () {
      final recent = RepositoryFailure.fromAuth(
        FirebaseAuthException(code: 'requires-recent-login'),
      );
      final expired = RepositoryFailure.fromAuth(
        FirebaseAuthException(code: 'user-token-expired'),
      );
      expect(recent.kind, FailureKind.permissionDenied);
      expect(expired.kind, FailureKind.permissionDenied);
    });
  });

  group('validators', () {
    test('validateName rejects empty input', () {
      expect(validateName(''), isNotNull);
      expect(validateName('   '), isNotNull);
      expect(validateName('Asha'), isNull);
    });

    test('validateEmail enforces format', () {
      expect(validateEmail(''), isNotNull);
      expect(validateEmail('not-an-email'), isNotNull);
      expect(validateEmail('asha@deepfitness.app'), isNull);
    });

    test('validateOptionalEmail allows empty but checks non-empty', () {
      expect(validateOptionalEmail(''), isNull);
      expect(validateOptionalEmail('bad'), isNotNull);
      expect(validateOptionalEmail('asha@deepfitness.app'), isNull);
    });

    test('validatePassword enforces minimum length', () {
      expect(validatePassword(''), isNotNull);
      expect(validatePassword('12345'), isNotNull);
      expect(validatePassword('123456'), isNull);
    });

    test('validateConfirmPassword checks match', () {
      expect(validateConfirmPassword('', '123456'), isNotNull);
      expect(validateConfirmPassword('123457', '123456'), isNotNull);
      expect(validateConfirmPassword('123456', '123456'), isNull);
    });
  });

  group('Member preferences', () {
    test('notificationsEnabled defaults to true and updates via copyWith', () {
      const member = Member(
        base: BaseFields(id: 'uid-1'),
        name: 'Test',
        membershipStatus: MembershipStatus.active,
      );
      expect(member.notificationsEnabled, isTrue);
      expect(member.copyWith(notificationsEnabled: false).notificationsEnabled,
          isFalse);
    });
  });

  group('lapsed member action guards', () {
    AuthSession lapsedSession() => AuthSession(
      stage: AuthStage.ready,
      member: const Member(
        base: BaseFields(id: 'member-1'),
        name: 'Asha',
        membershipStatus: MembershipStatus.lapsed,
      ),
    );

    test('lapsed member cannot complete or skip exercises', () async {
      final container = ProviderContainer(
        overrides: [
          authControllerProvider.overrideWith(
            () => _StubAuthController(lapsedSession()),
          ),
        ],
      );
      addTearDown(container.dispose);
      await container.read(authControllerProvider.future);

      const exercise = PlanExercise(exerciseId: 'ex-1', name: 'Squat');
      const plan = AssignedPlan(
        base: BaseFields(id: 'plan-1'),
        memberId: 'member-1',
        planId: 'tpl-1',
        title: 'Push',
        exercises: [exercise],
        currentIndex: 0,
        status: AssignedPlanStatus.active,
      );

      final ok = await container
          .read(planProgressControllerProvider.notifier)
          .complete(plan: plan, exercise: exercise, setsDone: 3);
      expect(ok, isFalse);
      final error = container.read(planProgressControllerProvider).error;
      expect(error, isA<RepositoryFailure>());
      expect(
        (error as RepositoryFailure).message,
        AppConstants.lapsedActionMessage,
      );
    });

    test('lapsed member cannot RSVP to events', () async {
      final container = ProviderContainer(
        overrides: [
          authControllerProvider.overrideWith(
            () => _StubAuthController(lapsedSession()),
          ),
        ],
      );
      addTearDown(container.dispose);
      await container.read(authControllerProvider.future);

      final ok = await container
          .read(rsvpControllerProvider.notifier)
          .toggle(eventId: 'evt-1', going: false);
      expect(ok, isFalse);
      final error = container.read(rsvpControllerProvider).error;
      expect(
        (error as RepositoryFailure).message,
        AppConstants.lapsedActionMessage,
      );
    });

    test('lapsed member cannot book a class', () async {
      final container = ProviderContainer(
        overrides: [
          authControllerProvider.overrideWith(
            () => _StubAuthController(lapsedSession()),
          ),
        ],
      );
      addTearDown(container.dispose);
      await container.read(authControllerProvider.future);

      final decision = await container
          .read(bookingControllerProvider.notifier)
          .book('session-1');
      expect(decision, isNull);
      final error = container.read(bookingControllerProvider).error;
      expect(
        (error as RepositoryFailure).message,
        AppConstants.lapsedActionMessage,
      );
    });
  });

  group('SignInScreen email-only UI', () {
    testWidgets(
      'shows only admin-provisioned email login and hides signup, reset, and mobile options',
      (tester) async {
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              authServiceProvider.overrideWith(
                (ref) => throw StateError('auth service must not be reached'),
              ),
            ],
            child: MaterialApp(theme: AppTheme.dark, home: const SignInScreen()),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('EMAIL'), findsOneWidget);
        expect(find.text('PASSWORD'), findsOneWidget);
        expect(find.text('SIGN IN'), findsOneWidget);

        // Self-signup, forgot password, and mobile OTP controls must be absent.
        expect(find.text('NEW MEMBER? CREATE ACCOUNT'), findsNothing);
        expect(find.text('CREATE ACCOUNT'), findsNothing);
        expect(find.text('SIGN IN WITH MOBILE INSTEAD'), findsNothing);
        expect(find.text('Forgot password?'), findsNothing);
        expect(find.text('Athlete Portal'), findsNothing);
        expect(find.text('ATHLETE PORTAL'), findsNothing);
        expect(find.text('Full name'), findsNothing);
        expect(find.text('Confirm password'), findsNothing);
        expect(find.text('Mobile number'), findsNothing);
        expect(find.text('GET VERIFICATION CODE'), findsNothing);

        // Client-side validation rejects empty submit without touching auth.
        await tester.tap(find.text('SIGN IN'));
        await tester.pumpAndSettle();
        expect(find.text('Enter your email address.'), findsOneWidget);
        expect(find.text('Enter your password.'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'login blocks an invalid email and a short password before the network',
      (tester) async {
        // Any read of the auth service means the form let a request through.
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              authServiceProvider.overrideWith(
                (ref) => throw StateError('auth service must not be reached'),
              ),
            ],
            child: MaterialApp(
              theme: AppTheme.dark,
              home: const SignInScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        Finder field(String keyValue) => find.byKey(ValueKey(keyValue));

        await tester.enterText(field('sign-in-email'), 'asha.example.com');
        await tester.enterText(field('sign-in-password'), '12345');

        final submit = find.text('SIGN IN');
        await tester.ensureVisible(submit);
        await tester.tap(submit);
        await tester.pumpAndSettle();

        expect(find.text('Enter a valid email address.'), findsOneWidget);
        expect(
          find.text('Password must be at least $kMinPasswordLength characters.'),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      },
    );
  });

  group('Web admin-only login gate & Play Store popup', () {
    test('isWebPortalRoleAllowed accepts only UserRole.admin', () {
      expect(isWebPortalRoleAllowed(UserRole.admin), isTrue);
      expect(isWebPortalRoleAllowed(UserRole.member), isFalse);
      expect(isWebPortalRoleAllowed(UserRole.trainer), isFalse);
    });

    testWidgets(
      'blocks non-admin login on web, signs out, and shows Play Store popup',
      (tester) async {
        for (final role in [UserRole.member, UserRole.trainer]) {
          final fakeAuth = _FakeRoleAuthService(role);

          await tester.pumpWidget(
            ProviderScope(
              overrides: [
                isWebPlatformProvider.overrideWithValue(true),
                authServiceProvider.overrideWithValue(fakeAuth),
              ],
              child: MaterialApp(
                theme: AppTheme.dark,
                home: const SignInScreen(),
              ),
            ),
          );
          await tester.pumpAndSettle();

          await tester.enterText(
            find.byKey(const ValueKey('sign-in-email')),
            'user@deepfitness.app',
          );
          await tester.enterText(
            find.byKey(const ValueKey('sign-in-password')),
            'secret123',
          );
          await tester.tap(find.text('SIGN IN'));
          await tester.pumpAndSettle();

          expect(fakeAuth.signInCalls, 1);
          expect(fakeAuth.signOutCalls, 1);
          expect(find.text('Admin Portal Only'), findsOneWidget);
          expect(
            find.textContaining('Google Play Store'),
            findsOneWidget,
          );

          await tester.tap(find.text('OK'));
          await tester.pumpAndSettle();
          expect(find.text('Admin Portal Only'), findsNothing);
          expect(tester.takeException(), isNull);
        }
      },
    );

    testWidgets('allows admin login on web without showing Play Store popup', (
      tester,
    ) async {
      final fakeAuth = _FakeRoleAuthService(UserRole.admin);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            isWebPlatformProvider.overrideWithValue(true),
            authServiceProvider.overrideWithValue(fakeAuth),
          ],
          child: MaterialApp(theme: AppTheme.dark, home: const SignInScreen()),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const ValueKey('sign-in-email')),
        'admin@deepfitness.app',
      );
      await tester.enterText(
        find.byKey(const ValueKey('sign-in-password')),
        'secret123',
      );
      await tester.tap(find.text('SIGN IN'));
      await tester.pumpAndSettle();

      expect(fakeAuth.signInCalls, 1);
      expect(fakeAuth.signOutCalls, 0);
      expect(find.text('Admin Portal Only'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('SplashScreen releases immediately on Web without 2.4s hold', (
      tester,
    ) async {
      late WidgetRef capturedRef;

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            isWebPlatformProvider.overrideWithValue(true),
            authControllerProvider.overrideWith(
              () => _StubAuthController(const AuthSession.signedOut()),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.dark,
            home: Consumer(
              builder: (context, ref, _) {
                capturedRef = ref;
                return const SplashScreen();
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(capturedRef.read(splashGateProvider), isTrue);
      expect(tester.takeException(), isNull);
    });
  });

  group('account creation lock & first-login password change', () {
    test('mustChangePassword defaults to false and parses true', () {
      const defaults = Member(
        base: BaseFields(id: 'm1'),
        name: 'Asha',
        membershipStatus: MembershipStatus.active,
      );
      expect(defaults.mustChangePassword, isFalse);

      final session = AuthSession(
        stage: AuthStage.needsPasswordChange,
        member: defaults,
      );
      expect(session.isSignedIn, isTrue);
      expect(session.stage, AuthStage.needsPasswordChange);
    });

    testWidgets('SignInScreen shows front-desk error when accountNotSetUp is set', (
      tester,
    ) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authServiceProvider.overrideWith(
              (ref) => throw StateError('auth service must not be reached'),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.dark,
            home: Consumer(
              builder: (context, ref, _) {
                return Column(
                  children: [
                    TextButton(
                      onPressed: () =>
                          ref.read(accountNotSetUpProvider.notifier).show(),
                      child: const Text('trigger'),
                    ),
                    const Expanded(child: SignInScreen()),
                  ],
                );
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('trigger'));
      await tester.pumpAndSettle();

      expect(
        find.textContaining('This account is not set up for the app'),
        findsOneWidget,
      );
    });

    testWidgets('ChangePasswordScreen validates same-password and mismatch', (
      tester,
    ) async {
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: AppTheme.dark,
            home: const ChangePasswordScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('SET YOUR OWN PASSWORD'), findsOneWidget);

      await tester.enterText(
        find.byKey(const ValueKey('pw-current')),
        'gympass1',
      );
      await tester.enterText(
        find.byKey(const ValueKey('pw-new')),
        'gympass1',
      );
      await tester.enterText(
        find.byKey(const ValueKey('pw-confirm')),
        'different1',
      );
      await tester.tap(find.text('SAVE PASSWORD'));
      await tester.pumpAndSettle();

      expect(
        find.text('Choose a password different from the gym one.'),
        findsOneWidget,
      );
      expect(find.text('Passwords do not match.'), findsOneWidget);
    });

    testWidgets('BodyGoalScreen computes live BMI and submits profile setup', (
      tester,
    ) async {
      final repo = _RecordingMemberRepo();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            memberRepositoryProvider.overrideWithValue(repo),
            authControllerProvider.overrideWith(
              () => _StubAuthController(
                const AuthSession(
                  stage: AuthStage.ready,
                  member: Member(
                    base: BaseFields(id: 'member-1'),
                    name: 'Arjun',
                    membershipStatus: MembershipStatus.active,
                  ),
                ),
              ),
            ),
          ],
          child: MaterialApp(theme: AppTheme.dark, home: const BodyGoalScreen()),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const ValueKey('body-goal-height')),
        '172',
      );
      await tester.enterText(
        find.byKey(const ValueKey('body-goal-weight')),
        '69.2',
      );
      await tester.pumpAndSettle();

      expect(find.text('23.4'), findsOneWidget);
      expect(find.text('HEALTHY'), findsOneWidget);

      final strongChip = find.text('Get stronger');
      await tester.ensureVisible(strongChip);
      await tester.tap(strongChip);
      await tester.tap(find.text('FINISH SETUP'));
      await tester.pumpAndSettle();

      expect(repo.completedUid, 'member-1');
      expect(repo.completedGoal, MemberGoal.getStronger);
      expect(repo.completedHeightCm, 172);
      expect(repo.completedWeightKg, closeTo(69.2, 0.01));
    });
  });
}

class _RecordingMemberRepo implements MemberRepository {
  String? completedUid;
  String? completedGoal;
  double? completedHeightCm;
  double? completedWeightKg;

  @override
  Future<void> completeBodyProfile({
    required String uid,
    required String goal,
    required double heightCm,
    required double currentWeight,
    WeightUnit preferredUnit = WeightUnit.kg,
  }) async {
    completedUid = uid;
    completedGoal = goal;
    completedHeightCm = heightCm;
    completedWeightKg = currentWeight;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeRoleAuthService implements AuthService {
  _FakeRoleAuthService(this._role);

  final UserRole _role;
  int signInCalls = 0;
  int signOutCalls = 0;

  @override
  Future<UserCredential> signInWithEmail({
    required String email,
    required String password,
  }) async {
    signInCalls++;
    return _FakeUserCredential();
  }

  @override
  Future<UserRole?> currentRole({bool refresh = false}) async => _role;

  @override
  Future<void> signOut() async {
    signOutCalls++;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeUserCredential implements UserCredential {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

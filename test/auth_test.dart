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
import 'package:deepfitness/features/auth/presentation/sign_in_screen.dart';
import 'package:deepfitness/features/events/presentation/events_controller.dart';
import 'package:deepfitness/features/group_classes/presentation/classes_controller.dart';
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
  group('normalizePhone', () {
    test('leaves an international number alone', () {
      expect(normalizePhone('+447700900123'), '+447700900123');
    });

    test('adds the default country code to a national number', () {
      expect(normalizePhone('9876543210'), '+919876543210');
    });

    test('drops the trunk zero before adding the country code', () {
      expect(normalizePhone('09876543210'), '+919876543210');
    });

    test('strips spaces, brackets and dashes', () {
      expect(normalizePhone('(098) 7654-3210'), '+919876543210');
    });
  });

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

  group('SignInScreen email & signup UI', () {
    testWidgets('opens on email tab by default and switches to signup/mobile', (
      tester,
    ) async {
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(theme: AppTheme.dark, home: const SignInScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Email'), findsOneWidget);
      expect(find.text('Password'), findsOneWidget);
      expect(find.text('SIGN IN'), findsOneWidget);

      // Client-side validation rejects empty submit without touching auth.
      await tester.tap(find.text('SIGN IN'));
      await tester.pumpAndSettle();
      expect(find.text('Enter your email address.'), findsOneWidget);
      expect(find.text('Enter your password.'), findsOneWidget);

      // Switch to Sign Up mode.
      await tester.tap(find.text('NEW MEMBER? CREATE ACCOUNT'));
      await tester.pumpAndSettle();
      expect(find.text('Full name'), findsOneWidget);
      expect(find.text('Confirm password'), findsOneWidget);
      expect(find.text('CREATE ACCOUNT'), findsOneWidget);

      // Mobile OTP toggle still works untouched.
      final mobileToggle = find.text('SIGN IN WITH MOBILE INSTEAD');
      await tester.ensureVisible(mobileToggle);
      await tester.tap(mobileToggle);
      await tester.pumpAndSettle();
      expect(find.text('Mobile number'), findsOneWidget);
      expect(find.text('GET VERIFICATION CODE'), findsOneWidget);
    });

    testWidgets(
      'signup blocks an invalid email and a short password before the network',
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

        await tester.tap(find.text('NEW MEMBER? CREATE ACCOUNT'));
        await tester.pumpAndSettle();

        Finder field(String label) =>
            find.widgetWithText(TextFormField, label);

        await tester.enterText(field('Full name'), 'Asha Rao');
        await tester.enterText(field('Email'), 'asha.example.com');
        await tester.enterText(field('Password'), '12345');
        await tester.enterText(field('Confirm password'), '12345');

        final submit = find.text('CREATE ACCOUNT');
        await tester.ensureVisible(submit);
        await tester.tap(submit);
        await tester.pumpAndSettle();

        expect(find.text('Enter a valid email address.'), findsOneWidget);
        expect(
          find.text('Password must be at least $kMinPasswordLength characters.'),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);

        // Mismatched confirmation is also caught on the device.
        await tester.enterText(field('Email'), 'asha@example.com');
        await tester.enterText(field('Password'), '123456');
        await tester.enterText(field('Confirm password'), '654321');
        await tester.ensureVisible(submit);
        await tester.tap(submit);
        await tester.pumpAndSettle();

        expect(find.text('Enter a valid email address.'), findsNothing);
        expect(find.text('Passwords do not match.'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  });
}

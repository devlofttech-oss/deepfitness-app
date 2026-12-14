import 'package:deepfitness/admin/application/admin_controllers.dart';
import 'package:deepfitness/admin/application/admin_theme_controller.dart';
import 'package:deepfitness/admin/data/admin_repository.dart';
import 'package:deepfitness/admin/presentation/add_member_dialog.dart';
import 'package:deepfitness/admin/presentation/admin_members_screen.dart';
import 'package:deepfitness/admin/presentation/edit_member_login_dialog.dart';
import 'package:deepfitness/admin/presentation/admin_shell.dart';
import 'package:deepfitness/admin/presentation/group_class_dialog.dart';
import 'package:deepfitness/app/theme.dart';
import 'package:deepfitness/core/models/base_fields.dart';
import 'package:deepfitness/core/models/group_class.dart';
import 'package:deepfitness/core/models/member.dart';
import 'package:deepfitness/core/repositories/repository_failure.dart';
import 'package:deepfitness/core/services/connectivity_service.dart';
import 'package:deepfitness/features/auth/application/auth_controller.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _StubAuthController extends AuthController {
  _StubAuthController(this._session);

  final AuthSession _session;

  @override
  Future<AuthSession> build() async => _session;
}

class _StubMembersList extends AdminMembersList {
  _StubMembersList(this._items);

  final List<Member> _items;

  @override
  Future<List<Member>> build() async => _items;
}

void main() {
  group('AdminShell header, sidebar & theme toggle', () {
    testWidgets('renders top header and toggles Light/Dark mode cleanly', (
      tester,
    ) async {
      Brightness? observedBrightness;

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authControllerProvider.overrideWith(
              () => _StubAuthController(
                const AuthSession(
                  stage: AuthStage.ready,
                  role: UserRole.admin,
                  member: Member(
                    base: BaseFields(id: 'admin-1'),
                    name: 'Pramodh',
                    email: 'admin@deepfitness.app',
                    membershipStatus: MembershipStatus.active,
                    role: UserRole.admin,
                  ),
                ),
              ),
            ),
            isOfflineProvider.overrideWith((ref) => Stream.value(false)),
          ],
          child: MaterialApp(
            theme: AppTheme.dark,
            home: AdminShell(
              location: '/admin/members',
              child: Builder(
                builder: (context) {
                  observedBrightness = Theme.of(context).brightness;
                  return const Center(child: Text('Body content'));
                },
              ),
            ),
          ),
        ),
      );

      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpAndSettle();

      expect(find.text('Portal'), findsNothing);
      expect(find.text('Members'), findsOneWidget);
      expect(find.text('Pramodh'), findsOneWidget);
      expect(find.text('ADMIN'), findsOneWidget);
      expect(find.text('Light mode'), findsOneWidget);
      expect(find.text('Sign out'), findsOneWidget);
      expect(find.byKey(const ValueKey('admin-theme-toggle')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('admin-sidebar-toggle')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('admin-sign-out')), findsOneWidget);
      expect(observedBrightness, Brightness.dark);

      // Toggle to Light mode from sidebar.
      await tester.tap(find.byKey(const ValueKey('admin-theme-toggle')));
      await tester.pumpAndSettle();

      expect(find.text('Dark mode'), findsOneWidget);
      expect(observedBrightness, Brightness.light);

      // Toggle back to Dark mode from sidebar.
      await tester.tap(find.byKey(const ValueKey('admin-theme-toggle')));
      await tester.pumpAndSettle();

      expect(find.text('Light mode'), findsOneWidget);
      expect(observedBrightness, Brightness.dark);

      // Collapse sidebar cleanly: hamburger stays hidden until hovering logo.
      expect(find.text('MANAGEMENT'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('admin-sidebar-toggle')));
      await tester.pumpAndSettle();
      expect(find.text('MANAGEMENT'), findsNothing);
      expect(find.byKey(const ValueKey('admin-sidebar-toggle')), findsNothing);
      expect(find.byKey(const ValueKey('admin-theme-toggle')), findsOneWidget);
      expect(find.byKey(const ValueKey('admin-sign-out')), findsOneWidget);

      // Theme toggle also works while sidebar is collapsed.
      await tester.tap(find.byKey(const ValueKey('admin-theme-toggle')));
      await tester.pumpAndSettle();
      expect(observedBrightness, Brightness.light);

      // Hover over logo to reveal the hamburger and open sidebar.
      final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await gesture.addPointer(location: Offset.zero);
      addTearDown(gesture.removePointer);
      await gesture.moveTo(
        tester.getCenter(find.byKey(const ValueKey('admin-logo-hover'))),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('admin-sidebar-toggle')),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const ValueKey('admin-sidebar-toggle')));
      await tester.pumpAndSettle();
      expect(find.text('MANAGEMENT'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    test('AdminThemeController toggles dark and light modes', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      expect(container.read(adminThemeModeProvider), ThemeMode.dark);
      container.read(adminThemeModeProvider.notifier).toggle();
      expect(container.read(adminThemeModeProvider), ThemeMode.light);
      container.read(adminThemeModeProvider.notifier).setMode(ThemeMode.dark);
      expect(container.read(adminThemeModeProvider), ThemeMode.dark);
    });
  });

  group('AdminMembersScreen laptop table & filters', () {
    final sampleMembers = <Member>[
      Member(
        base: const BaseFields(id: 'm1'),
        name: 'Asha Rao',
        email: 'asha@deepfitness.app',
        phone: '+919876543210',
        membershipStatus: MembershipStatus.active,
        expiryDate: DateTime.now().add(const Duration(days: 30)),
        role: UserRole.member,
      ),
      Member(
        base: const BaseFields(id: 'm2'),
        name: 'Vikram Nair',
        email: 'vikram@deepfitness.app',
        phone: '+919988776655',
        membershipStatus: MembershipStatus.lapsed,
        expiryDate: DateTime.now().subtract(const Duration(days: 5)),
        role: UserRole.member,
      ),
      Member(
        base: const BaseFields(id: 't1'),
        name: 'Coach Kiran',
        email: 'kiran@deepfitness.app',
        phone: '+919112233445',
        membershipStatus: MembershipStatus.active,
        expiryDate: DateTime.now().add(const Duration(days: 60)),
        role: UserRole.trainer,
      ),
    ];

    testWidgets(
      'displays stats, full-width columns, and filters by status and email',
      (tester) async {
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              authControllerProvider.overrideWith(
                () => _StubAuthController(
                  const AuthSession(
                    stage: AuthStage.ready,
                    role: UserRole.admin,
                  ),
                ),
              ),
              isOfflineProvider.overrideWith((ref) => Stream.value(false)),
              adminMembersProvider.overrideWith(
                () => _StubMembersList(sampleMembers),
              ),
            ],
            child: MaterialApp(
              theme: AppTheme.dark,
              home: const AdminShell(
                location: '/admin/members',
                child: AdminMembersScreen(),
              ),
            ),
          ),
        );

        tester.view.physicalSize = const Size(1440, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpAndSettle();

        expect(find.text('LOADED MEMBERS'), findsOneWidget);
        expect(find.text('ACTIVE MEMBERSHIPS'), findsOneWidget);
        expect(find.text('LAPSED MEMBERSHIPS'), findsOneWidget);
        expect(find.text('All (3)'), findsOneWidget);
        expect(find.text('Active (2)'), findsOneWidget);
        expect(find.text('Lapsed (1)'), findsOneWidget);
        expect(find.text('Staff (1)'), findsOneWidget);

        expect(find.text('Asha Rao'), findsOneWidget);
        expect(find.text('Vikram Nair'), findsOneWidget);
        expect(find.text('Coach Kiran'), findsOneWidget);

        // Filter to Lapsed only.
        await tester.tap(find.text('Lapsed (1)'));
        await tester.pumpAndSettle();
        expect(find.text('Vikram Nair'), findsOneWidget);
        expect(find.text('Asha Rao'), findsNothing);
        expect(find.text('Coach Kiran'), findsNothing);

        // Switch back to All and search by email.
        await tester.tap(find.text('All (3)'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField), 'kiran@deepfitness');
        await tester.pumpAndSettle();
        expect(find.text('Coach Kiran'), findsOneWidget);
        expect(find.text('Asha Rao'), findsNothing);

        // Empty search yields Clear filters action.
        await tester.enterText(find.byType(TextField), 'does-not-exist');
        await tester.pumpAndSettle();
        expect(find.text('No members match that.'), findsOneWidget);
        await tester.tap(find.text('Clear filters'));
        await tester.pumpAndSettle();
        expect(find.text('Asha Rao'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  });

  group('GroupClassDialog Google Drive default', () {
    testWidgets('defaults to Google Drive and extracts Drive share file id', (
      tester,
    ) async {
      GroupClass? saved;

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: AppTheme.dark,
            home: Scaffold(
              body: Builder(
                builder: (context) => ElevatedButton(
                  onPressed: () async {
                    saved = await showDialog<GroupClass>(
                      context: context,
                      builder: (_) => const GroupClassDialog(),
                    );
                  },
                  child: const Text('Open dialog'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open dialog'));
      await tester.pumpAndSettle();

      expect(find.text('Google Drive'), findsOneWidget);
      expect(find.text('Drive link or file id (optional)'), findsOneWidget);

      await tester.enterText(
        find.widgetWithText(TextField, 'Title'),
        'Morning Core',
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Drive link or file id (optional)'),
        'https://drive.google.com/file/d/1DriveFileId/view?usp=sharing',
      );
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(saved, isNotNull);
      expect(saved!.videoProvider, VideoProvider.drive);
      expect(saved!.videoId, '1DriveFileId');
      expect(
        saved!.openUrl,
        'https://drive.google.com/file/d/1DriveFileId/view',
      );
      expect(tester.takeException(), isNull);
    });
  });

  group('AddMemberDialog & AdminRepository phone helper', () {
    test(
      'formatOptionalE164Phone normalizes Indian/E.164 numbers or returns null',
      () {
        expect(AdminRepository.formatOptionalE164Phone(null), isNull);
        expect(AdminRepository.formatOptionalE164Phone('   '), isNull);
        expect(
          AdminRepository.formatOptionalE164Phone('9876543210'),
          '+919876543210',
        );
        expect(
          AdminRepository.formatOptionalE164Phone('09876543210'),
          '+919876543210',
        );
        expect(
          AdminRepository.formatOptionalE164Phone('+91 98765-43210'),
          '+919876543210',
        );
        expect(
          () => AdminRepository.formatOptionalE164Phone('12345'),
          throwsFormatException,
        );
      },
    );

    testWidgets(
      'validates fields and calls createMember with email, password, and expiry',
      (tester) async {
        final fakeRepo = _FakeCreateMemberRepository();

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              adminRepositoryProvider.overrideWithValue(fakeRepo),
              adminMembersProvider.overrideWith(
                () => _StubMembersList(const []),
              ),
            ],
            child: MaterialApp(
              theme: AppTheme.dark,
              home: Scaffold(
                body: Builder(
                  builder: (context) => ElevatedButton(
                    onPressed: () => showAddMemberDialog(context),
                    child: const Text('Add member'),
                  ),
                ),
              ),
            ),
          ),
        );

        tester.view.physicalSize = const Size(1280, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.tap(find.text('Add member'));
        await tester.pumpAndSettle();

        expect(find.text('Step 1 of 2'), findsOneWidget);

        // Empty Next validates the login step only.
        await tester.tap(find.byKey(const ValueKey('add-member-next')));
        await tester.pumpAndSettle();
        expect(find.text('Enter your name.'), findsOneWidget);
        expect(find.text('Enter your email address.'), findsOneWidget);
        expect(find.text('Enter your password.'), findsOneWidget);
        expect(find.text('80–250 cm'), findsNothing);
        expect(fakeRepo.calls, 0);

        await tester.enterText(
          find.widgetWithText(TextFormField, 'Full name'),
          'Meera Shetty',
        );
        await tester.enterText(
          find.widgetWithText(TextFormField, 'Email'),
          'meera@deepfitness.app',
        );
        await tester.enterText(
          find.widgetWithText(TextFormField, 'Password'),
          'DeepFit@123',
        );
        await tester.enterText(
          find.widgetWithText(TextFormField, 'Phone number (optional)'),
          '9876543210',
        );
        await tester.tap(find.text('+3 Months'));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('add-member-next')));
        await tester.pumpAndSettle();

        expect(find.text('Step 2 of 2'), findsOneWidget);
        await tester.tap(find.byKey(const ValueKey('submit-add-member')));
        await tester.pumpAndSettle();
        expect(find.text('80–250 cm'), findsOneWidget);
        expect(find.text('Enter weight'), findsOneWidget);
        expect(fakeRepo.calls, 0);

        await tester.enterText(
          find.byKey(const ValueKey('add-member-height')),
          '172',
        );
        await tester.enterText(
          find.byKey(const ValueKey('add-member-weight')),
          '69',
        );
        await tester.tap(find.text('Lose weight'));
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const ValueKey('submit-add-member')));
        await tester.pumpAndSettle();

        expect(fakeRepo.calls, 1);
        expect(fakeRepo.lastName, 'Meera Shetty');
        expect(fakeRepo.lastEmail, 'meera@deepfitness.app');
        expect(fakeRepo.lastPassword, 'DeepFit@123');
        expect(fakeRepo.lastPhone, '9876543210');
        expect(fakeRepo.lastExpiryDate, isNotNull);
        expect(fakeRepo.lastGoal, MemberGoal.loseWeight);
        expect(fakeRepo.lastHeightCm, 172);
        expect(fakeRepo.lastWeightKg, 69);
        expect(fakeRepo.lastUnit, WeightUnit.kg);

        // Confirmation dialog shows shareable login details.
        expect(find.text('Member account created'), findsOneWidget);
        expect(find.textContaining('meera@deepfitness.app'), findsOneWidget);
        expect(find.textContaining('DeepFit@123'), findsOneWidget);

        await tester.tap(find.text('Done'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'keeps dialog open and shows server error when createMember fails',
      (tester) async {
        final fakeRepo = _FakeCreateMemberRepository(
          errorToThrow: const RepositoryFailure(
            FailureKind.conflict,
            'An account already uses those details.',
          ),
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [adminRepositoryProvider.overrideWithValue(fakeRepo)],
            child: MaterialApp(
              theme: AppTheme.dark,
              home: Scaffold(
                body: Builder(
                  builder: (context) => ElevatedButton(
                    onPressed: () => showAddMemberDialog(context),
                    child: const Text('Add member'),
                  ),
                ),
              ),
            ),
          ),
        );

        tester.view.physicalSize = const Size(1280, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.tap(find.text('Add member'));
        await tester.pumpAndSettle();

        await tester.enterText(
          find.widgetWithText(TextFormField, 'Full name'),
          'Rohan',
        );
        await tester.enterText(
          find.widgetWithText(TextFormField, 'Email'),
          'rohan@deepfitness.app',
        );
        await tester.tap(
          find.byKey(const ValueKey('generate-member-password')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('add-member-next')));
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byKey(const ValueKey('add-member-height')),
          '180',
        );
        await tester.enterText(
          find.byKey(const ValueKey('add-member-weight')),
          '75',
        );
        await tester.tap(find.byKey(const ValueKey('submit-add-member')));
        await tester.pumpAndSettle();

        expect(
          find.text('An account already uses those details.'),
          findsOneWidget,
        );
        expect(find.text('Create member'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  });

  group('EditMemberLoginDialog', () {
    testWidgets('does not show a stored password and refuses a no-op save', (
      tester,
    ) async {
      final repo = _FakeLoginRepository();
      await _openEditLogin(tester, repo);

      expect(find.text('stored-secret'), findsNothing);
      expect(find.text('New password'), findsOneWidget);
      final passwordField = tester.widget<TextFormField>(
        find.byKey(const ValueKey('edit-login-password')),
      );
      expect(passwordField.controller?.text, isEmpty);
      expect(
        find.textContaining('The current password cannot be shown'),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const ValueKey('edit-login-save')));
      await tester.pumpAndSettle();

      expect(repo.calls, 0);
      expect(
        find.text('Change the email, the password, or both.'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('shows a new password once, and only the one just set', (
      tester,
    ) async {
      final repo = _FakeLoginRepository();
      await _openEditLogin(tester, repo);

      await tester.enterText(
        find.byKey(const ValueKey('edit-login-password')),
        'secret1',
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('edit-login-require-change')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('edit-login-save')));
      await tester.pumpAndSettle();

      expect(repo.calls, 1);
      expect(repo.uid, 'member-1');
      expect(repo.email, isNull);
      expect(repo.password, 'secret1');
      expect(repo.requirePasswordChange, isFalse);
      expect(find.text('Edit login'), findsNothing);
      expect(find.text('New password'), findsOneWidget);
      expect(find.textContaining('Password: secret1'), findsOneWidget);
      expect(
        find.textContaining('only time this password is shown'),
        findsOneWidget,
      );

      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      expect(find.textContaining('secret1'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('updates the email without inventing a password', (
      tester,
    ) async {
      final repo = _FakeLoginRepository();
      await _openEditLogin(tester, repo);

      await tester.enterText(
        find.byKey(const ValueKey('edit-login-email')),
        'meera.new@deepfitness.app',
      );
      await tester.tap(find.byKey(const ValueKey('edit-login-save')));
      await tester.pumpAndSettle();

      expect(repo.calls, 1);
      expect(repo.email, 'meera.new@deepfitness.app');
      expect(repo.password, isNull);
      expect(find.text('Sign-in email updated.'), findsOneWidget);
      expect(find.text('New password'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('keeps the dialog open when the server rejects the change', (
      tester,
    ) async {
      final repo = _FakeLoginRepository(
        error: const RepositoryFailure(
          FailureKind.conflict,
          'Another account already uses that email.',
        ),
      );
      await _openEditLogin(tester, repo);

      await tester.enterText(
        find.byKey(const ValueKey('edit-login-email')),
        'taken@deepfitness.app',
      );
      await tester.tap(find.byKey(const ValueKey('edit-login-save')));
      await tester.pumpAndSettle();

      expect(
        find.text('Another account already uses that email.'),
        findsOneWidget,
      );
      expect(find.text('Update login'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}

Future<void> _openEditLogin(
  WidgetTester tester,
  _FakeLoginRepository repo,
) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [adminRepositoryProvider.overrideWithValue(repo)],
      child: MaterialApp(
        theme: AppTheme.dark,
        home: Scaffold(
          body: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () => showEditMemberLoginDialog(
                context,
                uid: 'member-1',
                name: 'Meera Shetty',
                currentEmail: 'meera@deepfitness.app',
              ),
              child: const Text('Edit'),
            ),
          ),
        ),
      ),
    ),
  );

  tester.view.physicalSize = const Size(1280, 1000);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.tap(find.text('Edit'));
  await tester.pumpAndSettle();
}

class _FakeCreateMemberRepository implements AdminRepository {
  _FakeCreateMemberRepository({this.errorToThrow});

  final RepositoryFailure? errorToThrow;
  int calls = 0;
  String? lastName;
  String? lastEmail;
  String? lastPassword;
  String? lastPhone;
  DateTime? lastExpiryDate;
  String? lastGoal;
  double? lastHeightCm;
  double? lastWeightKg;
  WeightUnit? lastUnit;

  @override
  Future<CreatedMemberResult> createMember({
    required String name,
    required String email,
    required String password,
    String? phone,
    DateTime? expiryDate,
    required String goal,
    required double heightCm,
    required double weightKg,
    required WeightUnit preferredUnit,
  }) async {
    calls++;
    lastName = name;
    lastEmail = email;
    lastPassword = password;
    lastPhone = phone;
    lastExpiryDate = expiryDate;
    lastGoal = goal;
    lastHeightCm = heightCm;
    lastWeightKg = weightKg;
    lastUnit = preferredUnit;

    if (errorToThrow != null) throw errorToThrow!;

    return CreatedMemberResult(
      id: 'uid-new-1',
      email: email.trim(),
      password: password,
      name: name.trim(),
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeLoginRepository implements AdminRepository {
  _FakeLoginRepository({this.error});

  final RepositoryFailure? error;
  int calls = 0;
  String? uid;
  String? email;
  String? password;
  bool? requirePasswordChange;

  @override
  Future<void> updateMemberLogin({
    required String uid,
    String? email,
    String? password,
    bool requirePasswordChange = true,
  }) async {
    calls++;
    this.uid = uid;
    this.email = email;
    this.password = password;
    this.requirePasswordChange = requirePasswordChange;
    if (error != null) throw error!;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

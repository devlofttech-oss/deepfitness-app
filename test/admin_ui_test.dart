import 'dart:async';

import 'package:deepfitness/admin/application/admin_controllers.dart';
import 'package:deepfitness/admin/application/admin_theme_controller.dart';
import 'package:deepfitness/admin/data/admin_repository.dart';
import 'package:deepfitness/admin/presentation/admin_members_screen.dart';
import 'package:deepfitness/admin/presentation/admin_shell.dart';
import 'package:deepfitness/admin/presentation/group_class_dialog.dart';
import 'package:deepfitness/app/theme.dart';
import 'package:deepfitness/core/models/base_fields.dart';
import 'package:deepfitness/core/models/group_class.dart';
import 'package:deepfitness/core/models/member.dart';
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
              adminAllMembersProvider.overrideWith((ref) => sampleMembers),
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

        // Members are managed in the ERP: rows open the member, nothing more.
        expect(find.text('Membership'), findsNothing);
        expect(find.text('Open'), findsNWidgets(3));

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

  group('AdminMembersScreen search beyond the loaded page', () {
    Member member(String id, String name, {bool lapsed = false}) => Member(
      base: BaseFields(id: id),
      name: name,
      email: '$id@deepfitness.app',
      membershipStatus: lapsed
          ? MembershipStatus.lapsed
          : MembershipStatus.active,
      expiryDate: DateTime.now().add(Duration(days: lapsed ? -5 : 30)),
      role: UserRole.member,
    );
    final loaded = [member('m1', 'Asha Rao')];
    final everyone = [
      ...loaded,
      member('m2', 'Zoya Khan'),
      member('m3', 'Vikram Nair', lapsed: true),
    ];

    Future<void> pump(
      WidgetTester tester,
      Future<List<Member>> Function() readAll,
    ) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        ProviderScope(
          retry: (_, _) => null,
          overrides: [
            adminMembersProvider.overrideWith(() => _StubMembersList(loaded)),
            adminAllMembersProvider.overrideWith((ref) => readAll()),
          ],
          child: MaterialApp(
            theme: AppTheme.dark,
            home: const Scaffold(body: AdminMembersScreen()),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('finds a member who was not loaded, reading everyone once', (
      tester,
    ) async {
      var reads = 0;
      final answer = Completer<List<Member>>();
      await pump(tester, () {
        reads++;
        return answer.future;
      });
      expect(reads, 0);
      expect(find.text('Zoya Khan'), findsNothing);

      await tester.enterText(find.byType(TextField), 'zo');
      await tester.pump();
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.text('No members match that.'), findsNothing);

      // Typing carries on while the read is under way.
      await tester.enterText(find.byType(TextField), 'zoya');
      answer.complete(everyone);
      await tester.pumpAndSettle();
      expect(find.text('Zoya Khan'), findsOneWidget);
      expect(find.text('Asha Rao'), findsNothing);
      expect(reads, 1);
    });

    testWidgets('the filters cover everyone too', (tester) async {
      await pump(tester, () async => everyone);
      await tester.tap(find.text('Lapsed (0)'));
      await tester.pumpAndSettle();
      expect(find.text('Vikram Nair'), findsOneWidget);
      expect(find.text('Lapsed (1)'), findsOneWidget);
    });

    testWidgets('a failed read says so and can be retried', (tester) async {
      var fail = true;
      await pump(tester, () async {
        if (fail) throw Exception('offline');
        return everyone;
      });
      await tester.enterText(find.byType(TextField), 'zoya');
      await tester.pumpAndSettle();
      expect(find.text('Could not search all members.'), findsOneWidget);
      expect(find.text('No members match that.'), findsNothing);

      fail = false;
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(find.text('Zoya Khan'), findsOneWidget);
    });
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

  group('AdminRepository phone helper', () {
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
  });
}

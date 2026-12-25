import 'package:deepfitness/admin/presentation/admin_shell.dart';
import 'package:deepfitness/admin/presentation/staff_denied_screen.dart';
import 'package:deepfitness/app/theme.dart';
import 'package:deepfitness/core/models/assigned_plan.dart';
import 'package:deepfitness/core/models/base_fields.dart';
import 'package:deepfitness/core/models/event.dart';
import 'package:deepfitness/core/models/member.dart';
import 'package:deepfitness/core/services/connectivity_service.dart';
import 'package:deepfitness/core/widgets/df_chrome.dart';
import 'package:deepfitness/core/widgets/df_network_image.dart';
import 'package:deepfitness/features/auth/application/auth_controller.dart';
import 'package:deepfitness/features/auth/presentation/renewal_screen.dart';
import 'package:deepfitness/features/auth/presentation/sign_in_screen.dart';
import 'package:deepfitness/features/events/presentation/events_controller.dart';
import 'package:deepfitness/features/home/presentation/home_screen.dart';
import 'package:deepfitness/features/info/application/info_providers.dart';
import 'package:deepfitness/features/notifications/presentation/announcements_controller.dart';
import 'package:deepfitness/features/splash/presentation/splash_screen.dart';
import 'package:deepfitness/features/workout_plan/application/assigned_plan_controller.dart';
import 'package:deepfitness/features/workout_report/domain/report_range.dart';
import 'package:deepfitness/features/workout_report/domain/workout_report.dart';
import 'package:deepfitness/features/workout_report/presentation/report_controller.dart';
import 'package:deepfitness/features/workout_report/presentation/report_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _StubAuthController extends AuthController {
  _StubAuthController(this._session);

  final AuthSession _session;

  @override
  Future<AuthSession> build() async => _session;
}

class _StubUpcomingEventsController extends UpcomingEventsController {
  @override
  Future<List<Event>> build() async => const [];
}

Finder _assetFinder(String assetName) => find.byWidgetPredicate(
  (widget) =>
      widget is Image &&
      widget.image is AssetImage &&
      (widget.image as AssetImage).assetName == assetName,
);

Finder _logoAssetFinder() => _assetFinder('assets/logo-transparent.png');

void main() {
  testWidgets(
    'DfBrandBar uses assets/logo.png instead of a placeholder letter',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark,
          home: const Scaffold(appBar: DfBrandBar()),
        ),
      );
      await tester.pumpAndSettle();

      expect(_logoAssetFinder(), findsOneWidget);
      expect(find.text('D'), findsNothing);
      expect(find.text('DEEP FITNESS MYSORE'), findsOneWidget);
    },
  );

  testWidgets('DfBrandTitle renders assets/logo.png beside the screen title', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: Scaffold(
          appBar: AppBar(title: const DfBrandTitle('ALL WORKOUTS')),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(_logoAssetFinder(), findsOneWidget);
    expect(find.text('DEEP FITNESS MYSORE'), findsOneWidget);
    expect(find.text('ALL WORKOUTS'), findsOneWidget);
  });

  testWidgets(
    'SplashScreen removes Ready to level up and shows Deep Fitness Mysore',
    (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authControllerProvider.overrideWith(
              () => _StubAuthController(const AuthSession.signedOut()),
            ),
          ],
          child: MaterialApp(theme: AppTheme.dark, home: const SplashScreen()),
        ),
      );
      await tester.pump(const Duration(milliseconds: 800));

      expect(_logoAssetFinder(), findsOneWidget);
      expect(find.text('Ready to level up?'), findsNothing);
      expect(
        find.byWidgetPredicate(
          (widget) =>
              widget is RichText &&
              widget.text.toPlainText() == 'DEEP FITNESS MYSORE',
        ),
        findsOneWidget,
      );

      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
    },
  );

  testWidgets('SignInScreen renders centered enlarged assets/logo.png', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(theme: AppTheme.dark, home: const SignInScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(_logoAssetFinder(), findsOneWidget);
    final logoImage = tester.widget<Image>(_logoAssetFinder());
    expect(logoImage.width, 96);
    expect(logoImage.height, 96);
    expect(
      find.ancestor(of: _logoAssetFinder(), matching: find.byType(Center)),
      findsWidgets,
    );
    expect(find.text('D'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('RenewalScreen shows assets/logo.png', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authControllerProvider.overrideWith(
            () => _StubAuthController(
              const AuthSession(stage: AuthStage.ready, role: UserRole.member),
            ),
          ),
        ],
        child: MaterialApp(theme: AppTheme.dark, home: const RenewalScreen()),
      ),
    );
    await tester.pumpAndSettle();
    expect(_logoAssetFinder(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('StaffDeniedScreen shows assets/logo.png', (tester) async {
    await tester.pumpWidget(
      MaterialApp(theme: AppTheme.dark, home: const StaffDeniedScreen()),
    );
    await tester.pumpAndSettle();
    expect(_logoAssetFinder(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'AdminShell shows assets/logo.png in collapsed and extended rail',
    (tester) async {
      Widget shell() => ProviderScope(
        overrides: [
          authControllerProvider.overrideWith(
            () => _StubAuthController(
              const AuthSession(stage: AuthStage.ready, role: UserRole.admin),
            ),
          ),
          isOfflineProvider.overrideWith((ref) => Stream.value(false)),
        ],
        child: MaterialApp(
          theme: AppTheme.dark,
          home: const AdminShell(
            location: '/admin/members',
            child: SizedBox.shrink(),
          ),
        ),
      );

      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(shell());
      await tester.pumpAndSettle();
      expect(_logoAssetFinder(), findsOneWidget);
      expect(find.byIcon(Icons.shield_outlined), findsNothing);
      expect(find.text('DEEP FITNESS MYSORE'), findsOneWidget);
      expect(find.text('STAFF PORTAL'), findsOneWidget);

      tester.view.physicalSize = const Size(900, 800);
      await tester.pumpWidget(shell());
      await tester.pumpAndSettle();
      expect(_logoAssetFinder(), findsOneWidget);
      expect(find.byIcon(Icons.shield_outlined), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'ReportSummary embeds assets/logo.png for shared progress cards',
    (tester) async {
      final report = WorkoutReport(
        range: ReportRange.week(DateTime(2026, 11, 11)),
        completed: 3,
        skipped: 0,
        totalSets: 9,
        currentStreak: 2,
        longestStreak: 4,
        daily: const [],
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark,
          home: Scaffold(
            body: SingleChildScrollView(child: ReportSummary(report: report)),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(_logoAssetFinder(), findsOneWidget);
      expect(find.text('DEEP FITNESS MYSORE'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('HomeScreen displays poster hero and assets/logo.png', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authControllerProvider.overrideWith(
            () => _StubAuthController(
              const AuthSession(
                stage: AuthStage.ready,
                member: Member(
                  base: BaseFields(id: 'm1'),
                  name: 'Rahul',
                  membershipStatus: MembershipStatus.active,
                ),
              ),
            ),
          ),
          activePlansProvider.overrideWith(
            (ref) => Stream<List<AssignedPlan>>.value(const []),
          ),
          latestPlanProvider.overrideWith(
            (ref) => Stream<AssignedPlan?>.value(null),
          ),
          myNotificationsProvider.overrideWith((ref) => Stream.value(const [])),
          workoutReportProvider.overrideWith(
            (ref) async => WorkoutReport.from(
              range: ReportRange.week(DateTime(2026, 11, 11)),
              logs: const [],
            ),
          ),
          upcomingEventsProvider.overrideWith(
            _StubUpcomingEventsController.new,
          ),
          homeBannerProvider.overrideWith((ref) => Stream<String?>.value(null)),
        ],
        child: MaterialApp(theme: AppTheme.dark, home: const HomeScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(_logoAssetFinder(), findsOneWidget);
    expect(find.text('DEEP FITNESS MYSORE'), findsOneWidget);
    expect(
      find.textContaining('BETTER HEALTH', findRichText: true),
      findsOneWidget,
    );
    expect(find.textContaining('NAMASKARA'), findsNothing);
    expect(find.textContaining('Gokulam 3rd Stage'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('an uploaded home banner replaces the built-in poster', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          homeBannerProvider.overrideWith(
            (ref) => Stream<String?>.value('https://example.com/banner.jpg'),
          ),
        ],
        child: const MaterialApp(home: Scaffold(body: PosterHero())),
      ),
    );
    await tester.pump();

    expect(find.byType(DfNetworkImage), findsOneWidget);
    expect(
      find.textContaining('BETTER HEALTH', findRichText: true),
      findsNothing,
    );
    expect(tester.takeException(), isNull);
  });
}

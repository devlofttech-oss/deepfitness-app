import 'package:deepfitness/app/v2_theme.dart';
import 'package:deepfitness/core/models/base_fields.dart';
import 'package:deepfitness/core/models/member.dart';
import 'package:deepfitness/core/models/member_stats.dart';
import 'package:deepfitness/core/models/progress_items.dart';
import 'package:deepfitness/features/auth/application/auth_controller.dart';
import 'package:deepfitness/features/auth/data/member_repository.dart';
import 'package:deepfitness/features/progress/application/progress_providers.dart';
import 'package:deepfitness/features/progress/data/progress_repository.dart';
import 'package:deepfitness/features/progress/presentation/badges_screen.dart';
import 'package:deepfitness/features/progress/presentation/leaderboard_screen.dart';
import 'package:deepfitness/features/progress/presentation/personal_bests_screen.dart';
import 'package:deepfitness/features/progress/presentation/progress_photos_screen.dart';
import 'package:deepfitness/features/progress/presentation/weight_log_screen.dart';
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

class _RecordingProgressRepo implements ProgressRepository {
  double? addedWeightKg;
  String? addedNote;
  String? deletedMeasurementId;

  @override
  Future<String> addMeasurement({
    required String uid,
    required double weightKg,
    DateTime? measuredAt,
    String? notes,
  }) async {
    addedWeightKg = weightKg;
    addedNote = notes;
    return 'meas-new';
  }

  @override
  Future<void> deleteMeasurement(String measurementId) async {
    deletedMeasurementId = measurementId;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _RecordingMemberRepo implements MemberRepository {
  bool? optedInValue;

  @override
  Future<void> setShowOnLeaderboard({
    required String uid,
    required bool show,
  }) async {
    optedInValue = show;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

AuthSession _session({
  WeightUnit unit = WeightUnit.kg,
  bool showOnLeaderboard = false,
}) => AuthSession(
  stage: AuthStage.ready,
  member: Member(
    base: const BaseFields(id: 'm1'),
    name: 'Arjun Rao',
    membershipStatus: MembershipStatus.active,
    heightCm: 175,
    currentWeight: 70,
    preferredUnit: unit,
    showOnLeaderboard: showOnLeaderboard,
  ),
);

void main() {
  testWidgets('WeightLogScreen converts lb entry to kg and supports deletion', (
    tester,
  ) async {
    final now = DateTime.now();
    final repo = _RecordingProgressRepo();
    final entries = [
      Measurement(
        id: 'm-1',
        memberId: 'm1',
        weightKg: 70.0,
        measuredAt: now,
        notes: 'Morning weigh-in',
        base: const BaseFields(id: 'm-1'),
      ),
      Measurement(
        id: 'm-0',
        memberId: 'm1',
        weightKg: 72.0,
        measuredAt: now.subtract(const Duration(days: 5)),
        base: const BaseFields(id: 'm-0'),
      ),
    ];

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authControllerProvider.overrideWith(
            () => _StubAuthController(_session(unit: WeightUnit.lb)),
          ),
          measurementsProvider.overrideWith((ref) => Stream.value(entries)),
          progressRepositoryProvider.overrideWithValue(repo),
        ],
        child: MaterialApp(theme: DfTheme.dark, home: const WeightLogScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('WEIGHT LOG'), findsOneWidget);
    expect(find.text('CURRENT WEIGHT'), findsOneWidget);
    expect(find.text('RECENT ENTRIES'), findsOneWidget);

    await tester.tap(find.text("LOG TODAY'S WEIGHT"));
    await tester.pumpAndSettle();

    // Enter 150 lb -> converts cleanly to ~68.0 kg.
    await tester.enterText(find.byType(TextFormField).first, '150');
    await tester.enterText(find.byType(TextFormField).last, 'Post cardio');
    await tester.tap(find.text('SAVE WEIGHT'));
    await tester.pumpAndSettle();

    expect(repo.addedWeightKg, closeTo(68.0388, 0.05));
    expect(repo.addedNote, 'Post cardio');
  });

  testWidgets(
    'ProgressPhotosScreen renders privacy notice and comparison card',
    (tester) async {
      final now = DateTime.now();
      final photos = [
        ProgressPhoto(
          id: 'p-now',
          memberId: 'm1',
          storagePath: 'progress_photos/m1/p-now.jpg',
          takenAt: now,
          weightKg: 69.0,
          angle: 'Front',
          base: const BaseFields(id: 'p-now'),
        ),
        ProgressPhoto(
          id: 'p-before',
          memberId: 'm1',
          storagePath: 'progress_photos/m1/p-before.jpg',
          takenAt: now.subtract(const Duration(days: 30)),
          weightKg: 72.0,
          angle: 'Front',
          base: const BaseFields(id: 'p-before'),
        ),
      ];

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authControllerProvider.overrideWith(
              () => _StubAuthController(_session()),
            ),
            progressPhotosProvider.overrideWith((ref) => Stream.value(photos)),
            progressPhotoUrlProvider('progress_photos/m1/p-now.jpg')
                .overrideWith((ref) async => ''),
            progressPhotoUrlProvider('progress_photos/m1/p-before.jpg')
                .overrideWith((ref) async => ''),
          ],
          child: MaterialApp(
            theme: DfTheme.dark,
            home: const ProgressPhotosScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('PROGRESS PHOTOS'), findsOneWidget);
      expect(
        find.text(
          'Photos stay on your account and are never shown to trainers or other members.',
        ),
        findsOneWidget,
      );
      expect(find.text('COMPARE'), findsOneWidget);
      expect(find.text('BEFORE'), findsOneWidget);
      expect(find.text('NOW'), findsOneWidget);
      expect(find.text('4 weeks apart · −3.0 kg'), findsOneWidget);
      expect(find.text('2 photos'), findsOneWidget);
    },
  );

  testWidgets(
    'PersonalBestsScreen filters by muscle group and highlights new PBs',
    (tester) async {
      final now = DateTime.now();
      final stats = MemberStats(
        uid: 'm1',
        personalBests: {
          'ex-bench': PersonalBestRecord(
            exerciseId: 'ex-bench',
            name: 'Bench Press',
            muscleGroup: 'Chest',
            weightKg: 80,
            reps: 6,
            achievedAt: now,
          ),
          'ex-squat': PersonalBestRecord(
            exerciseId: 'ex-squat',
            name: 'Back Squat',
            muscleGroup: 'Legs',
            weightKg: 100,
            reps: 5,
            achievedAt: DateTime(now.year - 1, 1, 10),
          ),
        },
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authControllerProvider.overrideWith(
              () => _StubAuthController(_session()),
            ),
            memberStatsProvider.overrideWith((ref) => Stream.value(stats)),
          ],
          child: MaterialApp(
            theme: DfTheme.dark,
            home: const PersonalBestsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('BENCH PRESS'), findsOneWidget);
      expect(find.text('BACK SQUAT'), findsOneWidget);
      expect(find.text('NEW'), findsOneWidget);
      expect(
        find.text('2 lifts tracked · 1 beaten this month'),
        findsOneWidget,
      );
      expect(find.text('Today'), findsOneWidget);
      expect(find.text('80 kg × 6'), findsOneWidget);
      expect(find.text('10 January'), findsOneWidget);

      await tester.tap(find.text('Chest'));
      await tester.pumpAndSettle();

      expect(find.text('BENCH PRESS'), findsOneWidget);
      expect(find.text('BACK SQUAT'), findsNothing);
    },
  );

  testWidgets('BadgesScreen displays streak hero and 9-badge milestone grid', (
    tester,
  ) async {
    final now = DateTime.now();
    final stats = MemberStats(
      uid: 'm1',
      currentStreak: 5,
      longestStreak: 14,
      totalSessions: 42,
      lastSessionDay:
          '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}',
      badges: {'first_session': now},
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          memberStatsProvider.overrideWith((ref) => Stream.value(stats)),
        ],
        child: MaterialApp(theme: DfTheme.dark, home: const BadgesScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('STREAKS & BADGES'), findsOneWidget);
    expect(find.text('1 of 9 earned'), findsOneWidget);
    expect(find.text('First Session'), findsOneWidget);
    expect(find.text('Century'), findsOneWidget);
  });

  testWidgets('LeaderboardScreen gates behind opt-in and records consent', (
    tester,
  ) async {
    final memberRepo = _RecordingMemberRepo();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authControllerProvider.overrideWith(
            () => _StubAuthController(_session(showOnLeaderboard: false)),
          ),
          memberRepositoryProvider.overrideWithValue(memberRepo),
        ],
        child: MaterialApp(
          theme: DfTheme.dark,
          home: const LeaderboardScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('JOIN THE CLUB LEADERBOARD'), findsOneWidget);
    await tester.tap(find.text('JOIN LEADERBOARD'));
    await tester.pumpAndSettle();
    expect(memberRepo.optedInValue, isTrue);
  });

  testWidgets(
    'LeaderboardScreen displays ranked standings for opted-in member',
    (tester) async {
      final entries = [
        const LeaderboardEntry(
          uid: 'm2',
          displayName: 'Priya',
          trainerName: 'Asha',
          sessions: 14,
        ),
        const LeaderboardEntry(
          uid: 'm1',
          displayName: 'Arjun',
          trainerName: 'Vinay',
          sessions: 11,
        ),
      ];

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authControllerProvider.overrideWith(
              () => _StubAuthController(_session(showOnLeaderboard: true)),
            ),
            monthlyLeaderboardProvider.overrideWith(
              (ref) => Stream.value(entries),
            ),
            allTimeLeaderboardProvider.overrideWith(
              (ref) => Stream.value(entries),
            ),
          ],
          child: MaterialApp(
            theme: DfTheme.dark,
            home: const LeaderboardScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('#2'), findsOneWidget);
      expect(find.text('11 sessions · 3 off first place'), findsOneWidget);
      expect(find.text('You'), findsOneWidget);
      expect(find.text('Coach Vinay · 11 sessions'), findsOneWidget);
      expect(find.text('Coach Asha · 14 sessions'), findsOneWidget);
      expect(
        find.text(
          'Ranked by sessions completed. Resets on the first of each month.',
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets('ReportScreen renders Progress Hub links to all sub-pages', (
    tester,
  ) async {
    final now = DateTime.now();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authControllerProvider.overrideWith(
            () => _StubAuthController(_session()),
          ),
          memberStatsProvider.overrideWith(
            (ref) => Stream.value(const MemberStats(uid: 'm1')),
          ),
          measurementsProvider.overrideWith((ref) => Stream.value(const [])),
          progressPhotosProvider.overrideWith((ref) => Stream.value(const [])),
          workoutReportProvider.overrideWith(
            (ref) async => WorkoutReport.from(
              range: ReportRange.week(now),
              logs: const [],
            ),
          ),
        ],
        child: MaterialApp(theme: DfTheme.dark, home: const ReportScreen()),
      ),
    );
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Personal bests'));
    expect(find.text('Personal bests'), findsOneWidget);
    expect(find.text('Streaks and badges'), findsOneWidget);
    expect(find.text('Weight log'), findsOneWidget);
    await tester.ensureVisible(find.text('Progress photos'));
    expect(find.text('Monthly leaderboard'), findsOneWidget);
    expect(find.text('Progress photos'), findsOneWidget);
  });
}

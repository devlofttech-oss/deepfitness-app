import 'package:deepfitness/app/v2_theme.dart';
import 'package:deepfitness/core/widgets/v2/v2_kit.dart';
import 'package:deepfitness/core/models/assigned_plan.dart';
import 'package:deepfitness/core/models/base_fields.dart';
import 'package:deepfitness/core/models/completion_log.dart';
import 'package:deepfitness/core/models/member.dart';
import 'package:deepfitness/core/models/member_stats.dart';
import 'package:deepfitness/core/models/progress_items.dart';
import 'package:deepfitness/core/models/workout_plan.dart';
import 'package:deepfitness/core/services/connectivity_service.dart';
import 'package:deepfitness/features/auth/application/auth_controller.dart';
import 'package:deepfitness/features/progress/application/progress_providers.dart';
import 'package:deepfitness/features/workout_plan/application/active_workout_controller.dart';
import 'package:deepfitness/features/workout_plan/application/assigned_plan_controller.dart';
import 'package:deepfitness/features/workout_plan/data/assigned_plan_repository.dart';
import 'package:deepfitness/features/workout_plan/presentation/active_workout_screen.dart';
import 'package:deepfitness/features/workout_plan/presentation/exercise_v2_screen.dart';
import 'package:deepfitness/features/workout_plan/presentation/plan_complete_screen.dart';
import 'package:deepfitness/features/workout_plan/presentation/plan_v2_screen.dart';
import 'package:deepfitness/features/workout_plan/presentation/skip_reason_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

class _StubAuthController extends AuthController {
  _StubAuthController(this._session);

  final AuthSession _session;

  @override
  Future<AuthSession> build() async => _session;
}

class _StubSelectedPlanId extends SelectedPlanId {
  @override
  String? build() => null;
}

class _RecordingPlanRepo implements AssignedPlanRepository {
  int completeCalls = 0;
  int skipCalls = 0;
  String? lastSkipReason;
  String? lastSkipNote;
  List<LoggedSet> lastLoggedSets = const [];

  @override
  Future<void> recordOutcome({
    required AssignedPlan plan,
    required String memberId,
    required PlanExercise exercise,
    required int setsDone,
    required bool skipped,
    String? skipReason,
    String? skipNote,
    List<LoggedSet> sets = const [],
    DateTime? startedAt,
    String? workoutSessionId,
  }) async {
    if (skipped) {
      skipCalls++;
      lastSkipReason = skipReason;
      lastSkipNote = skipNote;
    } else {
      completeCalls++;
      lastLoggedSets = sets;
    }
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

AssignedPlan _samplePlan({int currentIndex = 0}) {
  return AssignedPlan(
    base: const BaseFields(id: 'plan-1'),
    memberId: 'm1',
    planId: 'tpl-1',
    title: 'Hypertrophy Block',
    weeks: 2,
    assignedByName: 'Coach Vinay',
    currentIndex: currentIndex,
    status: AssignedPlanStatus.active,
    exercises: const [
      PlanExercise(
        exerciseId: 'ex-squat',
        name: 'Barbell Back Squat',
        muscleGroup: 'Legs',
        equipment: 'Barbell',
        difficulty: 'Intermediate',
        week: 1,
        day: 1,
        dayTitle: 'Lower Power',
        sets: 2,
        reps: 10,
        targetWeightKg: 60,
        restSeconds: 45,
        note: 'Keep torso braced out of the hole.',
        instructions: ['Brace core', 'Break parallel'],
        setTargets: [
          SetTarget(reps: 10, weightKg: 60, restSeconds: 45),
          SetTarget(reps: 8, weightKg: 65, toFailure: true, restSeconds: 45),
        ],
      ),
      PlanExercise(
        exerciseId: 'ex-rdl',
        name: 'Romanian Deadlift',
        muscleGroup: 'Legs',
        equipment: 'Barbell',
        week: 1,
        day: 2,
        dayTitle: 'Posterior Chain',
        sets: 3,
        reps: 10,
      ),
      PlanExercise(
        exerciseId: 'ex-row',
        name: 'Cable Row',
        muscleGroup: 'Back',
        equipment: 'Cable',
        week: 2,
        day: 1,
        dayTitle: 'Upper Pull',
        sets: 3,
        reps: 12,
      ),
    ],
  );
}

const _memberSession = AuthSession(
  stage: AuthStage.ready,
  member: Member(
    base: BaseFields(id: 'm1'),
    name: 'Arjun Rao',
    membershipStatus: MembershipStatus.active,
  ),
);

List<dynamic> _baseOverrides({
  required AssignedPlan plan,
  _RecordingPlanRepo? repo,
  bool offline = false,
  CompletionLog? lastLog,
  MemberStats stats = const MemberStats(
    uid: 'm1',
    currentStreak: 6,
    personalBests: {
      'ex-squat': PersonalBestRecord(
        exerciseId: 'ex-squat',
        name: 'Barbell Back Squat',
        weightKg: 70,
        reps: 8,
      ),
    },
  ),
}) {
  return [
    authControllerProvider.overrideWith(
      () => _StubAuthController(_memberSession),
    ),
    selectedPlanIdProvider.overrideWith(_StubSelectedPlanId.new),
    activePlansProvider.overrideWith((ref) => Stream.value([plan])),
    latestPlanProvider.overrideWith((ref) => Stream.value(plan)),
    planLogsProvider('plan-1').overrideWith((ref) => Stream.value(const [])),
    memberStatsProvider.overrideWith((ref) => Stream.value(stats)),
    lastLogForExerciseProvider('ex-squat').overrideWith((ref) async => lastLog),
    exerciseNoteProvider('ex-squat').overrideWith(
      (ref) => Stream.value(
        const ExerciseNote(
          id: 'm1_ex-squat',
          memberId: 'm1',
          exerciseId: 'ex-squat',
          text: 'Pin at slot 11',
        ),
      ),
    ),
    isOfflineProvider.overrideWith((ref) => Stream.value(offline)),
    if (repo != null) assignedPlanRepositoryProvider.overrideWithValue(repo),
  ];
}

void main() {
  testWidgets('PlanV2Screen displays week selector, days, and START DAY CTA', (
    tester,
  ) async {
    final router = GoRouter(
      initialLocation: '/plan',
      routes: [
        GoRoute(path: '/plan', builder: (_, _) => const PlanV2Screen()),
        GoRoute(
          path: '/plan/active',
          builder: (_, _) => const ActiveWorkoutScreen(),
        ),
      ],
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: _baseOverrides(plan: _samplePlan()).cast(),
        child: MaterialApp.router(theme: DfTheme.dark, routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('MY PLAN'), findsOneWidget);
    expect(find.text('HYPERTROPHY BLOCK'), findsOneWidget);
    expect(find.text('Assigned by Coach Vinay'), findsOneWidget);
    expect(find.text('WEEK 1 OF 2'), findsOneWidget);
    expect(find.text('WK 1'), findsOneWidget);
    expect(find.text('WK 2'), findsOneWidget);
    expect(find.text('THIS WEEK'), findsOneWidget);
    expect(find.text('LOWER POWER'), findsOneWidget);
    expect(find.textContaining('Today · '), findsOneWidget);
    expect(find.text('Unlocks after day 1'), findsOneWidget);
    expect(find.text('START DAY 1 · LOWER POWER'), findsOneWidget);

    // Tapping locked Day 2 informs user rather than navigating.
    await tester.ensureVisible(find.text('POSTERIOR CHAIN'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('POSTERIOR CHAIN'));
    await tester.pumpAndSettle();
    expect(find.text('Finish day 1 first to unlock this day.'), findsOneWidget);
  });

  testWidgets(
    'ActiveWorkoutScreen shows offline banner, per-set logging, rest timer, and completion',
    (tester) async {
      final repo = _RecordingPlanRepo();
      final router = GoRouter(
        initialLocation: '/plan/active',
        routes: [
          GoRoute(
            path: '/plan/active',
            builder: (_, _) => const ActiveWorkoutScreen(),
          ),
          GoRoute(
            path: '/plan/complete',
            builder: (_, _) => const PlanCompleteScreen(),
          ),
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: _baseOverrides(
            plan: _samplePlan(),
            repo: repo,
            offline: true,
            lastLog: const CompletionLog(
              base: BaseFields(id: 'log-1'),
              memberId: 'm1',
              assignedPlanId: 'plan-1',
              exerciseName: 'Barbell Back Squat',
              setsDone: 2,
              skipped: false,
              sets: [LoggedSet(reps: 10, weightKg: 60)],
            ),
          ).cast(),
          child: MaterialApp.router(theme: DfTheme.dark, routerConfig: router),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(milliseconds: 100));

      expect(
        find.text(
          'Offline — sets are saved on this phone and sync when you reconnect.',
        ),
        findsOneWidget,
      );
      expect(find.text('NOW LIFTING'), findsOneWidget);
      expect(find.text('BARBELL BACK SQUAT'), findsOneWidget);
      expect(
        find.text('Last time · 1×10 @ 60 kg · PB is 70 kg × 8'),
        findsOneWidget,
      );
      await tester.ensureVisible(find.text('Pin at slot 11'));
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.text('Pin at slot 11'), findsOneWidget);

      // Log first set -> triggers rest timer card.
      await tester.tap(find.textContaining('LOG SET 1'));
      await tester.pump(const Duration(milliseconds: 100));
      final restHint = find.text('Sound and buzz when it hits zero');
      await tester.ensureVisible(restHint);
      await tester.pump(const Duration(milliseconds: 50));
      expect(restHint, findsOneWidget);
      expect(find.textContaining('REST 0'), findsOneWidget);

      // Skip rest timer and log second set -> button switches to FINISH EXERCISE.
      final skipRest = find.descendant(
        of: find.ancestor(of: restHint, matching: find.byType(DfCard)),
        matching: find.text('Skip'),
      );
      await tester.drag(find.byType(Scrollable).first, const Offset(0, 200));
      await tester.pump(const Duration(milliseconds: 50));
      await tester.tap(skipRest);
      await tester.pump(const Duration(milliseconds: 50));
      expect(restHint, findsNothing);
      await tester.tap(find.textContaining('LOG SET 2'));
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.text('FINISH EXERCISE'), findsOneWidget);

      await tester.tap(find.text('FINISH EXERCISE'));
      await tester.pumpAndSettle();

      expect(repo.completeCalls, 1);
      expect(repo.lastLoggedSets.length, 2);
      expect(find.text('SESSION\nCOMPLETE'), findsOneWidget);
    },
  );

  testWidgets(
    'ExerciseV2Screen shows equipment/difficulty tags, targets, and cues',
    (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: _baseOverrides(plan: _samplePlan()).cast(),
          child: MaterialApp(
            theme: DfTheme.dark,
            home: const ExerciseV2Screen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('BARBELL BACK SQUAT'), findsOneWidget);
      expect(find.text('Legs'), findsOneWidget);
      expect(find.text('Barbell'), findsOneWidget);
      expect(find.text('Intermediate'), findsOneWidget);
      expect(find.text("TODAY'S TARGET"), findsOneWidget);
      expect(find.text('8 reps @ 65 kg · To failure'), findsOneWidget);
      expect(find.text('Brace core'), findsOneWidget);
    },
  );

  testWidgets(
    'SkipReasonScreen records chosen reason, trainer note, and navigates',
    (tester) async {
      final repo = _RecordingPlanRepo();
      final router = GoRouter(
        initialLocation: '/plan/skip',
        routes: [
          GoRoute(
            path: '/plan/skip',
            builder: (_, _) => const SkipReasonScreen(),
          ),
          GoRoute(
            path: '/plan/complete',
            builder: (_, _) => const PlanCompleteScreen(),
          ),
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: _baseOverrides(plan: _samplePlan(), repo: repo).cast(),
          child: MaterialApp.router(theme: DfTheme.dark, routerConfig: router),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.text(
          'A skipped exercise still unlocks the next day. '
          'Skipping three in a row tells your trainer to check in.',
        ),
        findsOneWidget,
      );

      await tester.ensureVisible(find.text('Sore or injured'));
      await tester.pump();
      await tester.tap(find.text('Sore or injured'));
      await tester.pump();
      expect(find.byIcon(Icons.radio_button_checked_rounded), findsOneWidget);
      await tester.ensureVisible(find.byType(TextFormField));
      await tester.pump();
      await tester.enterText(find.byType(TextFormField), 'Knee sore');
      await tester.pump();
      await tester.ensureVisible(find.text('CONFIRM SKIP'));
      await tester.pump();
      await tester.tap(find.text('CONFIRM SKIP'));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Could not record skip. Check your connection or membership.',
        ),
        findsNothing,
      );

      expect(repo.skipCalls, 1);
      expect(repo.lastSkipReason, 'Sore or injured');
      expect(repo.lastSkipNote, 'Knee sore');
      expect(find.text('SESSION\nCOMPLETE'), findsOneWidget);
    },
  );

  test('visibleWeeks shows at most four weeks around the current one', () {
    expect(visibleWeeks(1, 2), [1, 2]);
    expect(visibleWeeks(1, 8), [1, 2, 3, 4]);
    expect(visibleWeeks(4, 8), [3, 4, 5, 6]);
    expect(visibleWeeks(8, 8), [5, 6, 7, 8]);
  });

  test('dayRowMeta describes done, current and locked days', () {
    final groups = _samplePlan(currentIndex: 1).dayGroups;
    // Day 1 finished on a Monday (10 Nov 2025, IST).
    expect(
      dayRowMeta(groups[0], completedAt: DateTime.utc(2025, 11, 10, 6)),
      'Completed Monday · 1 exercise',
    );
    expect(dayRowMeta(groups[0]), 'Completed · 1 exercise');
    expect(dayRowMeta(groups[1]), startsWith('Today · 1 exercise'));
    // Week 2 day 1 waits on the last day of week 1.
    expect(
      dayRowMeta(groups[2], previous: groups[1]),
      'Unlocks after week 1 day 2',
    );
  });

  test('exerciseSubtitle gives the day and the place in it', () {
    const all = [
      PlanExercise(exerciseId: 'a', name: 'A', day: 1, dayTitle: 'Push'),
      PlanExercise(exerciseId: 'b', name: 'B', day: 2, dayTitle: 'Legs & core'),
      PlanExercise(exerciseId: 'c', name: 'C', day: 2, dayTitle: 'Legs & core'),
      PlanExercise(exerciseId: 'd', name: 'D', day: 2, dayTitle: 'Legs & core'),
      PlanExercise(exerciseId: 'e', name: 'E', week: 2, day: 2),
    ];
    expect(exerciseSubtitle(all, 2, 'Block'), 'Day 2 · Legs & core · 2 of 3');
    expect(exerciseSubtitle(all, 0, 'Block'), 'Day 1 · Push · 1 of 1');
    // Week 2's day 2 is its own day, and falls back to the plan title.
    expect(exerciseSubtitle(all, 4, 'Block'), 'Day 2 · Block · 1 of 1');
  });
}

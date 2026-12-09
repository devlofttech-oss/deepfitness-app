import 'package:deepfitness/app/theme.dart';
import 'package:deepfitness/core/models/base_fields.dart';
import 'package:deepfitness/core/models/completion_log.dart';
import 'package:deepfitness/features/workout_report/domain/report_range.dart';
import 'package:deepfitness/features/workout_report/domain/workout_report.dart';
import 'package:deepfitness/features/workout_report/presentation/report_controller.dart';
import 'package:deepfitness/features/workout_report/presentation/report_screen.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// Records which range the report was asked for, so the test can show
/// that tapping a chip re-runs the query rather than only restyling.
late List<ReportRangeKind> requested;

Future<void> pumpReports(WidgetTester tester) async {
  requested = [];

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        workoutReportProvider.overrideWith((ref) async {
          final range = ref.watch(reportRangeProvider);
          requested.add(range.kind);
          return WorkoutReport.from(range: range, logs: const []);
        }),
      ],
      child: MaterialApp(theme: AppTheme.dark, home: const ReportScreen()),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('opens on the week and asks for it once', (tester) async {
    await pumpReports(tester);

    expect(find.text('WEEK'), findsOneWidget);
    expect(find.text('MONTH'), findsOneWidget);
    expect(find.text('CUSTOM'), findsOneWidget);
    expect(requested, [ReportRangeKind.week]);
  });

  testWidgets('tapping Month re-runs the query for the month', (tester) async {
    await pumpReports(tester);

    await tester.tap(find.text('MONTH'));
    await tester.pumpAndSettle();

    expect(requested, [ReportRangeKind.week, ReportRangeKind.month]);
  });

  testWidgets('an empty period says so rather than drawing a blank chart', (
    tester,
  ) async {
    await pumpReports(tester);

    expect(
      find.textContaining('NOTHING LOGGED IN THIS PERIOD'),
      findsOneWidget,
    );
  });

  testWidgets('the share action is hidden while there is nothing to share', (
    tester,
  ) async {
    await pumpReports(tester);

    expect(find.byIcon(Icons.ios_share), findsNothing);
  });

  testWidgets('a period with logs shows the tiles and the share action', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          workoutReportProvider.overrideWith(
            (ref) async => WorkoutReport(
              range: ReportRange.week(DateTime(2026, 11, 11)),
              completed: 3,
              skipped: 1,
              totalSets: 9,
              currentStreak: 2,
              longestStreak: 4,
              daily: const [],
            ),
          ),
        ],
        child: MaterialApp(theme: AppTheme.dark, home: const ReportScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('75%', findRichText: true), findsOneWidget);
    expect(find.text('3 completed · 1 skipped'), findsOneWidget);
    expect(find.text('0/7 days', findRichText: true), findsOneWidget);
    expect(find.text('9'), findsOneWidget);
    expect(find.text('SKIPS'), findsOneWidget);
    expect(find.byIcon(Icons.ios_share), findsOneWidget);
  });

  testWidgets('shows per-plan rates, volume and skips grouped by reason', (
    tester,
  ) async {
    final today = DateTime(2026, 11, 11, 10);
    CompletionLog entry({
      required String plan,
      required String title,
      bool skipped = false,
      String? reason,
      int? reps = 8,
    }) => CompletionLog(
      base: const BaseFields(id: 'log'),
      memberId: 'member-1',
      assignedPlanId: plan,
      planTitle: title,
      exerciseName: 'Squat',
      setsDone: skipped ? 0 : 3,
      repsDone: skipped ? 0 : reps,
      skipped: skipped,
      skipReason: reason,
      completedAt: today,
    );

    final built = WorkoutReport.from(
      range: ReportRange.week(today),
      today: today,
      logs: [
        entry(plan: 'a', title: 'Push day'),
        entry(plan: 'a', title: 'Push day', reps: null),
        entry(
          plan: 'b',
          title: 'Leg day',
          skipped: true,
          reason: 'Equipment was busy',
        ),
      ],
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [workoutReportProvider.overrideWith((ref) async => built)],
        child: MaterialApp(theme: AppTheme.dark, home: const ReportScreen()),
      ),
    );
    await tester.pumpAndSettle();

    Future<void> see(Finder finder) async {
      await tester.scrollUntilVisible(finder, 200);
      expect(finder, findsOneWidget);
    }

    // No weights were logged, so the chart counts sets: 3 + 3.
    await see(find.text('SETS COMPLETED'));
    await see(find.text('6 total'));
    await see(find.textContaining('no rep count'));
    await see(find.text('Push day'));
    await see(find.text('2 of 2 completed'));
    await see(find.text('Leg day'));
    await see(find.text('Equipment was busy'));
    expect(find.byIcon(Icons.ios_share), findsOneWidget);
  });

  testWidgets('a capped query says the earlier days were left out', (
    tester,
  ) async {
    final today = DateTime(2026, 11, 11, 10);
    final built = WorkoutReport.from(
      range: ReportRange.month(today),
      today: today,
      truncated: true,
      logs: [
        CompletionLog(
          base: const BaseFields(id: 'log'),
          memberId: 'member-1',
          assignedPlanId: 'a',
          exerciseName: 'Squat',
          setsDone: 3,
          repsDone: 8,
          skipped: false,
          completedAt: today,
        ),
      ],
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [workoutReportProvider.overrideWith((ref) async => built)],
        child: MaterialApp(theme: AppTheme.dark, home: const ReportScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.textContaining('Earlier days in this range were left out'),
      findsOneWidget,
    );
    expect(find.textContaining('first 2000'), findsNothing);
  });

  testWidgets('logged weights chart as volume lifted in kilograms', (
    tester,
  ) async {
    final range = ReportRange.week(DateTime(2026, 12, 7));
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          workoutReportProvider.overrideWith(
            (ref) async => WorkoutReport(
              range: range,
              completed: 2,
              skipped: 0,
              totalSets: 6,
              currentStreak: 1,
              longestStreak: 1,
              volumeKg: 9420,
              daily: [
                for (var i = 0; i < 7; i++)
                  DailyActivity(
                    day: range.start.add(Duration(days: i)),
                    completed: i == 6 ? 2 : 0,
                    skipped: 0,
                    sets: i == 6 ? 6 : 0,
                    volumeKg: i == 6 ? 9420 : 0,
                  ),
              ],
            ),
          ),
        ],
        child: MaterialApp(theme: AppTheme.dark, home: const ReportScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('VOLUME LIFTED'), findsOneWidget);
    expect(find.text('9,420 kg total'), findsOneWidget);
    expect(find.text('1/7 days', findRichText: true), findsOneWidget);
  });
}

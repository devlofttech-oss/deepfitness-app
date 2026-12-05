import 'package:deepfitness/admin/data/admin_repository.dart';
import 'package:deepfitness/admin/presentation/admin_announcements_screen.dart';
import 'package:deepfitness/admin/presentation/changed_by.dart';
import 'package:deepfitness/core/models/base_fields.dart';
import 'package:deepfitness/core/models/class_session.dart';
import 'package:deepfitness/core/models/completion_log.dart';
import 'package:deepfitness/features/workout_plan/presentation/skip_reason_sheet.dart';
import 'package:deepfitness/features/workout_report/domain/report_range.dart';
import 'package:deepfitness/features/workout_report/domain/workout_report.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

final _today = DateTime(2026, 11, 11);

CompletionLog _log({bool skipped = false, int? planSize}) => CompletionLog(
  base: const BaseFields(id: 'log'),
  memberId: 'member-1',
  assignedPlanId: 'plan-1',
  planTitle: 'Push day',
  exerciseName: 'Squat',
  setsDone: skipped ? 0 : 3,
  repsDone: skipped ? 0 : 10,
  skipped: skipped,
  skipReason: skipped ? 'Injury' : null,
  planSize: planSize,
  completedAt: _today.add(const Duration(hours: 10)),
);

PlanCompletion _plan(List<CompletionLog> logs) => WorkoutReport.from(
  range: ReportRange.week(_today),
  logs: logs,
  today: _today,
).perPlan.single;

void main() {
  group('per-plan completion rate', () {
    test('is completed items over the items in the assignment', () {
      final plan = _plan([
        _log(planSize: 4),
        _log(planSize: 4),
        _log(skipped: true, planSize: 4),
      ]);
      expect(plan.total, 4);
      expect(plan.rate, 0.5);
    });

    test('falls back to completed over logged for older logs', () {
      final plan = _plan([_log(), _log(), _log(skipped: true)]);
      expect(plan.total, isNull);
      expect(plan.rate, closeTo(2 / 3, 1e-9));
    });

    test('uses the largest size seen and never exceeds 100%', () {
      final plan = _plan([_log(planSize: 1), _log(planSize: 2), _log()]);
      expect(plan.total, 2);
      expect(plan.rate, 1);
    });
  });

  test('a session without a reminder setting reminds two hours ahead', () {
    expect(kDefaultClassReminderMinutes, 120);
  });

  group('skip reason sheet', () {
    Future<SkipChoice?> open(WidgetTester tester, {String? note}) async {
      SkipChoice? result;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () async =>
                  result = await showSkipReasonSheet(context),
              child: const Text('open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      for (final reason in kSkipReasons) {
        expect(find.text(reason), findsOneWidget);
      }
      await tester.tap(find.text('Equipment unavailable'));
      await tester.pump();
      if (note != null) {
        await tester.enterText(find.byType(TextField), note);
      }
      await tester.ensureVisible(find.text('SKIP AND MOVE ON'));
      await tester.tap(find.text('SKIP AND MOVE ON'));
      await tester.pumpAndSettle();
      return result;
    }

    test('offers the specification list', () {
      expect(kSkipReasons, ['Injury', 'Equipment unavailable', 'Other']);
    });

    testWidgets('returns the reason with an optional note', (tester) async {
      final choice = await open(tester, note: '  Rack taken  ');
      expect(choice?.reason, 'Equipment unavailable');
      expect(choice?.note, 'Rack taken');
    });

    testWidgets('an empty note is left out', (tester) async {
      final choice = await open(tester);
      expect(choice?.reason, 'Equipment unavailable');
      expect(choice?.note, isNull);
    });
  });

  group('sent notice log', () {
    test('a segment send shows who, when and how many it reached', () {
      final notice = SentNotice.fromMap('n1', {
        'title': 'Closed Monday',
        'body': 'Gym closed',
        'audience': 'active',
        'sentBy': 'Asha',
        'deliveryStats': {'recipients': 12, 'delivered': 15},
      });
      expect(notice.recipients, 12);
      expect(
        sentSummary(notice),
        'Active members · by Asha · 12 members, 15 devices',
      );
    });

    test('an all-members send reports the topic', () {
      final ok = SentNotice.fromMap('n2', {
        'audience': 'all',
        'deliveryStats': {'topicSent': true},
      });
      final failed = SentNotice.fromMap('n3', {
        'audience': 'all',
        'deliveryStats': {'topicSent': false},
      });
      expect(sentSummary(ok), 'Everyone · all devices');
      expect(sentSummary(failed), 'Everyone · topic send failed');
    });
  });

  test('the last editor wins over the creator, and old records show none', () {
    expect(
      lastChangedUid(const BaseFields(id: 'x', createdBy: 'a', updatedBy: 'b')),
      'b',
    );
    expect(lastChangedUid(const BaseFields(id: 'x', createdBy: 'a')), 'a');
    expect(lastChangedUid(const BaseFields(id: 'x')), isNull);
  });
}

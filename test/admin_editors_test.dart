// Regression tests for the dashboard editors: opening a record and saving
// it must keep every field the app reads, including the v2 fields the
// editors used to drop (plan days and targets, class category and level,
// event venue detail, map link, capacity and audience).

import 'package:deepfitness/admin/application/admin_controllers.dart';
import 'package:deepfitness/admin/presentation/admin_events_screen.dart';
import 'package:deepfitness/admin/presentation/admin_plans_screen.dart';
import 'package:deepfitness/admin/presentation/group_class_dialog.dart';
import 'package:deepfitness/app/theme.dart';
import 'package:deepfitness/core/models/base_fields.dart';
import 'package:deepfitness/core/models/event.dart';
import 'package:deepfitness/core/models/exercise.dart';
import 'package:deepfitness/core/models/group_class.dart';
import 'package:deepfitness/core/models/member.dart';
import 'package:deepfitness/core/models/workout_plan.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Opens [dialog] from a button and returns what it pops.
Future<T? Function()> openDialog<T>(
  WidgetTester tester,
  Widget dialog, {
  List<Override> overrides = const [],
}) async {
  // The plan builder is laid out for a desk.
  tester.view.physicalSize = const Size(1600, 1000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  T? result;
  await tester.pumpWidget(
    ProviderScope(
      overrides: overrides,
      child: MaterialApp(
        theme: AppTheme.dark,
        home: Scaffold(
          body: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () async {
                result = await showDialog<T>(
                  context: context,
                  builder: (_) => dialog,
                );
              },
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('Open'));
  await tester.pumpAndSettle();
  return () => result;
}

class _StubMembers extends AdminMembersList {
  _StubMembers(this._items);
  final List<Member> _items;
  @override
  Future<List<Member>> build() async => _items;
}

Member _person(String id, String name, {UserRole role = UserRole.member}) =>
    Member(
      base: BaseFields(id: id),
      name: name,
      membershipStatus: MembershipStatus.active,
      role: role,
    );

const _library = [
  Exercise(
    base: BaseFields(id: 'press'),
    name: 'Press',
  ),
  Exercise(
    base: BaseFields(id: 'squat'),
    name: 'Squat',
  ),
];

WorkoutPlan _twoDayPlan() => WorkoutPlan(
  base: const BaseFields(id: 'plan-1'),
  title: 'Hypertrophy block',
  description: 'Kept as is',
  items: const [
    PlanItem(
      exerciseId: 'press',
      sets: 2,
      reps: 12,
      note: 'Brace',
      day: 1,
      dayTitle: 'Push',
      targetWeightKg: 10,
      restSeconds: 90,
      setTargets: [
        SetTarget(reps: 12, weightKg: 10, restSeconds: 75),
        SetTarget(reps: 10, weightKg: 12, toFailure: true),
      ],
    ),
    PlanItem(
      exerciseId: 'squat',
      sets: 4,
      reps: 8,
      day: 2,
      dayTitle: 'Legs',
      targetWeightKg: 62.5,
      restSeconds: 120,
    ),
  ],
);

void main() {
  group('PlanBuilderDialog', () {
    testWidgets('saving an untouched plan keeps every field', (tester) async {
      final saved = await openDialog<WorkoutPlan>(
        tester,
        PlanBuilderDialog(existing: _twoDayPlan(), library: _library),
      );
      expect(find.text('WEEK 1 · DAY 1'), findsOneWidget);
      expect(find.text('WEEK 1 · DAY 2'), findsOneWidget);

      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      final plan = saved()!;
      expect(plan.title, 'Hypertrophy block');
      expect(plan.description, 'Kept as is');
      expect(plan.weeks, 1);
      final [press, squat] = plan.items;
      expect(
        (press.exerciseId, press.week, press.day, press.dayTitle),
        ('press', 1, 1, 'Push'),
      );
      expect((press.sets, press.reps, press.note), (2, 12, 'Brace'));
      expect((press.targetWeightKg, press.restSeconds), (10.0, 90));
      expect(press.setTargets.length, 2);
      expect(press.setTargets.first.restSeconds, 75);
      expect(press.setTargets.last.toFailure, isTrue);
      expect(
        (squat.exerciseId, squat.day, squat.dayTitle, squat.sets, squat.reps),
        ('squat', 2, 'Legs', 4, 8),
      );
      expect((squat.targetWeightKg, squat.restSeconds), (62.5, 120));
      expect(tester.takeException(), isNull);
    });

    testWidgets('copying a week doubles the block, day titles included', (
      tester,
    ) async {
      final saved = await openDialog<WorkoutPlan>(
        tester,
        PlanBuilderDialog(existing: _twoDayPlan(), library: _library),
      );

      await tester.tap(find.text('Copy week 1 to week 2'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      final plan = saved()!;
      expect(plan.weeks, 2);
      expect(
        [for (final i in plan.items) (i.exerciseId, i.week, i.day, i.dayTitle)],
        [
          ('press', 1, 1, 'Push'),
          ('squat', 1, 2, 'Legs'),
          ('press', 2, 1, 'Push'),
          ('squat', 2, 2, 'Legs'),
        ],
      );
      expect(plan.items[2].setTargets.length, 2);
    });

    testWidgets('one exercise can be used on more than one day', (
      tester,
    ) async {
      final saved = await openDialog<WorkoutPlan>(
        tester,
        PlanBuilderDialog(existing: _twoDayPlan(), library: _library),
      );

      // The Add target starts on the last day used (week 1, day 2).
      await tester.tap(find.byTooltip('Add to week 1, day 2').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(
        [for (final i in saved()!.items) (i.exerciseId, i.day)],
        [('press', 1), ('squat', 2), ('press', 2)],
      );
    });
  });

  group('EventDialog', () {
    final event = Event(
      base: const BaseFields(id: 'e1'),
      title: 'Kettlebell Throwdown',
      startsAt: DateTime.now().add(const Duration(days: 14)),
      venue: 'Deep Fitness Mysore',
      venueDetail: 'Main floor · Saraswathipuram',
      mapsUrl: 'https://maps.app.goo.gl/abc',
      audienceNote: 'Open to all levels',
      capacity: 30,
      rsvpCount: 18,
    );

    testWidgets('saving an untouched event keeps the venue and capacity', (
      tester,
    ) async {
      final saved = await openDialog<Event>(
        tester,
        EventDialog(existing: event),
      );
      expect(find.text('18 going'), findsOneWidget);

      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      final result = saved()!;
      expect(result.venueDetail, 'Main floor · Saraswathipuram');
      expect(result.mapsUrl, 'https://maps.app.goo.gl/abc');
      expect(result.audienceNote, 'Open to all levels');
      expect(result.capacity, 30);
    });

    testWidgets('a map link that is not a web address is refused', (
      tester,
    ) async {
      final saved = await openDialog<Event>(
        tester,
        EventDialog(existing: event),
      );

      await tester.enterText(
        find.widgetWithText(TextField, 'Map link (optional)'),
        'maps.google.com',
      );
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(
        find.text('The map link must start with https://.'),
        findsOneWidget,
      );
      expect(saved(), isNull);
    });

    testWidgets('a blank capacity means no limit', (tester) async {
      final saved = await openDialog<Event>(
        tester,
        EventDialog(existing: event),
      );

      await tester.enterText(find.widgetWithText(TextField, 'Capacity'), '');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(saved()!.capacity, isNull);
    });
  });

  testWidgets('GroupClassDialog keeps category and level on save', (
    tester,
  ) async {
    final saved = await openDialog<GroupClass>(
      tester,
      const GroupClassDialog(
        existing: GroupClass(
          base: BaseFields(id: 'c1'),
          title: 'Cattle Bell',
          videoId: 'abc',
          category: 'Kettlebell flow',
          level: 'Beginner friendly',
        ),
        knownCategories: ['Kettlebell flow', 'Mobility'],
      ),
    );

    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(saved()!.category, 'Kettlebell flow');
    expect(saved()!.level, 'Beginner friendly');
  });

  group('PickMembersDialog', () {
    final staff = [
      _person('admin-1', 'Asha (front desk)', role: UserRole.admin),
      _person('coach-1', 'Coach Vinay', role: UserRole.trainer),
    ];
    List<Override> overrides() => [
      adminMembersProvider.overrideWith(
        () => _StubMembers([_person('m1', 'Arjun Rao')]),
      ),
      adminStaffProvider.overrideWith((ref) async => staff),
      adminAuthorIdProvider.overrideWithValue('admin-1'),
    ];

    testWidgets('defaults the coach to whoever is signed in', (tester) async {
      final picked = await openDialog<AssignChoice>(
        tester,
        const PickMembersDialog(),
        overrides: overrides(),
      );
      await tester.tap(find.text('Arjun Rao'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Assign'));
      await tester.pumpAndSettle();

      expect(picked()!.memberIds, ['m1']);
      expect(picked()!.coachName, 'Asha (front desk)');
    });

    testWidgets('assigns under the coach picked', (tester) async {
      final picked = await openDialog<AssignChoice>(
        tester,
        const PickMembersDialog(),
        overrides: overrides(),
      );
      await tester.tap(find.text('Asha (front desk)'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Coach Vinay').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Arjun Rao'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Assign'));
      await tester.pumpAndSettle();

      expect(picked()!.coachName, 'Coach Vinay');
      expect(tester.takeException(), isNull);
    });
  });
}

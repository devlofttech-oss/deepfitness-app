import 'package:deepfitness/app/v2_theme.dart';
import 'package:deepfitness/core/models/announcement.dart';
import 'package:deepfitness/core/models/app_notification.dart';
import 'package:deepfitness/core/models/assigned_plan.dart';
import 'package:deepfitness/core/models/base_fields.dart';
import 'package:deepfitness/core/models/booking.dart';
import 'package:deepfitness/core/models/class_session.dart';
import 'package:deepfitness/core/models/event.dart';
import 'package:deepfitness/core/models/member.dart';
import 'package:deepfitness/core/models/member_stats.dart';
import 'package:deepfitness/core/utils/ist_time.dart';
import 'package:deepfitness/features/auth/application/auth_controller.dart';
import 'package:deepfitness/features/events/presentation/events_controller.dart';
import 'package:deepfitness/features/group_classes/presentation/classes_controller.dart';
import 'package:deepfitness/features/home/presentation/home_screen.dart';
import 'package:deepfitness/features/info/application/info_providers.dart';
import 'package:deepfitness/features/notifications/data/announcement_repository.dart';
import 'package:deepfitness/features/notifications/presentation/announcements_controller.dart';
import 'package:deepfitness/features/notifications/presentation/announcements_screen.dart';
import 'package:deepfitness/features/profile/presentation/membership_card_screen.dart';
import 'package:deepfitness/features/progress/application/progress_providers.dart';
import 'package:deepfitness/features/workout_plan/application/assigned_plan_controller.dart';
import 'package:deepfitness/features/workout_report/domain/report_range.dart';
import 'package:deepfitness/features/workout_report/domain/workout_report.dart';
import 'package:deepfitness/features/workout_report/presentation/report_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _StubAuthController extends AuthController {
  _StubAuthController(this._session);

  final AuthSession _session;

  @override
  Future<AuthSession> build() async => _session;
}

class _StubAnnouncements extends AnnouncementsController {
  @override
  Future<List<Announcement>> build() async => const [];
}

class _StubEvents extends UpcomingEventsController {
  _StubEvents(this._events);

  final List<Event> _events;

  @override
  Future<List<Event>> build() async => _events;
}

class _RecordingNotificationRepo implements AnnouncementRepository {
  final List<String> markedIds = [];

  @override
  Future<void> markRead(String notificationId) async {
    markedIds.add(notificationId);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets(
    'HomeScreen displays live member metrics, plan, classes, and events',
    (tester) async {
      final now = DateTime.now();
      final todaySession = ClassSession(
        base: const BaseFields(id: 'sess-1'),
        classId: 'c1',
        classTitle: 'Kettlebell flow',
        instructor: 'Coach Vinay',
        startsAt: fromIstWallClock(
          toIst(now).year,
          toIst(now).month,
          toIst(now).day,
          18,
          30,
        ),
        capacity: 10,
        bookedCount: 6,
      );
      final event = Event(
        base: const BaseFields(id: 'evt-1'),
        title: 'Kettlebell Throwdown',
        startsAt: now.add(const Duration(days: 5)),
        rsvpCount: 18,
      );
      const plan = AssignedPlan(
        base: BaseFields(id: 'plan-1'),
        memberId: 'm1',
        planId: 'tpl-1',
        title: 'Hypertrophy Block',
        weeks: 8,
        assignedByName: 'Coach Vinay',
        exercises: [
          PlanExercise(
            exerciseId: 'ex-1',
            name: 'Mace 360 Swing',
            day: 3,
            dayTitle: 'Legs & Core',
            week: 4,
          ),
        ],
        currentIndex: 0,
        status: AssignedPlanStatus.active,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authControllerProvider.overrideWith(
              () => _StubAuthController(
                const AuthSession(
                  stage: AuthStage.ready,
                  member: Member(
                    base: BaseFields(id: 'm1'),
                    name: 'Arjun Rao',
                    membershipStatus: MembershipStatus.active,
                    heightCm: 172,
                    currentWeight: 69.2,
                    goal: MemberGoal.buildMuscle,
                  ),
                ),
              ),
            ),
            activePlansProvider.overrideWith((ref) => Stream.value([plan])),
            latestPlanProvider.overrideWith((ref) => Stream.value(plan)),
            myNotificationsProvider.overrideWith(
              (ref) => Stream.value(const []),
            ),
            memberStatsProvider.overrideWith(
              (ref) =>
                  Stream.value(const MemberStats(uid: 'm1', currentStreak: 12)),
            ),
            workoutReportProvider.overrideWith(
              (ref) async => WorkoutReport.from(
                range: ReportRange.week(now),
                logs: const [],
              ),
            ),
            upcomingSessionsProvider.overrideWith(
              (ref) => Stream.value([todaySession]),
            ),
            myBookingsProvider.overrideWith(
              (ref) => Stream.value(const <String, Booking>{}),
            ),
            upcomingEventsProvider.overrideWith(() => _StubEvents([event])),
            myRsvpsProvider.overrideWith((ref) => Stream.value({'evt-1'})),
            homeBannerProvider.overrideWith(
              (ref) => Stream<String?>.value(null),
            ),
          ],
          child: MaterialApp(theme: DfTheme.dark, home: const HomeScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('ARJUN'), findsOneWidget);
      expect(find.text('DAY 3 · LEGS & CORE'), findsOneWidget);
      expect(find.text('23.4'), findsNothing);
      expect(find.text('69.2'), findsNothing);
      expect(find.text('THIS WEEK'), findsNothing);
      expect(find.text('KETTLEBELL FLOW'), findsOneWidget);
      expect(find.text('4 LEFT'), findsOneWidget);
      expect(find.text('KETTLEBELL THROWDOWN'), findsOneWidget);
      expect(find.text('GOING'), findsOneWidget);
      expect(find.textContaining('18 going'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'NotificationsScreen switches ALL/UNREAD tabs and marks row read on tap',
    (tester) async {
      final repo = _RecordingNotificationRepo();
      final unreadItem = AppNotification(
        base: const BaseFields(id: 'n1'),
        memberId: 'm1',
        title: 'Badge unlocked',
        body: 'Iron Week',
        type: 'badge_unlocked',
        route: '/notices',
      );
      final readItem = AppNotification(
        base: const BaseFields(id: 'n2'),
        memberId: 'm1',
        title: 'Old reminder',
        body: 'Stretch today',
        type: 'class_reminder',
        route: '/notices',
        readAt: DateTime(2026, 12, 1),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            announcementRepositoryProvider.overrideWithValue(repo),
            myNotificationsProvider.overrideWith(
              (ref) => Stream.value([unreadItem, readItem]),
            ),
            unreadNotificationsStreamProvider.overrideWith(
              (ref) => Stream.value([unreadItem]),
            ),
            announcementsProvider.overrideWith(_StubAnnouncements.new),
          ],
          child: MaterialApp(
            theme: DfTheme.dark,
            home: const AnnouncementsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('1 unread'), findsOneWidget);
      expect(find.text('Badge unlocked'), findsOneWidget);
      expect(find.text('Old reminder'), findsOneWidget);

      await tester.tap(find.text('UNREAD'));
      await tester.pumpAndSettle();
      expect(find.text('Badge unlocked'), findsOneWidget);
      expect(find.text('Old reminder'), findsNothing);

      await tester.tap(find.text('Badge unlocked'));
      await tester.pump();
      expect(repo.markedIds, ['n1']);
    },
  );

  testWidgets(
    'MembershipCardScreen shows Member ID, Plan label, and omits wallet button',
    (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authControllerProvider.overrideWith(
              () => _StubAuthController(
                AuthSession(
                  stage: AuthStage.ready,
                  member: Member(
                    base: const BaseFields(id: 'm1'),
                    name: 'Arjun Rao',
                    membershipStatus: MembershipStatus.active,
                    memberNumber: 1042,
                    planLabel: 'Annual',
                    joinedAt: DateTime.utc(2024, 3, 1),
                    expiryDate: DateTime.now().add(const Duration(days: 84)),
                  ),
                ),
              ),
            ),
          ],
          child: MaterialApp(
            theme: DfTheme.dark,
            home: const MembershipCardScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('ARJUN RAO'), findsOneWidget);
      expect(find.text('Member ID 1042'), findsOneWidget);
      expect(find.text('ANNUAL'), findsOneWidget);
      expect(find.text('ADD TO PHONE WALLET'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
}

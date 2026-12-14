import 'package:deepfitness/app/v2_theme.dart';
import 'package:deepfitness/core/models/base_fields.dart';
import 'package:deepfitness/core/models/booking.dart';
import 'package:deepfitness/core/models/class_session.dart';
import 'package:deepfitness/core/models/event.dart';
import 'package:deepfitness/core/models/group_class.dart';
import 'package:deepfitness/core/models/member.dart';
import 'package:deepfitness/features/auth/application/auth_controller.dart';
import 'package:deepfitness/features/events/data/event_repository.dart';
import 'package:deepfitness/features/events/presentation/event_detail_screen.dart';
import 'package:deepfitness/features/events/presentation/events_controller.dart';
import 'package:deepfitness/features/events/presentation/events_screen.dart';
import 'package:deepfitness/features/group_classes/data/booking_repository.dart';
import 'package:deepfitness/features/group_classes/data/group_class_repository.dart';
import 'package:deepfitness/features/group_classes/domain/booking_decision.dart';
import 'package:deepfitness/features/group_classes/presentation/classes_controller.dart';
import 'package:deepfitness/features/group_classes/presentation/classes_screen.dart';
import 'package:deepfitness/features/group_classes/presentation/my_bookings_screen.dart';
import 'package:deepfitness/features/group_classes/presentation/video_player_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _StubAuthController extends AuthController {
  _StubAuthController(this._session);

  final AuthSession _session;

  @override
  Future<AuthSession> build() async => _session;
}

class _StubEvents extends UpcomingEventsController {
  _StubEvents(this._events);

  final List<Event> _events;

  @override
  Future<List<Event>> build() async => _events;
}

class _RecordingBookingRepo implements BookingRepository {
  String? bookedSessionId;
  String? cancelledSessionId;

  @override
  Future<BookingDecision> book({
    required String sessionId,
    required String memberId,
  }) async {
    bookedSessionId = sessionId;
    return const BookingDecision(
      status: BookingStatus.booked,
      position: 0,
      bookedDelta: 1,
      waitlistDelta: 0,
    );
  }

  @override
  Future<void> cancel({
    required String sessionId,
    required String memberId,
  }) async {
    cancelledSessionId = sessionId;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _RecordingGroupClassRepo implements GroupClassRepository {
  bool? lastSaved;
  double? lastFraction;
  String? reportedClassId;

  @override
  Future<void> toggleSavedVideo({
    required String memberId,
    required String classId,
    required bool save,
  }) async {
    lastSaved = save;
  }

  @override
  Future<void> saveVideoProgress({
    required String memberId,
    required String classId,
    required double fraction,
    int positionSeconds = 0,
    int durationSeconds = 0,
  }) async {
    lastFraction = fraction;
  }

  @override
  Future<bool> reportBrokenVideo({
    required GroupClass groupClass,
    required String memberId,
  }) async {
    reportedClassId = groupClass.id;
    return true;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _RecordingEventRepo implements EventRepository {
  String? rsvpedEventId;
  String? cancelledEventId;

  @override
  Future<void> rsvp({required String eventId, required String memberId}) async {
    rsvpedEventId = eventId;
  }

  @override
  Future<void> cancelRsvp({
    required String eventId,
    required String memberId,
  }) async {
    cancelledEventId = eventId;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

const _session = AuthSession(
  stage: AuthStage.ready,
  member: Member(
    base: BaseFields(id: 'm1'),
    name: 'Arjun Rao',
    membershipStatus: MembershipStatus.active,
  ),
);

void main() {
  testWidgets(
    'ClassesScreen switches between On Demand and Live Schedule booking',
    (tester) async {
      final bookingRepo = _RecordingBookingRepo();
      final now = DateTime.now();
      final gc = const GroupClass(
        base: BaseFields(id: 'c1'),
        title: 'Gadha Fundamentals',
        instructor: 'Coach Vinay',
        category: 'Mace basics',
        level: 'Beginner friendly',
        durationMins: 18,
        videoId: 'abc123xyz00',
        videoProvider: VideoProvider.youtube,
      );
      final upcoming = ClassSession(
        base: const BaseFields(id: 's1'),
        classId: 'c1',
        classTitle: 'Kettlebell flow',
        instructor: 'Coach Asha',
        category: 'Conditioning',
        durationMins: 45,
        capacity: 12,
        bookedCount: 7,
        startsAt: now.add(const Duration(hours: 6)),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authControllerProvider.overrideWith(
              () => _StubAuthController(_session),
            ),
            watchClassesProvider.overrideWith((ref) => Stream.value([gc])),
            upcomingSessionsProvider.overrideWith(
              (ref) => Stream.value([upcoming]),
            ),
            myBookingsProvider.overrideWith((ref) => Stream.value(const {})),
            savedVideoIdsProvider.overrideWith((ref) => Stream.value({'c1'})),
            videoProgressMapProvider.overrideWith(
              (ref) => Stream.value({
                'c1': const VideoProgress(
                  id: 'm1_c1',
                  memberId: 'm1',
                  classId: 'c1',
                  fraction: 0.4,
                ),
              }),
            ),
            bookingRepositoryProvider.overrideWithValue(bookingRepo),
          ],
          child: MaterialApp(theme: DfTheme.dark, home: const ClassesScreen()),
        ),
      );
      await tester.pumpAndSettle();

      // Upcoming classes opens first, and tapping RSVP books when inside [24h, 15m].
      expect(find.text('UPCOMING CLASSES'), findsOneWidget);
      expect(find.text('KETTLEBELL FLOW'), findsOneWidget);
      expect(
        find.text('Conditioning · Coach Asha · 5 places left'),
        findsOneWidget,
      );
      expect(find.text('My bookings'), findsOneWidget);
      await tester.tap(find.text('RSVP'));
      await tester.pumpAndSettle();
      expect(bookingRepo.bookedSessionId, 's1');

      await tester.tap(find.text('ON DEMAND'));
      await tester.pumpAndSettle();

      // Published with no date, so it is featured rather than called new.
      expect(find.text('FEATURED'), findsOneWidget);
      expect(find.text('NEW THIS WEEK'), findsNothing);
      expect(find.text('GADHA FUNDAMENTALS'), findsNWidgets(2));
      expect(find.text('Coach Vinay · mace basics'), findsOneWidget);
      expect(find.byIcon(Icons.bookmark_rounded), findsOneWidget);
    },
  );

  testWidgets(
    'VideoPlayerScreen supports Save, Watch Progress, and Report broken link',
    (tester) async {
      final classRepo = _RecordingGroupClassRepo();
      const gc = GroupClass(
        base: BaseFields(id: 'c1'),
        title: 'Gadha Fundamentals',
        instructor: 'Coach Vinay',
        level: 'Beginner friendly',
        category: 'Mace',
        durationMins: 18,
        description: 'Break down the 360 swing.',
        videoId: 'abc123xyz00',
        videoProvider: VideoProvider.youtube,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authControllerProvider.overrideWith(
              () => _StubAuthController(_session),
            ),
            groupClassProvider('c1').overrideWith((ref) async => gc),
            watchClassesProvider.overrideWith((ref) => Stream.value([gc])),
            savedVideoIdsProvider.overrideWith(
              (ref) => Stream.value(const <String>{}),
            ),
            videoProgressMapProvider.overrideWith(
              (ref) => Stream.value(const <String, VideoProgress>{}),
            ),
            groupClassRepositoryProvider.overrideWithValue(classRepo),
          ],
          child: MaterialApp(
            theme: DfTheme.dark,
            home: const VideoPlayerScreen(classId: 'c1'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(classRepo.lastSaved, isTrue);

      await tester.ensureVisible(find.text('Mark watched'));
      await tester.tap(find.text('Mark watched'));
      await tester.pumpAndSettle();
      expect(classRepo.lastFraction, 1.0);

      expect(
        find.text('Coach Vinay · 18 min · Beginner friendly'),
        findsOneWidget,
      );
      await tester.ensureVisible(find.text('Report a broken link'));
      await tester.tap(find.text('Report a broken link'));
      await tester.pumpAndSettle();
      expect(classRepo.reportedClassId, 'c1');
    },
  );

  testWidgets(
    'MyBookingsScreen displays Upcoming & Past bookings with attended status',
    (tester) async {
      final bookingRepo = _RecordingBookingRepo();
      final now = DateTime.now();
      final bookings = [
        Booking(
          base: const BaseFields(id: 'b1'),
          sessionId: 's1',
          memberId: 'm1',
          status: BookingStatus.waitlisted,
          position: 2,
          startsAt: now.add(const Duration(days: 1)),
          classId: 'c1',
          classTitle: 'Kettlebell flow',
          instructor: 'Coach Asha',
          durationMins: 45,
        ),
        Booking(
          base: const BaseFields(id: 'b0'),
          sessionId: 's0',
          memberId: 'm1',
          status: BookingStatus.booked,
          startsAt: now.subtract(const Duration(days: 2)),
          classId: 'c1',
          classTitle: 'Mobility Reset',
          instructor: 'Coach Vinay',
          durationMins: 30,
        ),
      ];

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            allMyBookingsProvider.overrideWith((ref) => Stream.value(bookings)),
            upcomingEventsProvider.overrideWith(() => _StubEvents(const [])),
            myRsvpsProvider.overrideWith(
              (ref) => Stream.value(const <String>{}),
            ),
            bookingRepositoryProvider.overrideWithValue(bookingRepo),
          ],
          child: MaterialApp(
            theme: DfTheme.dark,
            home: const MyBookingsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('1 waitlisted'), findsOneWidget);
      expect(find.text('KETTLEBELL FLOW'), findsOneWidget);
      expect(find.text('WAITLIST 2'), findsOneWidget);
      expect(
        find.text(
          'You are second in the queue. If someone cancels you are moved in automatically and get a push.',
        ),
        findsOneWidget,
      );
      expect(find.text('Leave waitlist'), findsOneWidget);
      expect(find.text('Details'), findsOneWidget);

      await tester.tap(find.text('PAST'));
      await tester.pumpAndSettle();
      expect(find.text('MOBILITY RESET'), findsOneWidget);
      expect(find.text('DONE'), findsOneWidget);
      expect(find.textContaining('Coach Vinay · attended'), findsOneWidget);
    },
  );

  testWidgets(
    'EventsScreen renders poster cards with GOING badge and RSVP count',
    (tester) async {
      final now = DateTime.now();
      final evt = Event(
        base: const BaseFields(id: 'evt-1'),
        title: 'Kettlebell Throwdown',
        description: 'Teams of two, twelve minutes on the clock.',
        startsAt: now.add(const Duration(days: 4)),
        venue: 'Deep Fitness Mysore',
        venueDetail: 'Main floor · Saraswathipuram',
        mapsUrl: 'https://maps.google.com/?q=Mysore',
        capacity: 30,
        rsvpCount: 18,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authControllerProvider.overrideWith(
              () => _StubAuthController(_session),
            ),
            upcomingEventsProvider.overrideWith(() => _StubEvents([evt])),
            myRsvpsProvider.overrideWith((ref) => Stream.value({'evt-1'})),
          ],
          child: MaterialApp(theme: DfTheme.dark, home: const EventsScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('KETTLEBELL THROWDOWN'), findsOneWidget);
      expect(find.text('18 going'), findsOneWidget);
      expect(find.text('GOING'), findsOneWidget);
      expect(find.text('IN 4 DAYS'), findsOneWidget);
      expect(find.textContaining(' · '), findsWidgets);
    },
  );

  testWidgets(
    'EventDetailScreen shows venue map, member count, and RSVP toggle',
    (tester) async {
      final eventRepo = _RecordingEventRepo();
      final now = DateTime.now();
      final evt = Event(
        base: const BaseFields(id: 'evt-1'),
        title: 'Kettlebell Throwdown',
        description: 'Teams of two, twelve minutes on the clock.',
        startsAt: now.add(const Duration(hours: 12)),
        venue: 'Deep Fitness Mysore',
        venueDetail: 'Main floor · Saraswathipuram',
        mapsUrl: 'https://maps.google.com/?q=Mysore',
        capacity: 30,
        rsvpCount: 18,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authControllerProvider.overrideWith(
              () => _StubAuthController(_session),
            ),
            eventProvider('evt-1').overrideWith((ref) async => evt),
            myRsvpsProvider.overrideWith((ref) => Stream.value({'evt-1'})),
            eventRepositoryProvider.overrideWithValue(eventRepo),
          ],
          child: MaterialApp(
            theme: DfTheme.dark,
            home: const EventDetailScreen(eventId: 'evt-1'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('18 members going'), findsOneWidget);
      expect(find.text('Capacity 30'), findsOneWidget);
      expect(find.text('Main floor · Saraswathipuram'), findsOneWidget);
      expect(find.text('Map'), findsOneWidget);
      expect(
        find.text(
          'You will get a reminder 24 hours before. Change that in notification settings.',
        ),
        findsOneWidget,
      );
      await tester.tap(find.text('Not going'));
      await tester.pumpAndSettle();
      expect(eventRepo.cancelledEventId, 'evt-1');
    },
  );
}

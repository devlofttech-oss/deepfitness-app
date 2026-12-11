import 'package:deepfitness/core/constants/app_constants.dart';
import 'package:deepfitness/core/models/base_fields.dart';
import 'package:deepfitness/core/models/event.dart';
import 'package:deepfitness/core/models/member.dart';
import 'package:deepfitness/core/repositories/repository_failure.dart';
import 'package:deepfitness/features/auth/application/auth_controller.dart';
import 'package:deepfitness/features/events/data/event_repository.dart';
import 'package:deepfitness/features/events/presentation/events_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _StubAuthController extends AuthController {
  _StubAuthController(this._session);

  final AuthSession _session;

  @override
  Future<AuthSession> build() async => _session;
}

void main() {
  group('EventRsvp.idFor', () {
    test('is derived from the event and member', () {
      expect(
        EventRsvp.idFor(eventId: 'evt-1', memberId: 'mem-1'),
        'evt-1_mem-1',
      );
    });

    test('is stable, so a second tap overwrites rather than duplicates', () {
      // One RSVP per member per event is enforced by the id rather than
      // left to the rules to catch after the fact.
      final first = EventRsvp.idFor(eventId: 'evt-1', memberId: 'mem-1');
      final second = EventRsvp.idFor(eventId: 'evt-1', memberId: 'mem-1');
      expect(first, second);
    });

    test('differs per member and per event', () {
      expect(
        EventRsvp.idFor(eventId: 'evt-1', memberId: 'mem-1'),
        isNot(EventRsvp.idFor(eventId: 'evt-1', memberId: 'mem-2')),
      );
      expect(
        EventRsvp.idFor(eventId: 'evt-1', memberId: 'mem-1'),
        isNot(EventRsvp.idFor(eventId: 'evt-2', memberId: 'mem-1')),
      );
    });
  });

  group('EventRsvp.create', () {
    test('stamps the member as the author', () {
      final data = EventRsvp.create(eventId: 'evt-1', memberId: 'mem-1');
      expect(data['memberId'], 'mem-1');
      expect(data['createdBy'], 'mem-1');
    });
  });

  group('rsvpWindowOpen', () {
    final starts = DateTime(2026, 12, 10, 18);

    test('is not open yet more than 24 hours before start', () {
      expect(
        rsvpWindowStatus(
          starts,
          starts.subtract(const Duration(hours: 24, minutes: 1)),
        ),
        RsvpWindowStatus.notOpenYet,
      );
      expect(
        rsvpWindowOpen(
          starts,
          starts.subtract(const Duration(hours: 24, minutes: 1)),
        ),
        isFalse,
      );
    });

    test('is open between 24 hours and 15 minutes before start', () {
      expect(
        rsvpWindowOpen(starts, starts.subtract(const Duration(hours: 24))),
        isTrue,
      );
      expect(
        rsvpWindowOpen(starts, starts.subtract(const Duration(hours: 12))),
        isTrue,
      );
      expect(
        rsvpWindowOpen(starts, starts.subtract(const Duration(minutes: 15))),
        isTrue,
      );
    });

    test('is closed inside the final 15 minutes and after start', () {
      expect(
        rsvpWindowStatus(
          starts,
          starts.subtract(const Duration(minutes: 14, seconds: 59)),
        ),
        RsvpWindowStatus.closed,
      );
      expect(rsvpWindowOpen(starts, starts), isFalse);
      expect(
        rsvpWindowOpen(starts, starts.add(const Duration(hours: 1))),
        isFalse,
      );
    });

    test('is closed for an event with no start', () {
      expect(rsvpWindowOpen(null, starts), isFalse);
    });
  });

  group('Event parsing', () {
    test('an event saved before endsAt existed reads it as null', () {
      final event = Event.fromMap({
        'title': 'Open day',
        'startsAt': DateTime.utc(2026, 12, 10, 12, 30),
      }, 'evt-1');
      expect(event.endsAt, isNull);
      expect(event.reminderMinutesBefore, kDefaultReminderMinutes);
      expect(kDefaultReminderMinutes, 1440);
      // A point event: the label is the start alone, never "in progress",
      // and it is India time whatever zone the test machine is in.
      expect(eventWhenLabel(event), '10 Dec, 18:00');
      expect(event.isInProgressAt(DateTime(2026, 12, 10, 19)), isFalse);
    });

    test('an end on the same day reads as a time range', () {
      final event = Event.fromMap({
        'title': 'Open day',
        'startsAt': DateTime(2026, 12, 10, 18),
        'endsAt': DateTime(2026, 12, 10, 20, 30),
      }, 'evt-1');
      expect(
        eventWhenLabel(
          Event.fromMap({
            'title': 'Open day',
            'startsAt': DateTime.utc(2026, 12, 10, 12, 30),
            'endsAt': DateTime.utc(2026, 12, 10, 15),
          }, 'evt-1'),
        ),
        '10 Dec, 18:00 – 20:30',
      );
      expect(event.isInProgressAt(DateTime(2026, 12, 10, 19)), isTrue);
      expect(event.isInProgressAt(DateTime(2026, 12, 10, 20, 30)), isFalse);
      expect(event.rsvpOpenAt(DateTime(2026, 12, 10, 19)), isFalse);
    });

    test('the reminder offset is clamped from 15 minutes to 7 days', () {
      Event withOffset(Object value) =>
          Event.fromMap({'title': 'x', 'reminderMinutesBefore': value}, 'e');
      expect(withOffset(5).reminderMinutesBefore, 15);
      expect(withOffset(20000).reminderMinutesBefore, 10080);
      expect(withOffset(120).reminderMinutesBefore, 120);
      expect(withOffset('garbage').reminderMinutesBefore, 1440);
    });

    test('toFirestore writes the end and the offset', () {
      final data = Event(
        base: const BaseFields(id: 'e'),
        title: 'x',
        startsAt: DateTime(2026, 12, 10, 18),
        endsAt: DateTime(2026, 12, 10, 20),
        reminderMinutesBefore: 60,
      ).toFirestore();
      expect(data['endsAt'], DateTime(2026, 12, 10, 20));
      expect(data['reminderMinutesBefore'], 60);
    });
  });

  group('RSVP lock', () {
    test(
      'an RSVP change more than 24h before start is refused before network',
      () async {
        final container = ProviderContainer(
          overrides: [
            authControllerProvider.overrideWith(
              () => _StubAuthController(
                const AuthSession(
                  stage: AuthStage.ready,
                  member: Member(
                    base: BaseFields(id: 'member-1'),
                    name: 'Asha',
                    membershipStatus: MembershipStatus.active,
                  ),
                ),
              ),
            ),
            eventRepositoryProvider.overrideWith(
              (ref) => throw StateError('event repository must not be reached'),
            ),
          ],
        );
        addTearDown(container.dispose);
        await container.read(authControllerProvider.future);

        final starts = DateTime(2026, 12, 10, 18);
        final ok = await container
            .read(rsvpControllerProvider.notifier)
            .toggle(
              eventId: 'evt-1',
              going: false,
              startsAt: starts,
              now: starts.subtract(const Duration(hours: 30)),
            );

        expect(ok, isFalse);
        final error = container.read(rsvpControllerProvider).error;
        expect(
          (error as RepositoryFailure).message,
          AppConstants.rsvpNotOpenYetMessage,
        );
      },
    );

    test(
      'an RSVP change inside final 15m or after start is refused before network',
      () async {
        final container = ProviderContainer(
          overrides: [
            authControllerProvider.overrideWith(
              () => _StubAuthController(
                const AuthSession(
                  stage: AuthStage.ready,
                  member: Member(
                    base: BaseFields(id: 'member-1'),
                    name: 'Asha',
                    membershipStatus: MembershipStatus.active,
                  ),
                ),
              ),
            ),
            // Any repository call means the lock let the request through.
            eventRepositoryProvider.overrideWith(
              (ref) => throw StateError('event repository must not be reached'),
            ),
          ],
        );
        addTearDown(container.dispose);
        await container.read(authControllerProvider.future);

        final starts = DateTime(2026, 12, 10, 18);
        final ok = await container
            .read(rsvpControllerProvider.notifier)
            .toggle(
              eventId: 'evt-1',
              going: false,
              startsAt: starts,
              now: starts.subtract(const Duration(minutes: 10)),
            );

        expect(ok, isFalse);
        final error = container.read(rsvpControllerProvider).error;
        expect(
          (error as RepositoryFailure).message,
          AppConstants.rsvpClosedMessage,
        );
      },
    );
  });
}

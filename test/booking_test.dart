import 'package:deepfitness/core/models/base_fields.dart';
import 'package:deepfitness/core/models/booking.dart';
import 'package:deepfitness/core/models/class_session.dart';
import 'package:deepfitness/core/models/group_class.dart';
import 'package:deepfitness/core/repositories/repository_failure.dart';
import 'package:deepfitness/features/group_classes/domain/booking_decision.dart';
import 'package:deepfitness/features/group_classes/presentation/video_player_view.dart';
import 'package:deepfitness/features/notifications/application/notification_handler.dart';
import 'package:flutter_test/flutter_test.dart';

ClassSession session({
  int capacity = 10,
  int bookedCount = 0,
  int waitlistCount = 0,
}) {
  return ClassSession(
    base: const BaseFields(id: 'session-1'),
    classId: 'class-1',
    capacity: capacity,
    bookedCount: bookedCount,
    waitlistCount: waitlistCount,
  );
}

Booking booking(BookingStatus status, {int position = 0}) {
  return Booking(
    base: const BaseFields(id: 'booking-1'),
    sessionId: 'session-1',
    memberId: 'member-1',
    status: status,
    position: position,
  );
}

void main() {
  group('booking capacity', () {
    test('a place is confirmed while there is room', () {
      final decision = BookingDecision.book(session(bookedCount: 3));
      expect(decision.status, BookingStatus.booked);
      expect(decision.bookedDelta, 1);
      expect(decision.waitlistDelta, 0);
      expect(decision.position, 0);
    });

    test('the last place is still a confirmed booking', () {
      final decision = BookingDecision.book(
        session(capacity: 10, bookedCount: 9),
      );
      expect(decision.status, BookingStatus.booked);
    });

    test('the next member after the last place is waitlisted', () {
      // This is the oversell case: the counter read inside the
      // transaction already includes the member who took place ten.
      final decision = BookingDecision.book(
        session(capacity: 10, bookedCount: 10),
      );
      expect(decision.status, BookingStatus.waitlisted);
      expect(decision.bookedDelta, 0);
      expect(decision.waitlistDelta, 1);
      expect(decision.position, 1);
    });

    test('waitlist positions count up from one', () {
      final decision = BookingDecision.book(
        session(capacity: 10, bookedCount: 10, waitlistCount: 4),
      );
      expect(decision.position, 5);
    });

    test('a session with no capacity waitlists everyone', () {
      final decision = BookingDecision.book(session(capacity: 0));
      expect(decision.status, BookingStatus.waitlisted);
    });

    test('a counter that has drifted above capacity still waitlists', () {
      final decision = BookingDecision.book(
        session(capacity: 10, bookedCount: 12),
      );
      expect(decision.status, BookingStatus.waitlisted);
    });
  });

  group('cancelling', () {
    test('giving up a booked place moves no counter here', () {
      // onBookingCancelled owns bookedCount on a cancellation: it is the
      // only writer that can see the waitlist in the same transaction.
      // Decrementing here as well would release the same place twice and
      // let the session oversell.
      final decision = BookingDecision.cancel(booking(BookingStatus.booked));
      expect(decision.bookedDelta, 0);
      expect(decision.waitlistDelta, 0);
    });

    test('a waitlisted booking frees a queue slot, not a place', () {
      // Decrementing bookedCount here would invent a place that was
      // never taken and let the class oversell.
      final decision = BookingDecision.cancel(
        booking(BookingStatus.waitlisted, position: 2),
      );
      expect(decision.bookedDelta, 0);
      expect(decision.waitlistDelta, -1);
    });
  });

  group('session state', () {
    test('reports places left', () {
      expect(session(capacity: 10, bookedCount: 4).placesLeft, 6);
    });

    test('never reports negative places', () {
      expect(session(capacity: 10, bookedCount: 12).placesLeft, 0);
    });

    test('is full once booked reaches capacity', () {
      expect(session(capacity: 10, bookedCount: 10).isFull, isTrue);
      expect(session(capacity: 10, bookedCount: 9).isFull, isFalse);
    });
  });

  group('Booking.idFor', () {
    test('is stable per member and session', () {
      expect(
        Booking.idFor(sessionId: 's1', memberId: 'm1'),
        Booking.idFor(sessionId: 's1', memberId: 'm1'),
      );
      expect(
        Booking.idFor(sessionId: 's1', memberId: 'm1'),
        isNot(Booking.idFor(sessionId: 's2', memberId: 'm1')),
      );
    });
  });

  group('video embed', () {
    GroupClass withVideo(VideoProvider provider) => GroupClass(
      base: const BaseFields(id: 'c1'),
      title: 'Yoga',
      videoProvider: provider,
      videoId: 'abc123',
    );

    test('GroupClass defaults to Google Drive and builds preview/view URLs', () {
      const defaults = GroupClass(
        base: BaseFields(id: 'c1'),
        title: 'Mobility',
        videoId: 'abc123',
      );
      expect(defaults.videoProvider, VideoProvider.drive);
      expect(defaults.embedUrl, 'https://drive.google.com/file/d/abc123/preview');
      expect(defaults.openUrl, 'https://drive.google.com/file/d/abc123/view');
    });

    test('extracts Google Drive ids from share and open URLs and preserves folders', () {
      expect(
        GroupClass.extractVideoId(
          VideoProvider.drive,
          'https://drive.google.com/file/d/1AbCdEf_99/view?usp=sharing',
        ),
        '1AbCdEf_99',
      );
      expect(
        GroupClass.extractVideoId(
          VideoProvider.drive,
          'https://drive.google.com/open?id=1AbCdEf_99',
        ),
        '1AbCdEf_99',
      );
      const folderUrl = 'https://drive.google.com/drive/folders/1FolderXYZ';
      expect(
        GroupClass.extractVideoId(VideoProvider.drive, folderUrl),
        folderUrl,
      );
      expect(
        const GroupClass(
          base: BaseFields(id: 'c2'),
          title: 'Archive',
          videoId: folderUrl,
        ).openUrl,
        folderUrl,
      );
    });

    test('allowNavigation allows Drive hosts and subframes but blocks jump-outs', () {
      final driveClass = withVideo(VideoProvider.drive);
      expect(
        VideoPlayerView.allowNavigation(
          driveClass,
          url: 'https://drive.google.com/file/d/abc123/preview',
          isMainFrame: true,
        ),
        isTrue,
      );
      expect(
        VideoPlayerView.allowNavigation(
          driveClass,
          url: 'https://youtube.googleapis.com/embed/player',
          isMainFrame: false,
        ),
        isTrue,
      );
      expect(
        VideoPlayerView.allowNavigation(
          driveClass,
          url: 'https://evil.example.com/',
          isMainFrame: true,
        ),
        isFalse,
      );
    });

    test('builds a YouTube embed that plays inline', () {
      final url = withVideo(VideoProvider.youtube).embedUrl;
      expect(url, contains('youtube.com/embed/abc123'));
      // Without this the video takes over the screen on iOS, which is
      // the jump out of the app the document rules out.
      expect(url, contains('playsinline=1'));
    });

    test('builds a Vimeo embed', () {
      expect(
        withVideo(VideoProvider.vimeo).embedUrl,
        contains('player.vimeo.com/video/abc123'),
      );
    });

    test('supports Direct MP4 URLs without mangling', () {
      const mp4 = 'https://cdn.example.com/videos/class-1.mp4?token=xyz';
      final extracted = GroupClass.extractVideoId(VideoProvider.direct, mp4);
      expect(extracted, mp4);
      final direct = GroupClass(
        base: const BaseFields(id: 'c3'),
        title: 'Direct MP4',
        videoProvider: VideoProvider.direct,
        videoId: extracted,
      );
      expect(direct.embedUrl, mp4);
      expect(direct.openUrl, mp4);
      expect(
        VideoPlayerView.allowNavigation(direct, url: mp4, isMainFrame: true),
        isTrue,
      );
      expect(
        VideoPlayerView.allowNavigation(
          direct,
          url: 'https://evil.example.com/',
          isMainFrame: true,
        ),
        isFalse,
      );
    });

    test('allowNavigation allows YouTube and Vimeo embed hosts + subframes', () {
      final yt = withVideo(VideoProvider.youtube);
      expect(
        VideoPlayerView.allowNavigation(
          yt,
          url: yt.embedUrl,
          isMainFrame: true,
        ),
        isTrue,
      );
      expect(
        VideoPlayerView.allowNavigation(
          yt,
          url: 'https://googlevideo.com/videoplayback',
          isMainFrame: false,
        ),
        isTrue,
      );
      expect(
        VideoPlayerView.allowNavigation(
          yt,
          url: 'https://evil.example.com/',
          isMainFrame: true,
        ),
        isFalse,
      );
      final vm = withVideo(VideoProvider.vimeo);
      expect(
        VideoPlayerView.allowNavigation(
          vm,
          url: vm.embedUrl,
          isMainFrame: true,
        ),
        isTrue,
      );
    });

    test('an unknown provider falls back to YouTube', () {
      expect(VideoProvider.fromName('rumble'), VideoProvider.youtube);
    });
  });

  group('notification routing', () {
    test('an explicit route in the payload wins', () {
      expect(
        NotificationHandler.routeFor({'route': '/plan', 'type': 'anything'}),
        '/plan',
      );
    });

    test('a type maps to its screen', () {
      expect(
        NotificationHandler.routeFor({'type': 'class_reminder'}),
        '/classes',
      );
      expect(
        NotificationHandler.routeFor({'type': 'event_reminder'}),
        '/events',
      );
      expect(NotificationHandler.routeFor({'type': 'plan_assigned'}), '/plan');
    });

    test('booking, session and membership pushes map to their screens', () {
      for (final type in [
        'booking_confirmed',
        'booking_promoted',
        'session_cancelled',
      ]) {
        expect(NotificationHandler.routeFor({'type': type}), '/classes');
      }
      expect(
        NotificationHandler.routeFor({'type': 'event_updated'}),
        '/events',
      );
      expect(
        NotificationHandler.routeFor({'type': 'membership_lapsed'}),
        '/renew',
      );
      expect(
        NotificationHandler.routeFor({'type': 'membership_expiry'}),
        '/membership-card',
      );
      expect(
        NotificationHandler.routeFor({'type': 'event_filling_up'}),
        '/events',
      );
      expect(NotificationHandler.routeFor({'type': 'inactivity'}), '/plan');
    });

    test('an unknown notification lands on the notices list', () {
      // Better than doing nothing: the announcement was mirrored there,
      // so there is always something to read.
      expect(
        NotificationHandler.routeFor({'type': 'something-new'}),
        '/notices',
      );
      expect(NotificationHandler.routeFor(const {}), '/notices');
    });

    test('a route that is not a path is ignored', () {
      expect(
        NotificationHandler.routeFor({'route': 'https://evil.example'}),
        '/notices',
      );
    });
  });

  group('cancelled sessions', () {
    ClassSession withStatus(SessionStatus status) => ClassSession(
      base: const BaseFields(id: 'session-1'),
      classId: 'class-1',
      capacity: 10,
      status: status,
    );

    test('a missing status reads as scheduled', () {
      expect(SessionStatus.fromName(null), SessionStatus.scheduled);
      expect(SessionStatus.fromName('scheduled'), SessionStatus.scheduled);
      expect(SessionStatus.fromName('cancelled'), SessionStatus.cancelled);
    });

    test('a cancelled session is refused before any decision is made', () {
      expect(
        () => checkSessionBookable(withStatus(SessionStatus.cancelled)),
        throwsA(
          isA<RepositoryFailure>().having(
            (failure) => failure.message,
            'message',
            sessionCancelledMessage,
          ),
        ),
      );
    });

    test('a scheduled session goes on to the decision', () {
      expect(
        () => checkSessionBookable(withStatus(SessionStatus.scheduled)),
        returnsNormally,
      );
    });

    test('the timetable drops cancelled sessions and keeps the rest', () {
      final list = scheduledOnly([
        withStatus(SessionStatus.scheduled),
        withStatus(SessionStatus.cancelled),
        session(),
      ]);
      expect(list, hasLength(2));
      expect(list.any((item) => item.isCancelled), isFalse);
    });
  });

  group('callable result', () {
    test('a booked result confirms the place', () {
      final decision = decisionFromCallable({
        'status': 'booked',
        'position': 0,
      });
      expect(decision.status, BookingStatus.booked);
      expect(decision.position, 0);
    });

    test('a waitlisted result keeps the queue place', () {
      final decision = decisionFromCallable({
        'status': 'waitlisted',
        'position': 2,
      });
      expect(decision.isWaitlisted, isTrue);
      expect(decision.position, 2);
    });
  });
}

import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:deepfitness/core/constants/app_constants.dart';
import 'package:deepfitness/core/models/assigned_plan.dart';
import 'package:deepfitness/core/repositories/base_repository.dart';
import 'package:deepfitness/core/repositories/functions_failure.dart';
import 'package:deepfitness/core/repositories/repository_failure.dart';
import 'package:deepfitness/core/services/analytics_events.dart';
import 'package:deepfitness/core/services/connectivity_service.dart';
import 'package:deepfitness/features/group_classes/data/booking_repository.dart';
import 'package:deepfitness/features/workout_plan/data/assigned_plan_repository.dart';
import 'package:flutter_test/flutter_test.dart';

/// Fails the test if anything reaches for Firestore: an offline write
/// must stop before the network.
class _UntouchableFirestore implements FirebaseFirestore {
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      fail('Firestore was used: ${invocation.memberName}');
}

class _RecordingWriteBatch implements WriteBatch {
  _RecordingWriteBatch(this._commitFuture);

  final Future<void> _commitFuture;
  final sets = <String>[];
  final updates = <String>[];
  bool committed = false;

  @override
  void set<T>(DocumentReference<T> document, T data, [SetOptions? options]) {
    sets.add(document.path);
  }

  @override
  void update<T>(DocumentReference<T> document, T data) {
    updates.add(document.path);
  }

  @override
  Future<void> commit() {
    committed = true;
    return _commitFuture;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

// A test fake; Firestore marks its references sealed against real subclasses.
// ignore: subtype_of_sealed_class
class _FakeDocRef implements DocumentReference<Map<String, dynamic>> {
  _FakeDocRef(this.path);

  @override
  final String path;

  @override
  CollectionReference<Map<String, dynamic>> collection(String collectionPath) =>
      _FakeCollectionRef('$path/$collectionPath');

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

// ignore: subtype_of_sealed_class
class _FakeCollectionRef implements CollectionReference<Map<String, dynamic>> {
  _FakeCollectionRef(this.path);

  @override
  final String path;

  @override
  DocumentReference<Map<String, dynamic>> doc([String? docPath]) =>
      _FakeDocRef('$path/${docPath ?? 'auto'}');

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _BatchRecordingFirestore implements FirebaseFirestore {
  _BatchRecordingFirestore(this.batchInstance);

  final _RecordingWriteBatch batchInstance;

  @override
  WriteBatch batch() => batchInstance;

  @override
  CollectionReference<Map<String, dynamic>> collection(String collectionPath) =>
      _FakeCollectionRef(collectionPath);

  @override
  Future<T> runTransaction<T>(
    TransactionHandler<T> transactionHandler, {
    Duration timeout = const Duration(seconds: 30),
    int maxAttempts = 5,
  }) => fail('recordOutcome must use WriteBatch so it queues offline');

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _UntouchableFunctions implements FirebaseFunctions {
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      fail('Functions was used: ${invocation.memberName}');
}

class _RecordingSink implements AnalyticsSink {
  final events = <(String, Map<String, Object>)>[];

  @override
  Future<void> logEvent(String name, Map<String, Object> parameters) async {
    events.add((name, parameters));
  }
}

class _ThrowingSink implements AnalyticsSink {
  @override
  Future<void> logEvent(String name, Map<String, Object> parameters) =>
      throw StateError('analytics down');
}

class _Guarded extends BaseRepository {
  _Guarded() : super(_UntouchableFirestore());
}

AssignedPlan _plan({int index = 0}) => AssignedPlan.fromMap({
  'memberId': 'member-1',
  'title': 'Plan',
  'exercises': [
    {'exerciseId': 'a', 'name': 'A'},
    {'exerciseId': 'b', 'name': 'B'},
  ],
  'currentIndex': index,
  'status': 'active',
}, 'plan-1');

Matcher _offlineFailure() => isA<RepositoryFailure>()
    .having((f) => f.kind, 'kind', FailureKind.network)
    .having((f) => f.message, 'message', AppConstants.offlineActionMessage);

void main() {
  group('offline fail-closed', () {
    test('booking offline fails at once, before any network call', () async {
      final repository = BookingRepository(
        _UntouchableFirestore(),
        _UntouchableFunctions(),
        isOffline: () => true,
      );
      await expectLater(
        repository.book(sessionId: 's', memberId: 'm'),
        throwsA(_offlineFailure()),
      );
      await expectLater(
        repository.cancel(sessionId: 's', memberId: 'm'),
        throwsA(_offlineFailure()),
      );
    });

    test('recording an outcome offline queues via WriteBatch without blocking', () async {
      final plan = _plan();
      final pendingCommit = Completer<void>();
      final batch = _RecordingWriteBatch(pendingCommit.future);
      final repository = AssignedPlanRepository(
        _BatchRecordingFirestore(batch),
        isOffline: () => true,
      );

      await repository.recordOutcome(
        plan: plan,
        memberId: 'member-1',
        exercise: plan.exercises.first,
        setsDone: 3,
        skipped: false,
      );

      expect(batch.committed, isTrue);
      expect(batch.sets, [
        'completion_logs/plan-1_0',
        'assigned_plans/plan-1/progress/0',
      ]);
      expect(batch.updates, ['assigned_plans/plan-1']);
    });

    test('the offline message is its own, not the lapse message', () {
      expect(
        AppConstants.offlineActionMessage,
        isNot(AppConstants.lapsedActionMessage),
      );
    });

    test('a server timeout reads as the same offline message', () {
      for (final code in ['unavailable', 'deadline-exceeded']) {
        expect(
          RepositoryFailure.fromFirestore(
            FirebaseException(plugin: 'cloud_firestore', code: code),
          ).message,
          AppConstants.offlineActionMessage,
        );
        expect(
          failureFromFunctions(
            FirebaseFunctionsException(message: 'x', code: code),
          ).message,
          AppConstants.offlineActionMessage,
        );
      }
    });

    test('only "none" counts as offline', () {
      expect(isOfflineResult([ConnectivityResult.none]), isTrue);
      expect(isOfflineResult(const []), isTrue);
      expect(isOfflineResult([ConnectivityResult.wifi]), isFalse);
      expect(
        isOfflineResult([ConnectivityResult.none, ConnectivityResult.mobile]),
        isFalse,
      );
    });
  });

  group('non-fatal reports', () {
    final reported = <String>[];
    setUp(() {
      reported.clear();
      BaseRepository.reportNonFatal = (_, _, operation) =>
          reported.add(operation);
    });
    tearDown(() => BaseRepository.reportNonFatal = null);

    Future<void> failWith(
      String code, {
      String? operation = 'bookSession',
    }) async {
      try {
        await _Guarded().guard<void>(
          () async =>
              throw FirebaseException(plugin: 'cloud_firestore', code: code),
          operation: operation,
        );
      } on RepositoryFailure {
        // Expected.
      }
    }

    test('a failed write is reported under its operation name', () async {
      await failWith('unavailable');
      expect(reported, ['bookSession']);
    });

    test('a permission refusal is not a defect and is not reported', () async {
      await failWith('permission-denied');
      expect(reported, isEmpty);
    });

    test('a read with no operation name is not reported', () async {
      await failWith('unavailable', operation: null);
      expect(reported, isEmpty);
    });

    test('the app\'s own refusal is not reported', () async {
      try {
        await _Guarded().guard<void>(
          () async => throw const RepositoryFailure(
            FailureKind.conflict,
            'You already have a place on this class.',
          ),
          operation: 'bookSession',
        );
      } on RepositoryFailure {
        // Expected.
      }
      expect(reported, isEmpty);
    });

    test('a broken reporter never changes the failure', () async {
      BaseRepository.reportNonFatal = (_, _, _) => throw StateError('down');
      await expectLater(
        _Guarded().guard<void>(
          () async => throw FirebaseException(plugin: 'p', code: 'unavailable'),
          operation: 'rsvp',
        ),
        throwsA(isA<RepositoryFailure>()),
      );
    });
  });

  group('analytics', () {
    test('the disabled helper does nothing and never throws', () {
      const events = AnalyticsEvents.disabled();
      expect(() {
        events.login('email');
        events.planStarted('p');
        events.exerciseCompleted('p', 0);
        events.exerciseSkipped('p');
        events.reportViewed('week');
        events.eventRsvp('e');
        events.classVideoPlayed('c');
        events.classBooked('s', 'booked');
        events.classCancelled('s');
        events.notificationOpened('class_reminder');
      }, returnsNormally);
    });

    test('a failing sink never reaches the caller', () async {
      final events = AnalyticsEvents(enabled: true, sink: _ThrowingSink());
      expect(() => events.classBooked('s', 'booked'), returnsNormally);
      await Future<void>.delayed(Duration.zero);
    });

    test('enabled without collection on, a sink still gets nothing', () {
      final sink = _RecordingSink();
      AnalyticsEvents(enabled: false, sink: sink).eventRsvp('e');
      expect(sink.events, isEmpty);
    });

    test('the first exercise starts the plan and completes it', () {
      final sink = _RecordingSink();
      recordOutcomeEvents(
        AnalyticsEvents(enabled: true, sink: sink),
        assignedPlanId: 'plan-1',
        exerciseIndex: 0,
        skipped: false,
      );
      expect(sink.events.map((e) => e.$1), [
        'plan_started',
        'exercise_completed',
      ]);
      expect(sink.events.last.$2, {
        'assigned_plan_id': 'plan-1',
        'exercise_index': 0,
      });
    });

    test('a later skip logs only the skip', () {
      final sink = _RecordingSink();
      recordOutcomeEvents(
        AnalyticsEvents(enabled: true, sink: sink),
        assignedPlanId: 'plan-1',
        exerciseIndex: 2,
        skipped: true,
      );
      expect(sink.events.map((e) => e.$1), ['exercise_skipped']);
    });

    test('an offline queued write logs analytics only once committed', () async {
      final sink = _RecordingSink();
      final plan = _plan();
      final pendingCommit = Completer<void>();
      final batch = _RecordingWriteBatch(pendingCommit.future);
      final repository = AssignedPlanRepository(
        _BatchRecordingFirestore(batch),
        isOffline: () => true,
        analytics: AnalyticsEvents(enabled: true, sink: sink),
      );
      await repository.recordOutcome(
        plan: plan,
        memberId: 'member-1',
        exercise: plan.exercises.first,
        setsDone: 3,
        skipped: false,
      );
      expect(sink.events, isEmpty);

      pendingCommit.complete();
      await Future<void>.delayed(Duration.zero);
      expect(sink.events.map((e) => e.$1), [
        'plan_started',
        'exercise_completed',
      ]);
    });

    test('the login method is read from provider ids only', () {
      expect(loginMethodFor(['password']), 'email');
      expect(loginMethodFor(['phone']), 'phone');
      expect(loginMethodFor(const []), 'email');
    });

    test('no event carries an email, phone or name', () {
      final sink = _RecordingSink();
      final events = AnalyticsEvents(enabled: true, sink: sink)
        ..login('email')
        ..classBooked('s', 'waitlisted')
        ..notificationOpened('');
      expect(sink.events.first.$2.keys, ['method']);
      expect(sink.events[1].$2, {'session_id': 's', 'status': 'waitlisted'});
      expect(sink.events.last.$2, {'type': 'unknown'});
      expect(events.enabled, isTrue);
    });
  });
}

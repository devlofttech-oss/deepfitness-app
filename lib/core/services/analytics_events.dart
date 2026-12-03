import 'dart:async';

import 'package:deepfitness/core/config/firebase_setup.dart';
import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Where analytics events go. Production writes to Firebase; tests pass a
/// recording sink.
abstract interface class AnalyticsSink {
  Future<void> logEvent(String name, Map<String, Object> parameters);
}

class FirebaseAnalyticsSink implements AnalyticsSink {
  const FirebaseAnalyticsSink();

  @override
  Future<void> logEvent(String name, Map<String, Object> parameters) =>
      FirebaseAnalytics.instance.logEvent(name: name, parameters: parameters);
}

/// The ten product events, in one place, so no screen or repository talks
/// to `FirebaseAnalytics` directly.
///
/// Off (a no-op) in debug builds and against the emulators, so tests and
/// local runs need no Firebase. A failure to log never reaches the caller:
/// analytics is not worth failing a booking over. No email, phone or name
/// is ever sent, only ids and kinds.
class AnalyticsEvents {
  const AnalyticsEvents({required this.enabled, this.sink});

  /// Logs nothing at all.
  const AnalyticsEvents.disabled() : enabled = false, sink = null;

  final bool enabled;
  final AnalyticsSink? sink;

  void _log(String name, [Map<String, Object> parameters = const {}]) {
    final target = sink;
    if (!enabled || target == null) return;
    try {
      unawaited(target.logEvent(name, parameters).catchError((Object _) {}));
    } on Object {
      // Swallowed on purpose: see the class comment.
    }
  }

  /// [method] is `email` or `phone`.
  void login(String method) => _log('login', {'method': method});

  void planStarted(String assignedPlanId) =>
      _log('plan_started', {'assigned_plan_id': assignedPlanId});

  void exerciseCompleted(String assignedPlanId, int exerciseIndex) => _log(
    'exercise_completed',
    {'assigned_plan_id': assignedPlanId, 'exercise_index': exerciseIndex},
  );

  void exerciseSkipped(String assignedPlanId) =>
      _log('exercise_skipped', {'assigned_plan_id': assignedPlanId});

  /// [range] is `week`, `month` or `custom`.
  void reportViewed(String range) => _log('report_viewed', {'range': range});

  void eventRsvp(String eventId) => _log('event_rsvp', {'event_id': eventId});

  void classVideoPlayed(String classId) =>
      _log('class_video_played', {'class_id': classId});

  /// [status] is `booked` or `waitlisted`.
  void classBooked(String sessionId, String status) =>
      _log('class_booked', {'session_id': sessionId, 'status': status});

  void classCancelled(String sessionId) =>
      _log('class_cancelled', {'session_id': sessionId});

  void notificationOpened(String type) =>
      _log('notification_opened', {'type': type.isEmpty ? 'unknown' : type});
}

/// The `login` event's method for a user's sign-in providers: `phone` for
/// a phone account, otherwise `email`. Only provider ids are read, never
/// the address or number itself.
String loginMethodFor(Iterable<String> providerIds) =>
    providerIds.contains('phone') ? 'phone' : 'email';

final analyticsEventsProvider = Provider<AnalyticsEvents>(
  (ref) => telemetryEnabled
      ? const AnalyticsEvents(enabled: true, sink: FirebaseAnalyticsSink())
      : const AnalyticsEvents.disabled(),
);

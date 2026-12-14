class AppConstants {
  const AppConstants._();

  static const appName = 'Deep Fitness Mysore';
  static const supportEmail = 'support@deepfitness.app';
  static const lapsedActionMessage =
      'Your membership has lapsed. Renew at Deep Fitness Mysore to continue.';

  /// Shown when an RSVP is attempted more than 24 hours before start.
  static const rsvpNotOpenYetMessage =
      'RSVP opens 24 hours before start.';

  /// Shown when an RSVP or withdrawal is attempted inside the final 15 minutes
  /// before start or after the event/class has started.
  static const rsvpClosedMessage =
      'RSVP closed 15 minutes before start.';

  /// Shown when a booking, cancellation or exercise result is tried with
  /// no connection. These writes are never queued: each needs the server
  /// to say yes, so they fail straight away instead.
  static const offlineActionMessage =
      'You are offline. Connect to the internet and try again.';

  /// The banner across the app while the device has no network.
  static const offlineBannerMessage =
      'You are offline. Saved pages are still readable.';

  /// Shown under the events list when a query reached its cap.
  static const eventsCappedMessage =
      'Showing the first 50. Ask the desk if an event is missing.';
}

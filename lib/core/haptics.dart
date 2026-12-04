import 'package:flutter/services.dart';

/// The one buzz the app gives: when something the member did has worked
/// (an exercise saved, a class place taken). Kept to success only, so it
/// means something. Phones with haptics switched off ignore it.
abstract final class Haptics {
  static Future<void> success() =>
      HapticFeedback.mediumImpact().catchError((Object _) {});
}

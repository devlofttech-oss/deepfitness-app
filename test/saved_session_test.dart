import 'package:deepfitness/core/services/auth_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('a failed check of the saved sign-in', () {
    test('signs out when the account or token is gone', () {
      for (final code in [
        'user-not-found',
        'user-disabled',
        'user-token-expired',
        'invalid-user-token',
        'internal-error',
        'unknown',
      ]) {
        expect(
          AuthService.sessionErrorIsFatal(code, null),
          isTrue,
          reason: code,
        );
      }
      expect(
        AuthService.sessionErrorIsFatal(
          'unknown',
          'An internal error has occurred. [ INVALID_REFRESH_TOKEN ]',
        ),
        isTrue,
      );
    });

    test('keeps the session when only the network is missing', () {
      for (final code in [
        'network-request-failed',
        'too-many-requests',
        'unavailable',
        'deadline-exceeded',
      ]) {
        expect(
          AuthService.sessionErrorIsFatal(code, null),
          isFalse,
          reason: code,
        );
      }
      expect(
        AuthService.sessionErrorIsFatal(
          'unknown',
          'A network error (such as timeout, interrupted connection) occurred.',
        ),
        isFalse,
      );
    });
  });
}

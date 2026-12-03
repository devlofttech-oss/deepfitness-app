import 'package:deepfitness/core/constants/app_constants.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:deepfitness/core/repositories/repository_failure.dart';

/// Maps a callable's error onto a failure a screen can show.
///
/// The booking callables word their refusals for the member (the lapsed
/// message, "That class was cancelled."), so their message is kept. A
/// network failure gets the app's own words, since the server never saw it.
RepositoryFailure failureFromFunctions(
  FirebaseFunctionsException error, {
  String fallback = 'Something went wrong. Try again.',
}) {
  final message = (error.message ?? '').trim();
  String serverOr(String otherwise) => message.isEmpty ? otherwise : message;

  return switch (error.code) {
    'permission-denied' || 'unauthenticated' => RepositoryFailure(
      FailureKind.permissionDenied,
      serverOr('You do not have access to this.'),
      cause: error,
    ),
    'not-found' => RepositoryFailure(
      FailureKind.notFound,
      serverOr('That is no longer available.'),
      cause: error,
    ),
    'already-exists' || 'failed-precondition' || 'aborted' => RepositoryFailure(
      FailureKind.conflict,
      serverOr(fallback),
      cause: error,
    ),
    'invalid-argument' => RepositoryFailure(
      FailureKind.invalidInput,
      serverOr('Some of those details are not valid.'),
      cause: error,
    ),
    'unavailable' || 'deadline-exceeded' => RepositoryFailure(
      FailureKind.network,
      AppConstants.offlineActionMessage,
      cause: error,
    ),
    'resource-exhausted' => RepositoryFailure(
      FailureKind.rateLimited,
      'Too many attempts. Wait a moment and try again.',
      cause: error,
    ),
    _ => RepositoryFailure(FailureKind.unknown, fallback, cause: error),
  };
}

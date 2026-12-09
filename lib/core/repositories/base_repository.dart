import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:deepfitness/core/repositories/repository_failure.dart';
import 'package:firebase_auth/firebase_auth.dart';

/// Records a failed operation as a non-fatal: the error, where it was
/// thrown, and the operation's name.
typedef NonFatalReporter =
    void Function(Object error, StackTrace stack, String operation);

/// One page of a list query, with the cursor needed to ask for the next.
class Page<T> {
  const Page({required this.items, this.lastDocument, required this.hasMore});

  const Page.empty() : items = const [], lastDocument = null, hasMore = false;

  final List<T> items;

  /// Passed back as `startAfter` to fetch the following page.
  final DocumentSnapshot<Map<String, dynamic>>? lastDocument;

  final bool hasMore;
}

/// Shared plumbing for every repository: error mapping, the soft-delete
/// filter and cursor pagination. No widget or provider calls Firestore
/// directly, so these three behaviours are defined in exactly one place.
abstract class BaseRepository {
  const BaseRepository(this.firestore);

  final FirebaseFirestore firestore;

  /// Runs a Firestore call and turns any Firebase error into a
  /// [RepositoryFailure], so callers never see a raw exception.
  ///
  /// With an [operation] name, a failure is also reported to Crashlytics
  /// as a non-fatal under that name (see [reportNonFatal]).
  Future<T> guard<T>(Future<T> Function() call, {String? operation}) async {
    try {
      return await call();
    } on FirebaseAuthException catch (error, stack) {
      // Must come first: FirebaseAuthException is a FirebaseException, so the
      // broader catch below would otherwise swallow every auth error and
      // fromAuth would never run.
      final failure = RepositoryFailure.fromAuth(error);
      reportFailure(failure, error, stack, operation);
      throw failure;
    } on FirebaseException catch (error, stack) {
      final failure = RepositoryFailure.fromFirestore(error);
      reportFailure(failure, error, stack, operation);
      throw failure;
    } on RepositoryFailure catch (failure, stack) {
      // Already mapped (a callable's error). One with no cause is the app's
      // own refusal ("You already have a place"), not a defect.
      final cause = failure.cause;
      if (cause != null) reportFailure(failure, cause, stack, operation);
      rethrow;
    }
  }

  /// Records a failed write as a Crashlytics non-fatal.
  ///
  /// Null, the default, records nothing: debug builds, the emulators, web
  /// and tests. `configureTelemetry` sets it in a release build. The
  /// operation name is the only text sent with the error, never a member's
  /// details.
  static NonFatalReporter? reportNonFatal;

  /// Sends [failure] to [reportNonFatal] unless it is a permission refusal
  /// or no [operation] was named. Never throws.
  static void reportFailure(
    RepositoryFailure failure,
    Object error,
    StackTrace stack,
    String? operation,
  ) {
    final reporter = reportNonFatal;
    if (reporter == null || operation == null) return;
    // A lapsed member or a rules refusal is the system working.
    if (failure.kind == FailureKind.permissionDenied) return;
    try {
      reporter(error, stack, operation);
    } on Object {
      // Reporting must never change what the caller sees.
    }
  }

  /// Applies the soft-delete filter every list query needs.
  ///
  /// Documents written before `deletedAt` existed do not hold the field at
  /// all, so the filter is `isNull` rather than an equality on null, which
  /// Firestore would not match against a missing field.
  Query<Map<String, dynamic>> notDeleted(Query<Map<String, dynamic>> query) {
    return query.where('deletedAt', isNull: true);
  }

  /// Reads one page of a query, never the whole collection.
  ///
  /// [limit] is requested plus one, so whether a further page exists is known
  /// without a second round trip; the extra document is dropped before the
  /// page is returned.
  Future<Page<T>> paginate<T>(
    Query<Map<String, dynamic>> query, {
    required T Function(QueryDocumentSnapshot<Map<String, dynamic>>) map,
    required int limit,
    DocumentSnapshot<Map<String, dynamic>>? startAfter,
  }) {
    return guard(() async {
      var paged = query.limit(limit + 1);
      if (startAfter != null) {
        paged = paged.startAfterDocument(startAfter);
      }

      final snapshot = await paged.get();
      final docs = snapshot.docs;
      final hasMore = docs.length > limit;
      final visible = hasMore ? docs.sublist(0, limit) : docs;

      return Page<T>(
        items: visible.map(map).toList(growable: false),
        lastDocument: visible.isEmpty ? null : visible.last,
        hasMore: hasMore,
      );
    });
  }
}

/// The collection names, in one place, so a typo is a compile error rather
/// than an empty list at runtime.
abstract final class Collections {
  static const members = 'members';
  static const exercises = 'exercises';
  static const muscleGroups = 'muscle_groups';
  static const workoutPlans = 'workout_plans';
  static const assignedPlans = 'assigned_plans';
  static const completionLogs = 'completion_logs';

  /// Subcollection of [assignedPlans]: one document per recorded exercise.
  static const progress = 'progress';
  static const events = 'events';
  static const eventRsvps = 'event_rsvps';
  static const groupClasses = 'group_classes';
  static const classSessions = 'class_sessions';
  static const bookings = 'bookings';
  static const announcements = 'announcements';
  static const announcementLog = 'announcement_log';
  static const notifications = 'notifications';
  static const videoReports = 'video_reports';
  static const measurements = 'measurements';
  static const memberStats = 'member_stats';
  static const leaderboards = 'leaderboards';
  static const exerciseNotes = 'exercise_notes';
  static const progressPhotos = 'progress_photos';
  static const feedback = 'feedback';
  static const staffDirectory = 'staff_directory';
  static const savedVideos = 'saved_videos';
  static const videoProgress = 'video_progress';
  static const config = 'config';
}

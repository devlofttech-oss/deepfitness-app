import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:deepfitness/admin/domain/plan_assignment.dart';
import 'package:deepfitness/core/models/base_fields.dart';
import 'package:deepfitness/core/models/completion_log.dart';
import 'package:deepfitness/core/models/event.dart';
import 'package:deepfitness/core/models/group_class.dart';
import 'package:deepfitness/core/models/exercise.dart';
import 'package:deepfitness/core/models/member.dart';
import 'package:deepfitness/core/models/workout_plan.dart';
import 'package:deepfitness/core/repositories/base_repository.dart';
import 'package:deepfitness/core/repositories/functions_failure.dart';
import 'package:deepfitness/core/repositories/repository_failure.dart';
import 'package:deepfitness/core/services/functions_provider.dart';
import 'package:deepfitness/features/auth/data/member_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final adminRepositoryProvider = Provider<AdminRepository>(
  (ref) => AdminRepository(
    ref.watch(firestoreProvider),
    ref.watch(functionsProvider),
  ),
);

/// Everything the dashboard writes.
///
/// It shares the models and the base repository with the app, so a change
/// to how a document is shaped reaches both at once. What it does not
/// share is permission: every write here is allowed only because the
/// caller's token carries the admin or trainer claim, and the rules — not
/// this class — are what enforce that.
class AdminRepository extends BaseRepository {
  const AdminRepository(super.firestore, this._functions);

  final FirebaseFunctions _functions;

  // ---------------------------------------------------------------- members

  /// The member roll, newest first.
  Future<Page<Member>> members({
    int limit = 25,
    DocumentSnapshot<Map<String, dynamic>>? startAfter,
  }) {
    return paginate<Member>(
      notDeleted(
        firestore.collection(Collections.members),
      ).orderBy('joinedAt', descending: true),
      map: (doc) => Member.fromFirestore(doc, null),
      limit: limit,
      startAfter: startAfter,
    );
  }

  /// One member's workout history, newest first.
  Future<Page<CompletionLog>> memberHistory(
    String memberId, {
    int limit = 50,
    DocumentSnapshot<Map<String, dynamic>>? startAfter,
  }) {
    return paginate<CompletionLog>(
      firestore
          .collection(Collections.completionLogs)
          .where('memberId', isEqualTo: memberId)
          .orderBy('completedAt', descending: true),
      map: (doc) => CompletionLog.fromFirestore(doc, null),
      limit: limit,
      startAfter: startAfter,
    );
  }

  /// Sets a member's membership window.
  ///
  /// Staff-only by the rules: this is exactly the pair of fields a member
  /// is forbidden from writing about themselves.
  Future<void> setMembership({
    required String memberId,
    required MembershipStatus status,
    DateTime? expiryDate,
  }) {
    return guard(() async {
      await firestore.collection(Collections.members).doc(memberId).update({
        'membershipStatus': status.name,
        if (expiryDate != null) 'expiryDate': Timestamp.fromDate(expiryDate),
        ...BaseFields.onUpdate(),
      });
    });
  }

  /// Changes a member's role.
  ///
  /// Goes through the `setUserRole` callable, never a document write: the
  /// role lives in a custom claim on the token, and a field in Firestore
  /// would be a copy the rules do not read.
  Future<void> setRole({required String uid, required UserRole role}) async {
    try {
      await _functions.httpsCallable('setUserRole').call<void>({
        'uid': uid,
        'role': role.name,
      });
    } on FirebaseFunctionsException catch (error) {
      throw RepositoryFailure(
        error.code == 'permission-denied'
            ? FailureKind.permissionDenied
            : FailureKind.unknown,
        error.message ?? 'Could not change that role.',
        cause: error,
      );
    }
  }

  // -------------------------------------------------------------- exercises

  Future<Page<Exercise>> exercises({
    int limit = 50,
    DocumentSnapshot<Map<String, dynamic>>? startAfter,
  }) {
    return paginate<Exercise>(
      notDeleted(firestore.collection(Collections.exercises)).orderBy('name'),
      map: (doc) => Exercise.fromFirestore(doc, null),
      limit: limit,
      startAfter: startAfter,
    );
  }

  Future<void> saveExercise(Exercise exercise, {required String authorId}) {
    return guard(() async {
      final collection = firestore.collection(Collections.exercises);
      if (exercise.id.isEmpty) {
        await collection.add({
          ...exercise.toFirestore(),
          ...BaseFields.onCreate(createdBy: authorId),
        });
      } else {
        await collection.doc(exercise.id).update({
          ...exercise.toFirestore(),
          ...BaseFields.onUpdate(),
        });
      }
    });
  }

  /// Soft delete. The exercise stops appearing in the library and every
  /// assignment that snapshotted it is untouched.
  Future<void> deleteExercise(String id) {
    return guard(() async {
      await firestore
          .collection(Collections.exercises)
          .doc(id)
          .update(BaseFields.onDelete());
    });
  }

  // ------------------------------------------------------------------ plans

  Future<Page<WorkoutPlan>> plans({
    int limit = 50,
    DocumentSnapshot<Map<String, dynamic>>? startAfter,
  }) {
    return paginate<WorkoutPlan>(
      notDeleted(
        firestore.collection(Collections.workoutPlans),
      ).orderBy('title'),
      map: (doc) => WorkoutPlan.fromFirestore(doc, null),
      limit: limit,
      startAfter: startAfter,
    );
  }

  Future<void> savePlan(WorkoutPlan plan, {required String authorId}) {
    return guard(() async {
      final collection = firestore.collection(Collections.workoutPlans);
      if (plan.id.isEmpty) {
        await collection.add({
          ...plan.toFirestore(),
          ...BaseFields.onCreate(createdBy: authorId),
        });
      } else {
        await collection.doc(plan.id).update({
          ...plan.toFirestore(),
          ...BaseFields.onUpdate(),
        });
      }
    });
  }

  Future<void> deletePlan(String id) {
    return guard(() async {
      await firestore
          .collection(Collections.workoutPlans)
          .doc(id)
          .update(BaseFields.onDelete());
    });
  }

  // ------------------------------------------------------------- assignment

  /// Assigns a plan to one or more members, snapshotting the exercises.
  ///
  /// The snapshot is the point: the assignment copies the details it
  /// needs, so renaming "Squat" in the library afterwards does not
  /// rewrite what a member has already done. Each member gets their own
  /// document and progress. Earlier assignments are left alone: a member
  /// may hold several active plans. At most [kMaxAssignMembers] at a time.
  Future<void> assignPlan({
    required WorkoutPlan plan,
    required List<Exercise> library,
    required List<String> memberIds,
    required String authorId,
  }) {
    return guard(() async {
      final List<Map<String, Object?>> documents;
      try {
        documents = assignmentDocuments(
          plan: plan,
          library: library,
          memberIds: memberIds,
          authorId: authorId,
        );
      } on ArgumentError catch (error) {
        throw RepositoryFailure(
          FailureKind.invalidInput,
          '${error.message}',
          cause: error,
        );
      }

      final collection = firestore.collection(Collections.assignedPlans);
      for (var start = 0; start < documents.length; start += 100) {
        final batch = firestore.batch();
        for (final data in documents.skip(start).take(100)) {
          batch.set(collection.doc(), data);
        }
        await batch.commit();
      }
    });
  }

  // ----------------------------------------------------------------- events

  /// Creates or edits an event.
  ///
  /// `endsAt` is always written: left blank, or not after the start, it
  /// becomes the start plus [kDefaultEventLength]. That is how events
  /// saved before `endsAt` existed pick it up on their next edit. The
  /// reminder offset is clamped to the allowed range.
  Future<void> saveEvent(Event event, {required String authorId}) {
    return guard(() async {
      final collection = firestore.collection(Collections.events);
      final starts = event.startsAt;
      final ends = starts == null
          ? null
          : (event.endsAt != null && event.endsAt!.isAfter(starts)
                ? event.endsAt!
                : starts.add(kDefaultEventLength));
      final data = {
        ...event.toFirestore(),
        if (starts != null) 'startsAt': Timestamp.fromDate(starts),
        if (ends != null) 'endsAt': Timestamp.fromDate(ends),
      };
      if (event.id.isEmpty) {
        await collection.add({
          ...data,
          ...BaseFields.onCreate(createdBy: authorId),
        });
      } else {
        await collection.doc(event.id).update({
          ...data,
          ...BaseFields.onUpdate(),
        });
      }
    });
  }

  // ---------------------------------------------------------------- classes

  /// Creates or edits a class in the library.
  Future<void> saveGroupClass({
    required GroupClass groupClass,
    required String authorId,
  }) {
    return guard(() async {
      final collection = firestore.collection(Collections.groupClasses);
      final data = {
        'title': groupClass.title,
        'description': groupClass.description,
        'videoProvider': groupClass.videoProvider.name,
        'videoId': groupClass.videoId,
        'thumbnailUrl': groupClass.thumbnailUrl,
        'durationMins': groupClass.durationMins,
        'instructor': groupClass.instructor,
      };

      if (groupClass.id.isEmpty) {
        await collection.add({
          ...data,
          ...BaseFields.onCreate(createdBy: authorId),
        });
      } else {
        await collection.doc(groupClass.id).update({
          ...data,
          ...BaseFields.onUpdate(),
        });
      }
    });
  }

  /// Cancels a session for everyone on it.
  ///
  /// Through the `cancelSession` callable: it cancels every booking and
  /// zeroes the counters in one transaction, promotes nobody, and tells
  /// each member. Returns how many bookings it cancelled.
  Future<int> cancelSession(String sessionId) async {
    try {
      final result = await _functions
          .httpsCallable('cancelSession')
          .call<Object?>({'sessionId': sessionId});
      final data = result.data;
      final cancelled = data is Map ? data['cancelled'] : null;
      return cancelled is num ? cancelled.toInt() : 0;
    } on FirebaseFunctionsException catch (error) {
      throw failureFromFunctions(
        error,
        fallback: 'Could not cancel that session.',
      );
    }
  }

  /// Takes one member off a session, promoting the head of the waitlist
  /// into a freed place, the same way a member's own cancel does.
  Future<void> removeMemberFromSession({
    required String sessionId,
    required String memberId,
  }) async {
    try {
      await _functions.httpsCallable('removeMemberFromSession').call<Object?>({
        'sessionId': sessionId,
        'memberId': memberId,
      });
    } on FirebaseFunctionsException catch (error) {
      throw failureFromFunctions(
        error,
        fallback: 'Could not remove that member.',
      );
    }
  }

  Future<void> saveClassSession({
    required String classId,
    required String instructor,
    required DateTime startsAt,
    required int capacity,
    required String authorId,
  }) {
    return guard(() async {
      // The title is copied on so pushes can name the class; a class with
      // no title still saves, and the push falls back to "your class".
      final parent = await firestore
          .collection(Collections.groupClasses)
          .doc(classId)
          .get();
      await firestore.collection(Collections.classSessions).add({
        'classId': classId,
        'classTitle': (parent.data()?['title'] as String?) ?? '',
        'status': 'scheduled',
        'instructor': instructor,
        'startsAt': Timestamp.fromDate(startsAt),
        'capacity': capacity,
        // Counters start at zero and only ever move inside a booking
        // transaction, so they are set here and never written again
        // from the dashboard.
        'bookedCount': 0,
        'waitlistCount': 0,
        ...BaseFields.onCreate(createdBy: authorId),
      });
    });
  }

  /// Everyone holding a place or a queue slot on one session.
  Future<Page<Map<String, dynamic>>> sessionBookings(
    String sessionId, {
    int limit = 100,
    DocumentSnapshot<Map<String, dynamic>>? startAfter,
  }) {
    return paginate<Map<String, dynamic>>(
      firestore
          .collection(Collections.bookings)
          .where('sessionId', isEqualTo: sessionId)
          .where('status', whereIn: ['booked', 'waitlisted'])
          .orderBy('position'),
      map: (doc) => {'id': doc.id, ...doc.data()},
      limit: limit,
      startAfter: startAfter,
    );
  }

  // ---------------------------------------------------------- announcements

  /// Sends a broadcast.
  ///
  /// Through the callable, never a document write: the client cannot
  /// reach the tokens, and the rules make `announcements` read-only so
  /// the mirror is written by the function with the Admin SDK.
  /// Sends through the `sendAnnouncement` callable.
  ///
  /// `audience` is `all`, `active`, `lapsed`, `session` (needs
  /// [sessionId]), `event` (needs [eventId]) or `manual` (needs
  /// [memberIds], at most 200). Only `all` appears in every member's
  /// notices list; the rest go to the chosen members' own inboxes.
  Future<void> sendAnnouncement({
    required String title,
    required String body,
    required String audience,
    String? sessionId,
    String? eventId,
    List<String> memberIds = const [],
  }) async {
    try {
      await _functions.httpsCallable('sendAnnouncement').call<void>({
        'title': title,
        'body': body,
        'audience': audience,
        'sessionId': ?sessionId,
        'eventId': ?eventId,
        if (memberIds.isNotEmpty) 'memberIds': memberIds,
      });
    } on FirebaseFunctionsException catch (error) {
      throw RepositoryFailure(
        error.code == 'permission-denied'
            ? FailureKind.permissionDenied
            : FailureKind.unknown,
        error.message ?? 'Could not send that announcement.',
        cause: error,
      );
    }
  }
}

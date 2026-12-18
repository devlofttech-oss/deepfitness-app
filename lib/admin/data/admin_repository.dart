import 'dart:convert';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:deepfitness/admin/domain/plan_assignment.dart';
import 'package:deepfitness/core/models/base_fields.dart';
import 'package:deepfitness/core/models/class_session.dart';
import 'package:deepfitness/core/models/completion_log.dart';
import 'package:deepfitness/core/models/event.dart';
import 'package:deepfitness/core/models/group_class.dart';
import 'package:deepfitness/core/models/gym_info.dart';
import 'package:deepfitness/core/models/exercise.dart';
import 'package:deepfitness/core/models/member.dart';
import 'package:deepfitness/core/models/muscle_group.dart';
import 'package:deepfitness/core/models/assigned_plan.dart';
import 'package:deepfitness/core/models/workout_plan.dart';
import 'package:deepfitness/core/models/workout_schedule.dart';
import 'package:deepfitness/core/repositories/base_repository.dart';
import 'package:deepfitness/core/repositories/functions_failure.dart';
import 'package:deepfitness/core/repositories/repository_failure.dart';
import 'package:deepfitness/core/services/auth_service.dart';
import 'package:deepfitness/core/services/functions_provider.dart';
import 'package:deepfitness/features/auth/data/member_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final adminRepositoryProvider = Provider<AdminRepository>(
  (ref) => AdminRepository(
    ref.watch(firestoreProvider),
    ref.watch(functionsProvider),
    staffUid: () => ref.read(firebaseAuthProvider).currentUser?.uid,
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
  const AdminRepository(super.firestore, this._functions, {this._staffUid});

  final FirebaseFunctions _functions;
  final String? Function()? _staffUid;

  /// The signed-in staff uid, stamped as `updatedBy` / `deletedBy` on
  /// every dashboard write.
  String? get _by => _staffUid?.call();

  // ---------------------------------------------------------------- members

  /// Formats an optional phone number to E.164 for Firebase Auth creation.
  ///
  /// Returns null when [raw] is blank. Throws [FormatException] when non-blank
  /// input cannot be parsed as a valid 10-digit national or E.164 number.
  static String? formatOptionalE164Phone(String? raw) {
    final trimmed = raw?.trim() ?? '';
    if (trimmed.isEmpty) return null;

    final cleaned = trimmed.replaceAll(RegExp(r'[\s\-\(\)]'), '');
    if (RegExp(r'^\+[1-9]\d{6,14}$').hasMatch(cleaned)) return cleaned;
    if (RegExp(r'^\d{10}$').hasMatch(cleaned)) return '+91$cleaned';
    if (RegExp(r'^0\d{10}$').hasMatch(cleaned)) {
      return '+91${cleaned.substring(1)}';
    }
    throw const FormatException('Invalid phone number');
  }

  /// Creates a Firebase Auth + Firestore member account via `createMember`
  /// so the member can sign in on Android or iOS with [email] and [password].
  ///
  /// [goal], [heightCm], and [weightKg] are the body step the member used to
  /// fill after login. [weightKg] is always kilograms. [preferredUnit] is only
  /// how the app displays that weight.
  Future<CreatedMemberResult> createMember({
    required String name,
    required String email,
    required String password,
    String? phone,
    DateTime? expiryDate,
    required String goal,
    required double heightCm,
    required double weightKg,
    required WeightUnit preferredUnit,
  }) async {
    final String? normalizedPhone;
    try {
      normalizedPhone = formatOptionalE164Phone(phone);
    } on FormatException {
      throw const RepositoryFailure(
        FailureKind.invalidInput,
        'Enter a valid mobile number (e.g. 9876543210 or +919876543210).',
      );
    }

    try {
      final result = await _functions
          .httpsCallable('createMember')
          .call<Object?>({
            'name': name.trim(),
            'email': email.trim(),
            'password': password,
            'phone': ?normalizedPhone,
            'goal': goal,
            'heightCm': heightCm,
            'weight': weightKg,
            'preferredUnit': preferredUnit.name,
          });

      final data = result.data;
      final map = data is Map ? data : const <Object?, Object?>{};
      final memberData = map['member'] is Map
          ? map['member'] as Map
          : const <Object?, Object?>{};
      final uid = (memberData['id'] ?? '').toString();
      final inviteText = (map['inviteText'] ?? '').toString();

      if (expiryDate != null && uid.isNotEmpty) {
        await setMembership(
          memberId: uid,
          status: MembershipStatus.active,
          expiryDate: expiryDate,
        );
      }

      return CreatedMemberResult(
        id: uid,
        email: email.trim(),
        password: password,
        name: name.trim(),
        inviteText: inviteText,
      );
    } on FirebaseFunctionsException catch (error) {
      throw failureFromFunctions(
        error,
        fallback: 'Could not create that member.',
      );
    }
  }

  /// Changes a member's sign-in email and/or password through
  /// `updateMemberLogin` (admins only). Blank values keep the current one.
  ///
  /// The password goes to Firebase Auth, which keeps only a hash: nothing
  /// stores it, so the caller shows it once and then it is gone. A new
  /// password signs the member out everywhere and, with
  /// [requirePasswordChange], asks them to choose their own next sign-in.
  Future<void> updateMemberLogin({
    required String uid,
    String? email,
    String? password,
    bool requirePasswordChange = true,
  }) async {
    final newEmail = email?.trim() ?? '';
    final newPassword = password ?? '';
    try {
      await _functions.httpsCallable('updateMemberLogin').call<Object?>({
        'uid': uid,
        if (newEmail.isNotEmpty) 'email': newEmail,
        if (newPassword.isNotEmpty) 'password': newPassword,
        'requirePasswordChange': requirePasswordChange,
      });
    } on FirebaseFunctionsException catch (error) {
      throw failureFromFunctions(
        error,
        fallback: 'Could not update the login.',
      );
    }
  }

  /// Permanently deletes a member account and all of their personal data
  /// through `deleteMember` (admins only).
  Future<void> deleteMember(String uid) async {
    try {
      await _functions.httpsCallable('deleteMember').call<Object?>({'uid': uid});
    } on FirebaseFunctionsException catch (error) {
      throw failureFromFunctions(
        error,
        fallback: 'Could not delete the member.',
      );
    }
  }

  /// The member roll, newest first.
  Future<Page<Member>> members({
    int limit = 25,
    DocumentSnapshot<Map<String, dynamic>>? startAfter,
  }) {
    return paginate<Member>(
      notDeleted(firestore.collection(Collections.members))
          .orderBy('joinedAt', descending: true),
      map: (doc) => Member.fromFirestore(doc, null),
      limit: limit,
      startAfter: startAfter,
    );
  }

  /// Trainers and admins, by name: the coaches a plan can be assigned
  /// under. Small enough to read whole; deleted staff are left out.
  Future<List<Member>> staff() {
    return guard(() async {
      final snapshot = await firestore
          .collection(Collections.members)
          .where('role', whereIn: [UserRole.trainer.name, UserRole.admin.name])
          .get();
      final staff = [
        for (final doc in snapshot.docs)
          if (Member.fromFirestore(doc, null) case final member
              when !member.base.isDeleted)
            member,
      ];
      staff.sort(
        (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
      );
      return staff;
    });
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
        ...BaseFields.onUpdate(by: _by),
      });
    });
  }

  /// Updates member or trainer profile details (admin-only in rules).
  Future<void> updateMemberProfile({
    required String uid,
    required String name,
    String? phone,
    double? heightCm,
    double? currentWeight,
    String? goal,
    String? planLabel,
    EmergencyContact? emergencyContact,
    String? trainerId,
    String? trainerName,
    String? whatsapp,
    String? bio,
    String? specialty,
    String? photoUrl,
  }) {
    final String? normalizedPhone;
    try {
      normalizedPhone = formatOptionalE164Phone(phone);
    } on FormatException {
      throw const RepositoryFailure(
        FailureKind.invalidInput,
        'Enter a valid mobile number (e.g. 9876543210 or +919876543210).',
      );
    }

    return guard(() async {
      await firestore.collection(Collections.members).doc(uid).update({
        'name': name.trim(),
        'phone': normalizedPhone,
        'heightCm': ?heightCm,
        'currentWeight': ?currentWeight,
        'goal': ?goal,
        if (planLabel != null)
          'planLabel': planLabel.trim().isEmpty ? null : planLabel.trim(),
        if (emergencyContact != null)
          'emergencyContact': emergencyContact.isEmpty
              ? null
              : emergencyContact.toMap(),
        if (trainerId != null)
          'trainerId': trainerId.isEmpty ? null : trainerId,
        if (trainerName != null)
          'trainerName': trainerName.trim().isEmpty ? null : trainerName.trim(),
        if (whatsapp != null)
          'whatsapp': whatsapp.trim().isEmpty ? null : whatsapp.trim(),
        if (bio != null) 'bio': bio.trim().isEmpty ? null : bio.trim(),
        if (specialty != null)
          'specialty': specialty.trim().isEmpty ? null : specialty.trim(),
        'photoUrl': ?photoUrl,
        ...BaseFields.onUpdate(by: _by),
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

  /// Puts a compressed photo and/or an MP4 into the Cloudflare R2 folders
  /// the animation pack already uses. Returns the public URLs to save on
  /// the exercise.
  Future<ExerciseMediaUpload> uploadExerciseMedia({
    Uint8List? imageJpeg,
    Uint8List? videoMp4,
  }) async {
    try {
      final result = await _functions
          .httpsCallable('uploadExerciseMedia')
          .call<Object?>({
            if (imageJpeg != null) 'imageBase64': base64Encode(imageJpeg),
            if (videoMp4 != null) 'videoBase64': base64Encode(videoMp4),
          });
      final data = result.data;
      final map = data is Map ? data : const <Object?, Object?>{};
      final poster = (map['posterUrl'] ?? '').toString();
      final video = (map['videoUrl'] ?? '').toString();
      return ExerciseMediaUpload(
        posterUrl: poster.isEmpty ? null : poster,
        videoUrl: video.isEmpty ? null : video,
      );
    } on FirebaseFunctionsException catch (error) {
      throw failureFromFunctions(
        error,
        fallback: 'Could not store that exercise file.',
      );
    }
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
          ...BaseFields.onUpdate(by: _by),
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
          .update(BaseFields.onDelete(by: _by));
    });
  }

  // ------------------------------------------------------------------ plans

  Future<Page<WorkoutPlan>> plans({
    int limit = 50,
    DocumentSnapshot<Map<String, dynamic>>? startAfter,
  }) {
    return paginate<WorkoutPlan>(
      notDeleted(firestore.collection(Collections.workoutPlans))
          .orderBy('title'),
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
          ...BaseFields.onUpdate(by: _by),
        });
      }
    });
  }

  Future<void> deletePlan(String id) {
    return guard(() async {
      await firestore
          .collection(Collections.workoutPlans)
          .doc(id)
          .update(BaseFields.onDelete(by: _by));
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
  ///
  /// [coachName] is who the member sees the plan as coming from ("Assigned
  /// by Coach Vinay"), which need not be the admin doing the assigning;
  /// [authorId] still records who did it. [coachId] is that coach's uid;
  /// it becomes each member's trainer. The block starts now and ends
  /// after `plan.weeks` weeks ([planEndsAt]).
  Future<void> assignPlan({
    required WorkoutPlan plan,
    required List<Exercise> library,
    required List<String> memberIds,
    required String authorId,
    String? coachName,
    String? coachId,
    DateTime? now,
    WorkoutSchedule? schedule,
    String? category,
  }) {
    return guard(() async {
      final startedAt = schedule?.startDate ?? now ?? DateTime.now();
      final endsAt = schedule?.endDate ?? planEndsAt(startedAt, plan.weeks);
      final List<Map<String, Object?>> documents;
      try {
        documents = assignmentDocuments(
          plan: plan,
          library: library,
          memberIds: memberIds,
          authorId: authorId,
          assignedByName: coachName?.trim(),
          coachId: coachId,
          startedAt: startedAt,
          endsAt: endsAt,
          schedule: schedule,
          category: category,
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

  /// Writes a new exercise list onto a plan this member already has.
  ///
  /// [resetProgress] sends them back to the first exercise. An edit that
  /// only changes sets or order keeps their place, clamped to the new list.
  Future<void> updateAssignedPlan({
    required AssignedPlan current,
    required WorkoutPlan edited,
    required List<Exercise> library,
    bool resetProgress = false,
    WorkoutSchedule? schedule,
    bool clearSchedule = false,
    String? category,
  }) {
    return guard(() async {
      final exercises = exercisesForAssignmentUpdate(
        edited: edited,
        library: library,
        previous: current.exercises,
      );
      if (exercises.isEmpty) {
        throw const RepositoryFailure(
          FailureKind.invalidInput,
          'That plan has no exercises left to save.',
        );
      }
      final index = resetProgress
          ? 0
          : current.currentIndex.clamp(0, exercises.length).toInt();
      final effectiveCategory = (category ?? edited.category).trim();
      await firestore
          .collection(Collections.assignedPlans)
          .doc(current.id)
          .update({
            'title': edited.title.trim().isEmpty
                ? current.title
                : edited.title.trim(),
            if (effectiveCategory.isNotEmpty) 'category': effectiveCategory,
            'weeks': edited.weeks < 1 ? 1 : edited.weeks,
            'exercises': [
              for (final exercise in exercises) exercise.toMap(),
            ],
            'currentIndex': index,
            if (schedule != null) ...{
              'schedule': schedule.toMap(),
              'startedAt': Timestamp.fromDate(schedule.startDate),
              'endsAt': Timestamp.fromDate(schedule.endDate),
            } else if (clearSchedule) ...{
              'schedule': FieldValue.delete(),
            },
            ...BaseFields.onUpdate(by: _by),
          });
    });
  }

  /// The picture on the member home card. Empty removes it and the app
  /// shows the built-in card again. Merged so the rest of `config/app` stays.
  Future<void> saveHomeBanner(String? url) {
    return guard(() async {
      final trimmed = url?.trim() ?? '';
      await firestore.collection(Collections.config).doc('app').set({
        'homeBannerUrl': trimmed.isEmpty ? FieldValue.delete() : trimmed,
        ...BaseFields.onUpdate(by: _by),
      }, SetOptions(merge: true));
    });
  }

  /// Updates gym profile, description, contact info, and opening hours in `config/gym`.
  Future<void> saveGymInfo(GymInfo info) {
    return guard(() async {
      await firestore.collection(Collections.config).doc('gym').set({
        ...info.toFirestore(),
        ...BaseFields.onUpdate(by: _by),
      }, SetOptions(merge: true));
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
          ...BaseFields.onUpdate(by: _by),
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
        'category': groupClass.category,
        'level': groupClass.level,
        'published': groupClass.published,
      };

      if (groupClass.id.isEmpty) {
        await collection.add({
          ...data,
          ...BaseFields.onCreate(createdBy: authorId),
        });
      } else {
        await collection.doc(groupClass.id).update({
          ...data,
          ...BaseFields.onUpdate(by: _by),
        });
        await _refreshUpcomingSessions(groupClass);
      }
    });
  }

  /// Copies a class's edited title, category, level and length onto its
  /// sessions that have not started yet.
  ///
  /// Each session holds its own copy from when it was scheduled, and the app
  /// prefers that copy, so without this a re-categorised class would keep
  /// showing the old tag on the timetable. Past sessions keep what they were
  /// run as. The booking counters are never touched (the rules forbid it).
  Future<void> _refreshUpcomingSessions(GroupClass groupClass) async {
    final upcoming = await firestore
        .collection(Collections.classSessions)
        .where('classId', isEqualTo: groupClass.id)
        .where('deletedAt', isNull: true)
        .where('startsAt', isGreaterThanOrEqualTo: Timestamp.now())
        .get();
    if (upcoming.docs.isEmpty) return;

    final changes = {
      'classTitle': groupClass.title,
      'category': groupClass.category,
      'level': groupClass.level,
      'durationMins': groupClass.durationMins,
    };
    // 500 writes per batch is Firestore's limit.
    for (var start = 0; start < upcoming.docs.length; start += 450) {
      final batch = firestore.batch();
      for (final doc in upcoming.docs.skip(start).take(450)) {
        final current = doc.data();
        final stale = changes.entries.any((e) => current[e.key] != e.value);
        if (!stale) continue;
        batch.update(doc.reference, {
          ...changes,
          ...BaseFields.onUpdate(by: _by),
        });
      }
      await batch.commit();
    }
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
    String? id,
    required String classId,
    required String instructor,
    required DateTime startsAt,
    required int capacity,
    required String authorId,
    int reminderMinutesBefore = kDefaultClassReminderMinutes,
    bool published = true,
  }) {
    return guard(() async {
      // The title is copied on so pushes can name the class; a class with
      // no title still saves, and the push falls back to "your class".
      final parent = await firestore
          .collection(Collections.groupClasses)
          .doc(classId)
          .get();
      final parentData = parent.data();
      final common = {
        'classTitle': (parentData?['title'] as String?) ?? '',
        'category': (parentData?['category'] as String?) ?? '',
        'level': (parentData?['level'] as String?) ?? '',
        'durationMins': readInt(parentData?['durationMins'], 0),
        'instructor': instructor,
        'startsAt': Timestamp.fromDate(startsAt),
        'capacity': capacity,
        'reminderMinutesBefore': reminderMinutesBefore,
        'published': published,
      };
      if (id != null && id.isNotEmpty) {
        // Counters are never included on updates (firestore.rules enforces countersUntouched).
        await firestore.collection(Collections.classSessions).doc(id).update({
          ...common,
          ...BaseFields.onUpdate(by: _by),
        });
        return;
      }
      await firestore.collection(Collections.classSessions).add({
        'classId': classId,
        ...common,
        'status': 'scheduled',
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

  /// Sends a broadcast through the `sendAnnouncement` callable, never a
  /// document write: the client cannot reach the tokens, and the rules
  /// make `announcements` read-only.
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

  // ------------------------------------------------------- plan duplicate

  /// Copies a plan as `Copy of …`, with no assignments.
  ///
  /// Read fresh from Firestore rather than from the screen's copy, and the
  /// library defaults for its exercises are read with it so a plan saved
  /// before items existed copies with its sets and reps filled in.
  Future<void> duplicatePlan(String planId, {required String authorId}) {
    return guard(() async {
      final snapshot = await firestore
          .collection(Collections.workoutPlans)
          .doc(planId)
          .get();
      if (!snapshot.exists) {
        throw const RepositoryFailure(
          FailureKind.notFound,
          'That plan no longer exists.',
        );
      }
      final plan = WorkoutPlan.fromFirestore(snapshot, null);

      final library = <Exercise>[];
      for (final id in plan.exerciseRefs.toSet()) {
        final exercise = await firestore
            .collection(Collections.exercises)
            .doc(id)
            .get();
        if (exercise.exists) {
          library.add(Exercise.fromFirestore(exercise, null));
        }
      }

      final copy = duplicatePlanFrom(plan: plan, library: library);
      await firestore.collection(Collections.workoutPlans).add({
        ...copy.toFirestore(),
        ...BaseFields.onCreate(createdBy: authorId),
      });
    });
  }

  // ---------------------------------------------------------- muscle groups

  /// The managed muscle groups, live, in picker order. A short list, so it
  /// is sorted on the device rather than needing a composite index.
  Stream<List<MuscleGroup>> watchMuscleGroups() {
    return notDeleted(firestore.collection(Collections.muscleGroups))
        .limit(200)
        .snapshots()
        .map(
          (snapshot) => sortMuscleGroups(
            snapshot.docs.map((doc) => MuscleGroup.fromFirestore(doc, null)),
          ),
        );
  }

  /// Creates a workout category / muscle group, or updates one.
  Future<void> saveMuscleGroup({
    String? id,
    required String name,
    String description = '',
    int sortOrder = 0,
  }) {
    return guard(() async {
      final collection = firestore.collection(Collections.muscleGroups);
      final cleanDesc = description.trim();
      final data = <String, Object?>{
        'name': name.trim(),
        'sortOrder': sortOrder,
        'description': cleanDesc,
      };
      if (id == null || id.isEmpty) {
        await collection.add({...data, ...BaseFields.onCreate(createdBy: _by)});
      } else {
        await collection.doc(id).update({
          ...data,
          ...BaseFields.onUpdate(by: _by),
        });
      }
    });
  }

  /// Adds any missing standard categories from [kDefaultWorkoutCategories].
  Future<int> seedDefaultCategories(List<MuscleGroup> existing) {
    return guard(() async {
      final have = {
        for (final g in existing) g.name.trim().toLowerCase(),
      };
      final missing = [
        for (final name in kDefaultWorkoutCategories)
          if (!have.contains(name.toLowerCase())) name,
      ];
      if (missing.isEmpty) return 0;
      var order = existing.isEmpty
          ? 0
          : existing.map((g) => g.sortOrder).reduce((a, b) => a > b ? a : b) +
                1;
      final collection = firestore.collection(Collections.muscleGroups);
      final batch = firestore.batch();
      for (final name in missing) {
        batch.set(collection.doc(), {
          'name': name,
          'sortOrder': order++,
          'description': '',
          ...BaseFields.onCreate(createdBy: _by),
        });
      }
      await batch.commit();
      return missing.length;
    });
  }

  // ----------------------------------------------------- delete and restore

  /// Soft-deletes any staff-managed document: it leaves the lists and can
  /// be restored. Nothing on the dashboard hard-deletes.
  Future<void> softDelete(String collection, String id) {
    return guard(() async {
      await firestore
          .collection(collection)
          .doc(id)
          .update(BaseFields.onDelete(by: _by));
    });
  }

  /// Brings a soft-deleted document back into the lists.
  Future<void> restore(String collection, String id) {
    return guard(() async {
      await firestore
          .collection(collection)
          .doc(id)
          .update(BaseFields.onRestore(by: _by));
    });
  }

  /// Soft-deleted documents in [collection], most recently deleted first.
  ///
  /// `deletedAt > 0` selects them: live documents hold `deletedAt: null`,
  /// which a range filter never matches.
  Future<Page<DeletedItem>> deleted(
    String collection, {
    int limit = 50,
    DocumentSnapshot<Map<String, dynamic>>? startAfter,
  }) {
    return paginate<DeletedItem>(
      firestore
          .collection(collection)
          .where('deletedAt', isGreaterThan: Timestamp(0, 0))
          .orderBy('deletedAt', descending: true),
      map: DeletedItem.fromDoc,
      limit: limit,
      startAfter: startAfter,
    );
  }

  // ------------------------------------------------------------ event RSVPs

  /// Who is going to an event, with names, first [limit].
  Future<List<EventRsvpRow>> eventRsvps(String eventId, {int limit = 50}) {
    return guard(() async {
      final rsvps = await firestore
          .collection(Collections.eventRsvps)
          .where('eventId', isEqualTo: eventId)
          .limit(limit)
          .get();

      return Future.wait(
        rsvps.docs.map((doc) async {
          final memberId = (doc.data()['memberId'] as String?) ?? '';
          final member = memberId.isEmpty
              ? null
              : await firestore
                    .collection(Collections.members)
                    .doc(memberId)
                    .get();
          return EventRsvpRow(
            rsvpId: doc.id,
            memberId: memberId,
            name: (member?.data()?['name'] as String?) ?? '',
          );
        }),
      );
    });
  }

  /// Takes a member off an event's list. Staff may delete an RSVP at any
  /// time, before or after the start.
  Future<void> removeRsvp(String rsvpId) {
    return guard(() async {
      await firestore.collection(Collections.eventRsvps).doc(rsvpId).delete();
    });
  }

  // ---------------------------------------------------------- member detail

  Future<Member?> member(String uid) {
    return guard(() async {
      final snapshot = await firestore
          .collection(Collections.members)
          .doc(uid)
          .get();
      return snapshot.exists ? Member.fromFirestore(snapshot, null) : null;
    });
  }

  /// A member's assignments, newest first, active and finished.
  Future<List<AssignedPlan>> assignedPlansFor(String memberId) {
    return guard(() async {
      final snapshot = await notDeleted(
        firestore
            .collection(Collections.assignedPlans)
            .where('memberId', isEqualTo: memberId),
      ).orderBy('assignedAt', descending: true).limit(50).get();
      return snapshot.docs
          .map((doc) => AssignedPlan.fromFirestore(doc, null))
          .toList(growable: false);
    });
  }
}

/// One soft-deleted document, for the Deleted list.
class DeletedItem {
  const DeletedItem({required this.id, required this.label, this.deletedAt});

  factory DeletedItem.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final data = doc.data() ?? const <String, dynamic>{};
    final label = data['title'] ?? data['name'];
    return DeletedItem(
      id: doc.id,
      label: label is String && label.isNotEmpty ? label : doc.id,
      deletedAt: readTimestamp(data['deletedAt']),
    );
  }

  final String id;
  final String label;
  final DateTime? deletedAt;
}

/// One member on an event's list.
class EventRsvpRow {
  const EventRsvpRow({
    required this.rsvpId,
    required this.memberId,
    required this.name,
  });

  final String rsvpId;
  final String memberId;
  final String name;
}

/// One send from the dashboard, as `sendAnnouncement` recorded it.
class SentNotice {
  const SentNotice({
    required this.id,
    required this.title,
    required this.body,
    required this.audience,
    required this.sentBy,
    this.sentAt,
    this.recipients,
    this.delivered,
    this.topicSent,
  });

  factory SentNotice.fromMap(String id, Map<String, dynamic> data) {
    final stats = (data['deliveryStats'] as Map?) ?? const {};
    int? asInt(Object? value) => value is num ? value.toInt() : null;
    return SentNotice(
      id: id,
      title: (data['title'] as String?) ?? '',
      body: (data['body'] as String?) ?? '',
      audience: (data['audience'] as String?) ?? 'all',
      sentBy: (data['sentBy'] as String?) ?? '',
      sentAt: readTimestamp(data['sentAt']),
      recipients: asInt(stats['recipients']),
      delivered: asInt(stats['delivered']),
      topicSent: stats['topicSent'] as bool?,
    );
  }

  final String id;
  final String title;
  final String body;
  final String audience;
  final String sentBy;
  final DateTime? sentAt;

  /// Members the send was addressed to; null for an all-members send.
  final int? recipients;

  /// Devices the push reached; null for an all-members send.
  final int? delivered;

  /// Whether the all-members topic send went out; null for a segment.
  final bool? topicSent;
}

extension SentNotices on AdminRepository {
  /// The newest sends first, every audience.
  Future<List<SentNotice>> sentNotices({int limit = 50}) {
    return guard(() async {
      final snapshot = await firestore
          .collection(Collections.announcementLog)
          .orderBy('sentAt', descending: true)
          .limit(limit)
          .get();
      return [
        for (final doc in snapshot.docs) SentNotice.fromMap(doc.id, doc.data()),
      ];
    });
  }
}

/// Public Cloudflare URLs for one admin exercise upload.
class ExerciseMediaUpload {
  const ExerciseMediaUpload({this.posterUrl, this.videoUrl});

  final String? posterUrl;
  final String? videoUrl;
}

/// Result returned when staff provisions a new member login.
class CreatedMemberResult {
  const CreatedMemberResult({
    required this.id,
    required this.email,
    required this.password,
    required this.name,
    this.inviteText = '',
  });

  final String id;
  final String email;
  final String password;
  final String name;
  final String inviteText;
}

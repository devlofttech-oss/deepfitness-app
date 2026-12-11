import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:deepfitness/core/models/base_fields.dart';
import 'package:deepfitness/core/models/member.dart';
import 'package:deepfitness/core/repositories/base_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final firestoreProvider = Provider<FirebaseFirestore>(
  (ref) => FirebaseFirestore.instance,
);

final memberRepositoryProvider = Provider<MemberRepository>(
  (ref) => MemberRepository(ref.watch(firestoreProvider)),
);

/// Reads and writes the `members` collection, keyed by Firebase UID.
class MemberRepository extends BaseRepository {
  const MemberRepository(super.firestore);

  CollectionReference<Member> get _collection => firestore
      .collection(Collections.members)
      .withConverter<Member>(
        fromFirestore: Member.fromFirestore,
        toFirestore: (member, _) => member.toProfileUpdate(),
      );

  /// The member document, or null when there is none.
  ///
  /// Members are created by an admin, so a null here means the account was
  /// never provisioned (or was deleted), and the session is ended.
  Future<Member?> find(String uid) {
    return guard(() async {
      final snapshot = await _collection.doc(uid).get();
      final member = snapshot.data();
      if (member == null || member.base.isDeleted) return null;
      return member;
    });
  }

  /// Watches the member document, so a membership lapsing or being renewed
  /// by staff reaches the app without a restart.
  Stream<Member?> watch(String uid) {
    return _collection.doc(uid).snapshots().map((snapshot) {
      final member = snapshot.data();
      if (member == null || member.base.isDeleted) return null;
      return member;
    });
  }

  /// Clears the first-sign-in flag once the password has been replaced.
  /// The rules let a member set it to false only.
  Future<void> clearMustChangePassword(String uid) {
    return guard(() async {
      await firestore.collection(Collections.members).doc(uid).update({
        'mustChangePassword': false,
        ...BaseFields.onUpdate(),
      });
    });
  }

  /// Updates only the member's profile photo URL (the single profile field
  /// members are allowed to edit after onboarding).
  Future<void> updatePhotoUrl({
    required String uid,
    required String photoUrl,
  }) {
    return guard(() async {
      await firestore.collection(Collections.members).doc(uid).update({
        'photoUrl': photoUrl,
        ...BaseFields.onUpdate(),
      });
    }, operation: 'update_profile_photo');
  }

  /// Saves the profile fields a member may change about themselves.
  Future<void> updateProfile({
    required String uid,
    required String name,
    String? phone,
    String? email,
    String? photoUrl,
    String? goal,
    double? heightCm,
    double? currentWeight,
    EmergencyContact? emergencyContact,
  }) {
    return guard(() async {
      await firestore.collection(Collections.members).doc(uid).update({
        'name': name.trim(),
        'phone': ?phone,
        'email': ?email,
        'photoUrl': ?photoUrl,
        'goal': ?goal,
        'heightCm': ?heightCm,
        'currentWeight': ?currentWeight,
        if (emergencyContact != null)
          'emergencyContact': emergencyContact.isEmpty
              ? null
              : emergencyContact.toMap(),
        ...BaseFields.onUpdate(),
      });
    });
  }

  /// Saves the first-login body & goal step (`body_goal_screen`), updating
  /// the existing member document and optionally writing an initial weight log.
  Future<void> completeBodyProfile({
    required String uid,
    required String goal,
    required double heightCm,
    required double currentWeight,
    WeightUnit preferredUnit = WeightUnit.kg,
  }) {
    return guard(() async {
      final batch = firestore.batch();
      final memberRef = firestore.collection(Collections.members).doc(uid);
      batch.update(memberRef, {
        'goal': goal,
        'heightCm': heightCm,
        'currentWeight': currentWeight,
        'preferredUnit': preferredUnit.name,
        'profileCompletedAt': FieldValue.serverTimestamp(),
        ...BaseFields.onUpdate(),
      });
      if (currentWeight > 0) {
        final measurementRef =
            firestore.collection(Collections.measurements).doc();
        batch.set(measurementRef, {
          'memberId': uid,
          'weight': currentWeight,
          'notes': 'Starting weight',
          'measuredAt': FieldValue.serverTimestamp(),
          ...BaseFields.onCreate(createdBy: uid),
        });
      }
      await batch.commit();
    });
  }

  /// Updates the member's legacy push toggle and keeps [notificationPrefs]
  /// aligned with it.
  Future<void> setNotificationsEnabled({
    required String uid,
    required bool enabled,
  }) {
    return guard(() async {
      await firestore.collection(Collections.members).doc(uid).update({
        'notificationsEnabled': enabled,
        'notificationPrefs': NotificationPrefs(
          reminders: enabled,
          announcements: enabled,
          leaderboard: enabled,
        ).toMap(),
        ...BaseFields.onUpdate(),
      });
    });
  }

  /// Updates the three per-category notification toggles in Settings.
  Future<void> setNotificationPrefs({
    required String uid,
    required NotificationPrefs prefs,
  }) {
    return guard(() async {
      await firestore.collection(Collections.members).doc(uid).update({
        'notificationPrefs': prefs.toMap(),
        'notificationsEnabled': prefs.anyEnabled,
        ...BaseFields.onUpdate(),
      });
    });
  }

  /// Updates the member's appearance theme (`light` / `dark` / `system`).
  Future<void> setThemeMode({
    required String uid,
    required AppThemeMode themeMode,
  }) {
    return guard(() async {
      await firestore.collection(Collections.members).doc(uid).update({
        'themeMode': themeMode.name,
        ...BaseFields.onUpdate(),
      });
    });
  }

  /// Updates the member's preferred weight display unit (`kg` / `lb`).
  Future<void> setPreferredUnit({
    required String uid,
    required WeightUnit unit,
  }) {
    return guard(() async {
      await firestore.collection(Collections.members).doc(uid).update({
        'preferredUnit': unit.name,
        ...BaseFields.onUpdate(),
      });
    });
  }

  /// Opts the member in or out of appearing on the gym leaderboard.
  Future<void> setShowOnLeaderboard({
    required String uid,
    required bool show,
  }) {
    return guard(() async {
      await firestore.collection(Collections.members).doc(uid).update({
        'showOnLeaderboard': show,
        ...BaseFields.onUpdate(),
      });
    });
  }
}

import 'dart:async';
import 'dart:typed_data';

import 'package:deepfitness/core/models/member.dart';
import 'package:deepfitness/core/repositories/repository_failure.dart';
import 'package:deepfitness/core/services/auth_service.dart';
import 'package:deepfitness/core/services/storage_service.dart';
import 'package:deepfitness/features/auth/application/auth_controller.dart';
import 'package:deepfitness/features/auth/data/member_repository.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class ProfileSaveResult {
  const ProfileSaveResult({
    required this.saved,
    this.emailVerificationSent = false,
    this.needsReauth = false,
  });

  final bool saved;
  final bool emailVerificationSent;
  final bool needsReauth;
}

final profileControllerProvider =
    AsyncNotifierProvider<ProfileController, void>(ProfileController.new);

/// Saves the fields a member may change about themselves.
///
/// Nothing here can touch membership status or expiry: those are staff
/// owned, the rules reject them, and the model's update map leaves them out.
class ProfileController extends AsyncNotifier<void> {
  @override
  FutureOr<void> build() {}

  /// Uploads and saves the member's profile picture only.
  ///
  /// Identity and body profile fields are staff-managed and blocked from
  /// member edits in `firestore.rules`.
  Future<bool> savePhoto(Uint8List photoBytes) async {
    final session = ref.read(authControllerProvider).value;
    final authService = ref.read(authServiceProvider);
    final user = session?.user ?? authService.currentUser;
    final uid = user?.uid;
    if (uid == null) return false;

    state = const AsyncLoading();
    try {
      final photoUrl = await ref
          .read(storageServiceProvider)
          .uploadProfilePhoto(uid: uid, bytes: photoBytes);
      await ref
          .read(memberRepositoryProvider)
          .updatePhotoUrl(uid: uid, photoUrl: photoUrl);
      state = const AsyncData(null);
      return true;
    } on RepositoryFailure catch (failure, stackTrace) {
      state = AsyncError(failure, stackTrace);
      return false;
    }
  }

  /// Clears any stale error state when opening the profile screen.
  void clearError() {
    if (state.hasError) state = const AsyncData(null);
  }

  /// Saves the profile and refreshes the session so the new name and photo
  /// appear everywhere at once.
  Future<ProfileSaveResult> save({
    required String name,
    String? phone,
    String? email,
    Uint8List? photoBytes,
    String? currentPassword,
    String? goal,
    double? heightCm,
    double? currentWeight,
    EmergencyContact? emergencyContact,
  }) async {
    final session = ref.read(authControllerProvider).value;
    final authService = ref.read(authServiceProvider);
    final user = session?.user ?? authService.currentUser;
    final uid = user?.uid;
    if (uid == null) return const ProfileSaveResult(saved: false);

    state = const AsyncLoading();

    try {
      final trimmedName = name.trim();
      final trimmedEmail = email?.trim();
      final authEmail = user?.email?.trim() ?? '';
      var emailVerificationSent = false;
      var firestoreEmail = trimmedEmail;

      if (trimmedEmail != null &&
          trimmedEmail.isNotEmpty &&
          authService.hasPasswordProvider &&
          trimmedEmail.toLowerCase() != authEmail.toLowerCase()) {
        await authService.updateEmailWithVerification(
          newEmail: trimmedEmail,
          currentPassword: currentPassword,
        );
        emailVerificationSent = true;
        // Keep Firestore synced to the verified Auth email until the member
        // confirms the verification link.
        firestoreEmail = authEmail.isEmpty ? session?.member?.email : authEmail;
      }

      // The photo goes up first: if the upload fails there is no point
      // writing a document that points at a file which does not exist.
      String? photoUrl;
      if (photoBytes != null) {
        photoUrl = await ref
            .read(storageServiceProvider)
            .uploadProfilePhoto(uid: uid, bytes: photoBytes);
      }

      await ref
          .read(memberRepositoryProvider)
          .updateProfile(
            uid: uid,
            name: trimmedName,
            phone: phone,
            email: firestoreEmail,
            photoUrl: photoUrl,
            goal: goal,
            heightCm: heightCm,
            currentWeight: currentWeight,
            emergencyContact: emergencyContact,
          );

      await authService.updateDisplayName(trimmedName);

      ref.invalidate(authControllerProvider);
      state = const AsyncData(null);
      return ProfileSaveResult(
        saved: true,
        emailVerificationSent: emailVerificationSent,
      );
    } on RepositoryFailure catch (failure, stackTrace) {
      final cause = failure.cause;
      final needsReauth =
          cause is FirebaseAuthException &&
          cause.code == 'requires-recent-login';
      state = AsyncError(failure, stackTrace);
      return ProfileSaveResult(saved: false, needsReauth: needsReauth);
    }
  }

  /// Toggles push notifications on the member document.
  Future<bool> setNotificationsEnabled(bool enabled) async {
    final uid = ref.read(authControllerProvider).value?.user?.uid;
    if (uid == null) return false;

    try {
      await ref
          .read(memberRepositoryProvider)
          .setNotificationsEnabled(uid: uid, enabled: enabled);
      return true;
    } on RepositoryFailure catch (failure, stackTrace) {
      state = AsyncError(failure, stackTrace);
      return false;
    }
  }
}

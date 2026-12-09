import 'package:deepfitness/core/models/member.dart';
import 'package:deepfitness/core/repositories/repository_failure.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final firebaseAuthProvider = Provider<FirebaseAuth>(
  (ref) => FirebaseAuth.instance,
);

final authServiceProvider = Provider<AuthService>(
  (ref) => AuthService(ref.watch(firebaseAuthProvider)),
);

/// Firebase Authentication, wrapped so the rest of the app never imports the
/// SDK directly and every error arrives as a [RepositoryFailure].
class AuthService {
  const AuthService(this._auth);

  final FirebaseAuth _auth;

  User? get currentUser => _auth.currentUser;

  Stream<User?> get authStateChanges => _auth.authStateChanges();

  /// Fires on sign-in, sign-out, and ID token refresh/revocation.
  Stream<User?> get idTokenChanges => _auth.idTokenChanges();

  /// Whether the server says the saved sign-in no longer works.
  ///
  /// Asked once as the app opens. A sign-in whose account was deleted
  /// (from another phone, or by the gym), disabled, or whose refresh token
  /// was revoked otherwise looks signed in on the device, and Firestore
  /// then retries its reads forever with a token that is always refused:
  /// the app never gets past the splash. With no network the answer is
  /// "still fine", so the app keeps opening offline.
  Future<bool> savedSessionIsDead() async {
    final user = _auth.currentUser;
    if (user == null) return false;
    try {
      await user.reload();
      return false;
    } on FirebaseAuthException catch (error) {
      return sessionErrorIsFatal(error.code, error.message);
    } on FirebaseException catch (error) {
      return sessionErrorIsFatal(error.code, error.message);
    }
  }

  /// Whether an error from checking the saved sign-in means it is gone for
  /// good, rather than that the check could not be made right now.
  static bool sessionErrorIsFatal(String code, String? message) {
    const transient = {
      'network-request-failed',
      'too-many-requests',
      'unavailable',
      'deadline-exceeded',
    };
    if (transient.contains(code)) return false;
    final text = (message ?? '').toLowerCase();
    if (text.contains('network') || text.contains('timeout')) return false;
    return true;
  }

  bool get hasPasswordProvider =>
      _auth.currentUser?.providerData.any(
        (info) => info.providerId == 'password',
      ) ??
      false;

  /// The role from the token's custom claim.
  ///
  /// [refresh] forces a token refresh, which is needed right after a role is
  /// changed by the `setUserRole` function: the cached token still carries
  /// the old claim until it is re-fetched.
  Future<UserRole?> currentRole({bool refresh = false}) async {
    final user = _auth.currentUser;
    if (user == null) return null;
    try {
      final token = await user.getIdTokenResult(refresh);
      final claim = token.claims?['role'];
      if (claim == null) return null;
      return UserRole.fromClaim(claim);
    } on FirebaseAuthException catch (error) {
      throw RepositoryFailure.fromAuth(error);
    }
  }

  /// Email and password sign-in.
  Future<UserCredential> signInWithEmail({
    required String email,
    required String password,
  }) async {
    try {
      return await _auth.signInWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
    } on FirebaseAuthException catch (error) {
      throw RepositoryFailure.fromAuth(error);
    }
  }

  /// Replaces the password, confirming the current one first.
  ///
  /// Re-authenticating every time, rather than only on a
  /// `requires-recent-login` error, means a member who signed in days ago
  /// and is only now asked to change it does not hit that error at all.
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    final user = _auth.currentUser;
    final email = user?.email;
    if (user == null || email == null) return;
    try {
      await user.reauthenticateWithCredential(
        EmailAuthProvider.credential(email: email, password: currentPassword),
      );
      await user.updatePassword(newPassword);
    } on FirebaseAuthException catch (error) {
      throw RepositoryFailure.fromAuth(error);
    }
  }

  Future<void> sendPasswordReset(String email) async {
    try {
      await _auth.sendPasswordResetEmail(email: email.trim());
    } on FirebaseAuthException catch (error) {
      throw RepositoryFailure.fromAuth(error);
    }
  }

  Future<void> updateDisplayName(String name) async {
    final user = _auth.currentUser;
    if (user == null) return;
    try {
      await user.updateDisplayName(name.trim());
    } on FirebaseAuthException catch (error) {
      throw RepositoryFailure.fromAuth(error);
    }
  }

  /// Sends a verification link to [newEmail] so Firebase Auth updates the
  /// account email once confirmed. Reauthenticates first if [currentPassword]
  /// is supplied when Firebase requires a recent sign-in.
  Future<void> updateEmailWithVerification({
    required String newEmail,
    String? currentPassword,
  }) async {
    final user = _auth.currentUser;
    if (user == null) return;
    final trimmed = newEmail.trim();
    try {
      await user.verifyBeforeUpdateEmail(trimmed);
    } on FirebaseAuthException catch (error) {
      if (error.code == 'requires-recent-login' &&
          currentPassword != null &&
          currentPassword.isNotEmpty &&
          user.email != null) {
        try {
          await user.reauthenticateWithCredential(
            EmailAuthProvider.credential(
              email: user.email!,
              password: currentPassword,
            ),
          );
          await user.verifyBeforeUpdateEmail(trimmed);
          return;
        } on FirebaseAuthException catch (retryError) {
          throw RepositoryFailure.fromAuth(retryError);
        }
      }
      throw RepositoryFailure.fromAuth(error);
    }
  }

  Future<void> signOut() => _auth.signOut();
}

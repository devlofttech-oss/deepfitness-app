import 'dart:async';

import 'package:deepfitness/core/models/member.dart';
import 'package:deepfitness/core/repositories/repository_failure.dart';
import 'package:deepfitness/core/services/auth_service.dart';
import 'package:deepfitness/core/services/messaging_service.dart';
import 'package:deepfitness/features/auth/data/member_repository.dart';
import 'package:deepfitness/features/events/presentation/events_controller.dart';
import 'package:deepfitness/features/group_classes/presentation/classes_controller.dart';
import 'package:deepfitness/features/notifications/presentation/announcements_controller.dart';
import 'package:deepfitness/features/workout_plan/application/assigned_plan_controller.dart';
import 'package:deepfitness/features/workout_report/presentation/report_controller.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Only administrator accounts are permitted on the web portal.
bool isWebPortalRoleAllowed(UserRole role) => role == UserRole.admin;

/// Overridable platform flag so tests can exercise web-only access rules.
final isWebPlatformProvider = Provider<bool>((ref) => kIsWeb);

/// Set when a non-admin attempts to access the web portal so SignInScreen can
/// show the Play Store notice popup once back on `/sign-in`.
final webLoginDeniedProvider = NotifierProvider<WebLoginDeniedNotifier, bool>(
  WebLoginDeniedNotifier.new,
);

class WebLoginDeniedNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  void show() => state = true;

  void clear() => state = false;
}

/// Where the signed-in user stands, which is what the router redirects on.
enum AuthStage {
  /// No Firebase user.
  signedOut,

  /// Signed in, but no member document (or name) yet: goes to onboarding.
  needsProfile,

  /// Signed in with a profile.
  ready,
}

class AuthSession {
  const AuthSession({
    required this.stage,
    this.user,
    this.member,
    this.role = UserRole.member,
  });

  const AuthSession.signedOut()
    : stage = AuthStage.signedOut,
      user = null,
      member = null,
      role = UserRole.member;

  final AuthStage stage;
  final User? user;
  final Member? member;
  final UserRole role;

  bool get isSignedIn => stage != AuthStage.signedOut;

  /// A lapsed membership keeps the member signed in; training/RSVP/booking
  /// actions are blocked with a renewal message while history stays readable.
  bool get isLapsed => member?.isLapsed ?? false;
}

final authStateChangesProvider = StreamProvider<User?>(
  (ref) => ref.watch(authServiceProvider).authStateChanges,
);

final authControllerProvider =
    AsyncNotifierProvider<AuthController, AuthSession>(AuthController.new);

/// Holds the session: the Firebase user, their role claim and their member
/// document, rebuilt whenever Firebase reports a sign-in or sign-out and kept
/// live via Firestore snapshots.
class AuthController extends AsyncNotifier<AuthSession> {
  StreamSubscription<Member?>? _memberSub;
  StreamSubscription<User?>? _tokenSub;

  @override
  Future<AuthSession> build() async {
    await _cancelSubscriptions();
    ref.onDispose(_cancelSubscriptions);

    final user = await ref.watch(authStateChangesProvider.future);
    if (user == null) return const AuthSession.signedOut();

    // A saved sign-in the server has since refused (account deleted or
    // disabled, token revoked) would otherwise hang here: the member read
    // below retries forever with a token that is always rejected.
    if (await ref.read(authServiceProvider).savedSessionIsDead()) {
      await _clearSessionAndCache(
        userId: user.uid,
        signOutAuth: true,
        invalidateProviders: false,
      );
      return const AuthSession.signedOut();
    }

    final UserRole? role;
    try {
      role = await ref.read(authServiceProvider).currentRole();
    } on RepositoryFailure {
      // Inside build: providers that watch this controller cannot be
      // invalidated from here, and rebuild with the new session anyway.
      await _clearSessionAndCache(
        userId: user.uid,
        signOutAuth: true,
        invalidateProviders: false,
      );
      return const AuthSession.signedOut();
    }

    final resolvedRole = role ?? UserRole.member;
    if (ref.read(isWebPlatformProvider) &&
        !isWebPortalRoleAllowed(resolvedRole)) {
      ref.read(webLoginDeniedProvider.notifier).show();
      await _clearSessionAndCache(
        userId: user.uid,
        signOutAuth: true,
        invalidateProviders: false,
      );
      return const AuthSession.signedOut();
    }

    final member = await ref.read(memberRepositoryProvider).find(user.uid);
    final stage = _stageFor(member);

    if (stage == AuthStage.ready) {
      await _registerForPush(user.uid);
    }

    _watchMemberAndToken(uid: user.uid, initialRole: resolvedRole);

    return AuthSession(
      stage: stage,
      user: user,
      member: member,
      role: resolvedRole,
    );
  }

  static AuthStage _stageFor(Member? member) {
    if (member == null || member.name.trim().isEmpty) {
      return AuthStage.needsProfile;
    }
    return AuthStage.ready;
  }

  void _watchMemberAndToken({
    required String uid,
    required UserRole initialRole,
  }) {
    _memberSub = ref.read(memberRepositoryProvider).watch(uid).listen((
      updated,
    ) {
      final current = state.value;
      if (current == null || !current.isSignedIn || current.user?.uid != uid) {
        return;
      }
      final nextStage = _stageFor(updated);
      if (nextStage == AuthStage.ready && current.stage != AuthStage.ready) {
        _registerForPush(uid);
      }
      state = AsyncData(
        AuthSession(
          stage: nextStage,
          user: current.user,
          member: updated,
          role: current.role,
        ),
      );
    });

    _tokenSub = ref.read(authServiceProvider).idTokenChanges.listen((
      tokenUser,
    ) async {
      if (tokenUser == null) {
        await _cancelSubscriptions();
        await _clearLocalCaches();
        state = const AsyncData(AuthSession.signedOut());
        return;
      }

      if (tokenUser.uid != uid) return;

      final current = state.value;
      if (current == null || !current.isSignedIn) return;

      // Sync verified email changes from Firebase Auth back to Firestore.
      final authEmail = tokenUser.email?.trim();
      final docEmail = current.member?.email?.trim();
      if (authEmail != null &&
          authEmail.isNotEmpty &&
          current.member != null &&
          authEmail != docEmail) {
        try {
          await ref
              .read(memberRepositoryProvider)
              .updateProfile(
                uid: uid,
                name: current.member!.name,
                phone: current.member!.phone,
                email: authEmail,
              );
        } catch (_) {}
      }

      try {
        final refreshedRole =
            await ref.read(authServiceProvider).currentRole() ?? initialRole;
        if (refreshedRole != current.role) {
          state = AsyncData(
            AuthSession(
              stage: current.stage,
              user: tokenUser,
              member: current.member,
              role: refreshedRole,
            ),
          );
        }
      } on RepositoryFailure {
        await signOut();
      }
    });
  }

  Future<void> _cancelSubscriptions() async {
    await _memberSub?.cancel();
    _memberSub = null;
    await _tokenSub?.cancel();
    _tokenSub = null;
  }

  /// Creates the member document after a first sign-in, then re-resolves.
  Future<void> completeProfile({required String name}) async {
    final user = ref.read(authServiceProvider).currentUser;
    if (user == null) return;

    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      await ref
          .read(memberRepositoryProvider)
          .createProfile(
            uid: user.uid,
            name: name,
            phone: user.phoneNumber,
            email: user.email,
          );
      await ref.read(authServiceProvider).updateDisplayName(name);
      // The auth trigger may have written the document a moment earlier;
      // either way the read below is the one that decides the stage.
      final member = await ref.read(memberRepositoryProvider).find(user.uid);
      final stage = _stageFor(member);
      if (stage == AuthStage.ready) {
        await _registerForPush(user.uid);
      }
      final role =
          await ref.read(authServiceProvider).currentRole() ?? UserRole.member;
      _watchMemberAndToken(uid: user.uid, initialRole: role);
      return AuthSession(stage: stage, user: user, member: member, role: role);
    });
  }

  /// Signs out, dropping this device's push token and clearing local cache.
  ///
  /// The order matters: once signed out the rules no longer allow writing
  /// the member document, so the token would be stranded and the member
  /// would keep receiving pushes on a device they had left.
  Future<void> signOut() async {
    final user = ref.read(authServiceProvider).currentUser;
    state = const AsyncLoading();
    await _cancelSubscriptions();
    await _clearSessionAndCache(userId: user?.uid, signOutAuth: true);
    state = const AsyncData(AuthSession.signedOut());
  }

  Future<void> _clearSessionAndCache({
    required String? userId,
    required bool signOutAuth,
    bool invalidateProviders = true,
  }) async {
    if (userId != null) {
      try {
        await ref.read(messagingServiceProvider).unregisterToken(userId);
      } catch (_) {
        // A token that cannot be removed must not block the sign-out; the
        // next send prunes it when delivery fails.
      }
    }

    if (signOutAuth) {
      await ref.read(authServiceProvider).signOut();
    }

    await _clearLocalCaches(invalidateProviders: invalidateProviders);
  }

  Future<void> _clearLocalCaches({bool invalidateProviders = true}) async {
    if (!kIsWeb) {
      try {
        final firestore = ref.read(firestoreProvider);
        await firestore.terminate();
        await firestore.clearPersistence();
      } catch (_) {
        // Ignore in tests or if Firestore was not initialized.
      }
    }

    try {
      PaintingBinding.instance.imageCache.clear();
      PaintingBinding.instance.imageCache.clearLiveImages();
    } catch (_) {}

    if (!invalidateProviders) return;
    ref.invalidate(activePlansProvider);
    ref.invalidate(latestPlanProvider);
    ref.invalidate(currentPlanProvider);
    ref.invalidate(selectedPlanIdProvider);
    ref.invalidate(planHistoryProvider);
    ref.invalidate(workoutReportProvider);
    ref.invalidate(reportRangeProvider);
    ref.invalidate(myBookingsProvider);
    ref.invalidate(myRsvpsProvider);
    ref.invalidate(announcementsProvider);
    ref.invalidate(selectedSessionDayProvider);
  }

  Future<void> _registerForPush(String uid) async {
    try {
      final messaging = ref.read(messagingServiceProvider);
      if (await messaging.requestPermission()) {
        await messaging.registerToken(uid);
      }
    } catch (_) {
      // Push is not required to use the app; a failure here is not worth
      // blocking the session on.
    }
  }
}

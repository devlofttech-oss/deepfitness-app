import 'dart:async';

import 'package:deepfitness/core/models/base_fields.dart';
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

/// Staff accounts (administrators and trainers) are permitted on the web portal.
bool isWebPortalRoleAllowed(UserRole role) => role.isStaff;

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

/// Set when a sign-in finds no member document, so SignInScreen can say
/// the account is not set up. Members are created by an admin only; there
/// is no self sign-up to send them to instead.
final accountNotSetUpProvider = NotifierProvider<AccountNotSetUpNotifier, bool>(
  AccountNotSetUpNotifier.new,
);

class AccountNotSetUpNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  void show() => state = true;

  void clear() => state = false;
}

/// Where the signed-in user stands, which is what the router redirects on.
enum AuthStage {
  /// No Firebase user.
  signedOut,

  /// Signed in with an admin-chosen password that must be replaced first.
  needsPasswordChange,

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

  /// True for a member whose profile predates body & goal setup.
  bool get needsProfileCompletion =>
      stage == AuthStage.ready &&
      role == UserRole.member &&
      member != null &&
      !member!.hasCompletedBodyProfile;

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

    UserRole? role;
    try {
      role = await ref.read(authServiceProvider).currentRole();
      // Force-refresh once when the cached token has no role claim yet (for
      // example right after create-staff or setUserRole ran).
      role ??= await ref.read(authServiceProvider).currentRole(refresh: true);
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

    var member = await ref.read(memberRepositoryProvider).find(user.uid);
    if (member == null) {
      if (!resolvedRole.isStaff) {
        ref.read(accountNotSetUpProvider.notifier).show();
        await _clearSessionAndCache(
          userId: user.uid,
          signOutAuth: true,
          invalidateProviders: false,
        );
        return const AuthSession.signedOut();
      }
      // Staff provisioned via Auth custom claims (without a members/{uid} doc)
      // still get a valid session so admin/trainer login never locks out.
      member = _fallbackStaffMember(user, resolvedRole);
    }
    final stage = _stageFor(member);

    if (stage == AuthStage.ready) {
      await _registerForPush(
        user.uid,
        announcementsEnabled: member.notificationPrefs.announcements,
      );
    }

    _watchMemberAndToken(uid: user.uid, initialRole: resolvedRole);

    return AuthSession(
      stage: stage,
      user: user,
      member: member,
      role: resolvedRole,
    );
  }

  static Member _fallbackStaffMember(User user, UserRole role) {
    return Member(
      base: BaseFields(id: user.uid),
      name: (user.displayName ?? '').trim(),
      email: user.email,
      phone: user.phoneNumber,
      membershipStatus: MembershipStatus.active,
      role: role,
      profileCompletedAt: DateTime.now(),
    );
  }

  static AuthStage _stageFor(Member member) {
    if (member.mustChangePassword) return AuthStage.needsPasswordChange;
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
      if (updated == null) {
        if (current.role.isStaff) return;
        // Removed or closed by an admin while signed in.
        ref.read(accountNotSetUpProvider.notifier).show();
        signOut();
        return;
      }
      final nextStage = _stageFor(updated);
      if (nextStage == AuthStage.ready && current.stage != AuthStage.ready) {
        _registerForPush(
          uid,
          announcementsEnabled: updated.notificationPrefs.announcements,
        );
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

  /// Replaces the admin-chosen password, then clears the flag, which moves
  /// the session to ready through the member watch.
  ///
  /// Throws [RepositoryFailure] with a sentence for the screen.
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    final uid = ref.read(authServiceProvider).currentUser?.uid;
    if (uid == null) return;
    await ref
        .read(authServiceProvider)
        .changePassword(
          currentPassword: currentPassword,
          newPassword: newPassword,
        );
    await ref.read(memberRepositoryProvider).clearMustChangePassword(uid);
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

  Future<void> _registerForPush(
    String uid, {
    bool announcementsEnabled = true,
  }) async {
    try {
      final messaging = ref.read(messagingServiceProvider);
      if (await messaging.requestPermission()) {
        await messaging.registerToken(
          uid,
          announcementsEnabled: announcementsEnabled,
        );
      }
    } catch (_) {
      // Push is not required to use the app; a failure here is not worth
      // blocking the session on.
    }
  }
}

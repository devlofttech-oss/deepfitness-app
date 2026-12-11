import 'package:material_ui/material_ui.dart';
import 'package:deepfitness/admin/presentation/admin_announcements_screen.dart';
import 'package:deepfitness/admin/presentation/admin_banner_screen.dart';
import 'package:deepfitness/admin/presentation/admin_classes_screen.dart';
import 'package:deepfitness/admin/presentation/admin_events_screen.dart';
import 'package:deepfitness/admin/presentation/admin_exercises_screen.dart';
import 'package:deepfitness/admin/presentation/admin_gym_screen.dart';
import 'package:deepfitness/admin/presentation/admin_member_detail_screen.dart';
import 'package:deepfitness/admin/presentation/admin_members_screen.dart';
import 'package:deepfitness/admin/presentation/admin_plans_screen.dart';
import 'package:deepfitness/admin/presentation/admin_shell.dart';
import 'package:deepfitness/admin/presentation/staff_denied_screen.dart';
import 'package:deepfitness/core/models/member.dart';
import 'package:deepfitness/features/auth/application/auth_controller.dart';
import 'package:deepfitness/features/auth/presentation/body_goal_screen.dart';
import 'package:deepfitness/features/auth/presentation/change_password_screen.dart';
import 'package:deepfitness/features/auth/presentation/renewal_screen.dart';
import 'package:deepfitness/features/auth/presentation/sign_in_screen.dart';
import 'package:deepfitness/features/events/presentation/event_detail_screen.dart';
import 'package:deepfitness/features/events/presentation/events_screen.dart';
import 'package:deepfitness/features/group_classes/presentation/class_detail_screen.dart';
import 'package:deepfitness/features/group_classes/presentation/classes_screen.dart';
import 'package:deepfitness/features/group_classes/presentation/my_bookings_screen.dart';
import 'package:deepfitness/features/group_classes/presentation/video_player_screen.dart';
import 'package:deepfitness/features/notifications/presentation/announcements_screen.dart';
import 'package:deepfitness/features/home/presentation/home_screen.dart';
import 'package:deepfitness/features/info/presentation/feedback_screen.dart';
import 'package:deepfitness/features/info/presentation/gym_info_screen.dart';
import 'package:deepfitness/features/info/presentation/help_faq_screen.dart';
import 'package:deepfitness/features/profile/presentation/edit_profile_screen.dart';
import 'package:deepfitness/features/profile/presentation/membership_card_screen.dart';
import 'package:deepfitness/features/profile/presentation/profile_screen.dart';
import 'package:deepfitness/features/profile/presentation/refer_friend_screen.dart';
import 'package:deepfitness/features/profile/presentation/settings_screen.dart';
import 'package:deepfitness/features/shell/presentation/member_shell.dart';
import 'package:deepfitness/features/splash/application/splash_gate.dart';
import 'package:deepfitness/features/splash/presentation/splash_screen.dart';
import 'package:deepfitness/features/workout_plan/presentation/active_workout_screen.dart';
import 'package:deepfitness/features/workout_plan/presentation/exercise_v2_screen.dart';
import 'package:deepfitness/features/workout_plan/presentation/plan_complete_screen.dart';
import 'package:deepfitness/features/workout_plan/presentation/plan_history_v2_screen.dart';
import 'package:deepfitness/features/workout_plan/presentation/plan_v2_screen.dart';
import 'package:deepfitness/features/progress/presentation/badges_screen.dart';
import 'package:deepfitness/features/progress/presentation/leaderboard_screen.dart';
import 'package:deepfitness/features/progress/presentation/personal_bests_screen.dart';
import 'package:deepfitness/features/progress/presentation/progress_photos_screen.dart';
import 'package:deepfitness/features/progress/presentation/weight_log_screen.dart';
import 'package:deepfitness/features/workout_plan/presentation/skip_reason_screen.dart';
import 'package:deepfitness/features/workout_report/presentation/report_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// Where a member who opens a dashboard URL is sent. Deliberately not
/// under `/admin`: anything starting with `/admin` would match the gate and
/// redirect to itself forever.
const staffDeniedPath = '/staff-denied';

/// Whether [path] is a dashboard path: exactly `/admin`, or under `/admin/`.
/// A prefix check alone would also match `/admin-anything`.
bool isAdminPath(String path) => path == '/admin' || path.startsWith('/admin/');

/// Sends a non-staff role away from the dashboard, and keeps admin-only
/// routes (`Notices`) restricted to administrators.
///
/// Returns [staffDeniedPath] for a dashboard path when [role] is not staff,
/// `'/admin/members'` if a trainer opens an admin-only route, and null
/// otherwise (including on the denied page itself).
String? staffGate(String path, UserRole role) {
  if (path == staffDeniedPath) return null;
  if (isAdminPath(path) && !isWebPortalRoleAllowed(role)) {
    return staffDeniedPath;
  }
  if ((path == '/admin/announcements' || path == '/admin/gym') &&
      role != UserRole.admin) {
    return '/admin/members';
  }
  return null;
}

final appRouterProvider = Provider<GoRouter>((ref) {
  final session = ref.watch(authControllerProvider);
  final splashDone = ref.watch(splashGateProvider);
  final isWeb = ref.watch(isWebPlatformProvider);

  return GoRouter(
    initialLocation: '/splash',
    redirect: (context, state) {
      final path = state.uri.path;

      // Hold the splash until it says it is done. Auth resolving is not the
      // same event as the member having seen anything: on a warm start
      // Firebase answers in milliseconds, and the splash went past unseen.
      if (!splashDone) {
        return path == '/splash' ? null : '/splash';
      }

      if (session.isLoading && !session.hasValue) {
        return path == '/splash' ? null : '/splash';
      }

      final value = session.value;
      final stage = value?.stage ?? AuthStage.signedOut;
      final isSignInRoute = path == '/sign-in';

      switch (stage) {
        case AuthStage.signedOut:
          return isSignInRoute ? null : '/sign-in';
        case AuthStage.needsPasswordChange:
          return path == '/change-password' ? null : '/change-password';
        case AuthStage.ready:
          final role = value?.role ?? UserRole.member;

          if (!isWeb) {
            // Mobile app always renders the Member experience, even when
            // signed in with an admin or trainer account.
            if (isAdminPath(path) || path == staffDeniedPath) {
              return '/';
            }
          } else {
            // A member who opens a dashboard URL is told it is for staff,
            // and stays signed in. This is convenience, not security: the
            // Firestore rules are what actually stop them, because hiding
            // a screen does nothing against the SDK and a token.
            final denied = staffGate(path, role);
            if (denied != null) return denied;
            if (path == staffDeniedPath) {
              return isWebPortalRoleAllowed(role) ? '/admin/members' : null;
            }

            // Staff land on the web dashboard.
            if (isWebPortalRoleAllowed(role) && !isAdminPath(path)) {
              return '/admin/members';
            }
          }

          if (value?.needsProfileCompletion == true) {
            return path == '/profile-setup' ? null : '/profile-setup';
          }

          final isLapsed = value?.isLapsed ?? false;
          if (isSignInRoute ||
              path == '/change-password' ||
              path == '/profile-setup' ||
              path == '/splash' ||
              (path == '/renew' && !isLapsed)) {
            return '/';
          }
          return null;
      }
    },
    routes: [
      GoRoute(
        path: '/splash',
        builder: (context, state) => const SplashScreen(),
      ),
      GoRoute(
        path: '/sign-in',
        pageBuilder: (context, state) => _fadeIn(state, const SignInScreen()),
      ),
      GoRoute(
        path: '/change-password',
        builder: (context, state) => const ChangePasswordScreen(),
      ),
      GoRoute(
        path: '/profile-setup',
        builder: (context, state) => const BodyGoalScreen(),
      ),
      GoRoute(
        path: '/renew',
        builder: (context, state) => const RenewalScreen(),
      ),
      // The five member tabs live inside the shell, so the bottom bar
      // stays put as they are switched. Screens pushed on top of a tab —
      // an exercise, an event — cover it, as the designs show.
      ShellRoute(
        builder: (context, state, child) =>
            MemberShell(location: state.uri.path, child: child),
        routes: [
          GoRoute(
            path: '/',
            pageBuilder: (context, state) => _fadeIn(state, const HomeScreen()),
          ),
          GoRoute(
            path: '/plan',
            builder: (context, state) => const PlanV2Screen(),
          ),
          GoRoute(
            path: '/classes',
            builder: (context, state) => const ClassesScreen(),
          ),
          GoRoute(
            path: '/classes/bookings',
            builder: (context, state) => const MyBookingsScreen(),
          ),
          GoRoute(
            path: '/on-demand',
            builder: (context, state) =>
                const ClassesScreen(initialTab: ClassesTab.videos),
          ),
          GoRoute(
            path: '/events',
            builder: (context, state) => const EventsScreen(),
          ),
          GoRoute(
            path: '/reports',
            builder: (context, state) => const ReportScreen(),
          ),
          GoRoute(path: '/progress', redirect: (_, _) => '/reports'),
          // Progress pages the designs show with the tab bar still in place.
          GoRoute(
            path: '/personal-bests',
            builder: (context, state) => const PersonalBestsScreen(),
          ),
          GoRoute(
            path: '/badges',
            builder: (context, state) => const BadgesScreen(),
          ),
          GoRoute(
            path: '/leaderboard',
            builder: (context, state) => const LeaderboardScreen(),
          ),
          GoRoute(
            path: '/profile',
            builder: (context, state) => const ProfileScreen(),
          ),
        ],
      ),
      GoRoute(
        path: '/profile/edit',
        builder: (context, state) => const EditProfileScreen(),
      ),
      GoRoute(
        path: '/plan/active',
        builder: (context, state) => const ActiveWorkoutScreen(),
      ),
      GoRoute(
        path: '/plan/exercise',
        builder: (context, state) {
          final extra = state.extra;
          if (extra is ({int index, bool fromActive})) {
            return ExerciseV2Screen(
              exerciseIndex: extra.index,
              returnToActiveOnStart: extra.fromActive,
            );
          }
          return ExerciseV2Screen(exerciseIndex: extra is int ? extra : null);
        },
      ),
      GoRoute(
        path: '/plan/skip',
        builder: (context, state) => const SkipReasonScreen(),
      ),
      GoRoute(
        path: '/plan/complete',
        builder: (context, state) => const PlanCompleteScreen(),
      ),
      GoRoute(
        path: '/plan/history',
        builder: (context, state) => const PlanHistoryV2Screen(),
      ),
      ShellRoute(
        builder: (context, state, child) =>
            AdminShell(location: state.uri.path, child: child),
        routes: [
          GoRoute(
            path: '/admin/members',
            builder: (context, state) => const AdminMembersScreen(),
          ),
          GoRoute(
            path: '/admin/members/:uid',
            builder: (context, state) =>
                AdminMemberDetailScreen(uid: state.pathParameters['uid']!),
          ),
          GoRoute(
            path: '/admin/exercises',
            builder: (context, state) => const AdminExercisesScreen(),
          ),
          GoRoute(
            path: '/admin/plans',
            builder: (context, state) => const AdminPlansScreen(),
          ),
          GoRoute(
            path: '/admin/events',
            builder: (context, state) => const AdminEventsScreen(),
          ),
          GoRoute(
            path: '/admin/classes',
            builder: (context, state) => const AdminClassesScreen(),
          ),
          GoRoute(
            path: '/admin/announcements',
            builder: (context, state) => const AdminAnnouncementsScreen(),
          ),
          GoRoute(
            path: '/admin/banner',
            builder: (context, state) => const AdminBannerScreen(),
          ),
          GoRoute(
            path: '/admin/gym',
            builder: (context, state) => const AdminGymScreen(),
          ),
        ],
      ),
      GoRoute(
        path: staffDeniedPath,
        builder: (context, state) => const StaffDeniedScreen(),
      ),
      GoRoute(
        path: '/classes/video/:classId',
        builder: (context, state) =>
            VideoPlayerScreen(classId: state.pathParameters['classId']!),
      ),
      GoRoute(
        path: '/classes/:classId',
        builder: (context, state) =>
            ClassDetailScreen(classId: state.pathParameters['classId']!),
      ),
      GoRoute(
        path: '/notices',
        builder: (context, state) => const AnnouncementsScreen(),
      ),
      GoRoute(
        path: '/notifications',
        builder: (context, state) => const AnnouncementsScreen(),
      ),
      GoRoute(
        path: '/membership-card',
        builder: (context, state) => const MembershipCardScreen(),
      ),
      GoRoute(
        path: '/weight-log',
        builder: (context, state) => const WeightLogScreen(),
      ),
      GoRoute(
        path: '/progress-photos',
        builder: (context, state) => const ProgressPhotosScreen(),
      ),
      GoRoute(
        path: '/settings',
        builder: (context, state) => const SettingsScreen(),
      ),
      GoRoute(
        path: '/gym-info',
        builder: (context, state) => const GymInfoScreen(),
      ),
      GoRoute(
        path: '/help-faq',
        builder: (context, state) => const HelpFaqScreen(),
      ),
      GoRoute(
        path: '/feedback',
        builder: (context, state) => const FeedbackScreen(),
      ),
      GoRoute(
        path: '/refer-friend',
        builder: (context, state) => const ReferFriendScreen(),
      ),
      GoRoute(
        path: '/events/:eventId',
        builder: (context, state) =>
            EventDetailScreen(eventId: state.pathParameters['eventId']!),
      ),
    ],
  );
});

/// Fades a screen in rather than sliding it.
///
/// Used for the two the splash hands off to. The splash has already faded
/// its own contents to nothing by then, so a slide would be the only thing
/// still moving, and it would announce the handover the fade is meant to
/// hide. Everything else keeps the platform default.
CustomTransitionPage<void> _fadeIn(GoRouterState state, Widget child) {
  return CustomTransitionPage<void>(
    key: state.pageKey,
    child: child,
    transitionDuration: const Duration(milliseconds: 320),
    transitionsBuilder: (context, animation, _, child) => FadeTransition(
      opacity: CurvedAnimation(parent: animation, curve: Curves.easeOut),
      child: child,
    ),
  );
}

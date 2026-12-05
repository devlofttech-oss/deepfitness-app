import 'package:material_ui/material_ui.dart';
import 'package:deepfitness/admin/presentation/admin_announcements_screen.dart';
import 'package:deepfitness/admin/presentation/admin_classes_screen.dart';
import 'package:deepfitness/admin/presentation/admin_events_screen.dart';
import 'package:deepfitness/admin/presentation/admin_exercises_screen.dart';
import 'package:deepfitness/admin/presentation/admin_member_detail_screen.dart';
import 'package:deepfitness/admin/presentation/admin_members_screen.dart';
import 'package:deepfitness/admin/presentation/admin_plans_screen.dart';
import 'package:deepfitness/admin/presentation/admin_shell.dart';
import 'package:deepfitness/admin/presentation/staff_denied_screen.dart';
import 'package:deepfitness/core/models/member.dart';
import 'package:deepfitness/core/services/auth_service.dart';
import 'package:deepfitness/features/auth/application/auth_controller.dart';
import 'package:deepfitness/features/auth/presentation/onboarding_screen.dart';
import 'package:deepfitness/features/auth/presentation/renewal_screen.dart';
import 'package:deepfitness/features/auth/presentation/sign_in_screen.dart';
import 'package:deepfitness/features/auth/presentation/verify_code_screen.dart';
import 'package:deepfitness/features/events/presentation/event_detail_screen.dart';
import 'package:deepfitness/features/events/presentation/events_screen.dart';
import 'package:deepfitness/features/group_classes/presentation/class_detail_screen.dart';
import 'package:deepfitness/features/group_classes/presentation/classes_screen.dart';
import 'package:deepfitness/features/notifications/presentation/announcements_screen.dart';
import 'package:deepfitness/features/home/presentation/home_screen.dart';
import 'package:deepfitness/features/profile/presentation/edit_profile_screen.dart';
import 'package:deepfitness/features/profile/presentation/profile_screen.dart';
import 'package:deepfitness/features/shell/presentation/member_shell.dart';
import 'package:deepfitness/features/splash/application/splash_gate.dart';
import 'package:deepfitness/features/splash/presentation/splash_screen.dart';
import 'package:deepfitness/features/workout_plan/presentation/exercise_screen.dart';
import 'package:deepfitness/features/workout_plan/presentation/plan_history_screen.dart';
import 'package:deepfitness/features/workout_plan/presentation/plan_screen.dart';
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

/// Sends a non-staff role away from the dashboard.
///
/// Returns [staffDeniedPath] for a dashboard path when [role] is not a
/// trainer or admin, and null otherwise, including on the denied page
/// itself. Trainers pass, not only admins.
String? staffGate(String path, UserRole role) {
  if (path == staffDeniedPath) return null;
  if (isAdminPath(path) && !role.isStaff) return staffDeniedPath;
  return null;
}

final appRouterProvider = Provider<GoRouter>((ref) {
  final session = ref.watch(authControllerProvider);
  final splashDone = ref.watch(splashGateProvider);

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
      final isSignInRoute = path == '/sign-in' || path == '/verify';

      switch (stage) {
        case AuthStage.signedOut:
          return isSignInRoute ? null : '/sign-in';
        case AuthStage.needsProfile:
          return path == '/onboarding' ? null : '/onboarding';
        case AuthStage.ready:
          final role = value?.role ?? UserRole.member;

          // A member who opens a dashboard URL is told it is for staff,
          // and stays signed in. This is convenience, not security: the
          // Firestore rules are what actually stop them, because hiding
          // a screen does nothing against the SDK and a token.
          final denied = staffGate(path, role);
          if (denied != null) return denied;
          if (path == staffDeniedPath) {
            return role.isStaff ? '/admin/members' : null;
          }

          // Staff land on the dashboard.
          if (role.isStaff && !isAdminPath(path)) return '/admin/members';

          final isLapsed = value?.isLapsed ?? false;
          if (isSignInRoute ||
              path == '/onboarding' ||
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
        path: '/verify',
        builder: (context, state) =>
            VerifyCodeScreen(pending: state.extra! as PendingVerification),
      ),
      GoRoute(
        path: '/onboarding',
        builder: (context, state) => const OnboardingScreen(),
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
            builder: (context, state) => const PlanScreen(),
          ),
          GoRoute(
            path: '/classes',
            builder: (context, state) => const ClassesScreen(),
          ),
          GoRoute(
            path: '/events',
            builder: (context, state) => const EventsScreen(),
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
        path: '/plan/exercise',
        builder: (context, state) => const ExerciseScreen(),
      ),
      GoRoute(
        path: '/plan/history',
        builder: (context, state) => const PlanHistoryScreen(),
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
        ],
      ),
      GoRoute(
        path: staffDeniedPath,
        builder: (context, state) => const StaffDeniedScreen(),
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
        path: '/events/:eventId',
        builder: (context, state) =>
            EventDetailScreen(eventId: state.pathParameters['eventId']!),
      ),
      GoRoute(
        path: '/reports',
        builder: (context, state) => const ReportScreen(),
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

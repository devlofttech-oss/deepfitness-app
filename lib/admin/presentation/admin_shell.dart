import 'package:deepfitness/admin/presentation/staff_denied_screen.dart';
import 'package:deepfitness/app/colors.dart';
import 'package:deepfitness/core/models/member.dart';
import 'package:deepfitness/core/widgets/df_chrome.dart';
import 'package:deepfitness/features/auth/application/auth_controller.dart';
import 'package:deepfitness/core/widgets/offline_banner.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// The dashboard frame: a navigation rail beside the current section.
///
/// Built for a wide window, because this runs on Flutter Web for staff at
/// a desk, not on a phone.
class AdminShell extends ConsumerWidget {
  const AdminShell({super.key, required this.child, required this.location});

  final Widget child;
  final String location;

  static const _destinations = <({String path, IconData icon, String label})>[
    (path: '/admin/members', icon: Icons.people_outline, label: 'Members'),
    (
      path: '/admin/exercises',
      icon: Icons.fitness_center_outlined,
      label: 'Exercises',
    ),
    (path: '/admin/plans', icon: Icons.list_alt_outlined, label: 'Plans'),
    (path: '/admin/events', icon: Icons.event_outlined, label: 'Events'),
    (
      path: '/admin/classes',
      icon: Icons.self_improvement_outlined,
      label: 'Classes',
    ),
    (
      path: '/admin/announcements',
      icon: Icons.campaign_outlined,
      label: 'Notices',
    ),
  ];

  int get _selectedIndex {
    final index = _destinations.indexWhere(
      (destination) => location.startsWith(destination.path),
    );
    return index < 0 ? 0 : index;
  }

  Future<void> _signOut(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Sign out?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Sign out'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    // The same sign-out as the member app: token removed, caches cleared,
    // then the router takes the signed-out session to /sign-in.
    await ref.read(authControllerProvider.notifier).signOut();
  }

  /// The app theme with buttons sized for a dashboard.
  ///
  /// The member theme gives filled and outlined buttons an infinite
  /// minimum width (`Size.fromHeight`), so a primary action fills the
  /// phone's width. Inside a `Row`, which is how every dashboard header and
  /// dialog lays out its actions, an infinite width cannot be laid out and
  /// the whole screen fails to paint. Dialogs opened from the dashboard
  /// capture this theme too.
  static ThemeData dashboardTheme(ThemeData base) {
    const size = WidgetStatePropertyAll(Size(64, 44));
    return base.copyWith(
      filledButtonTheme: FilledButtonThemeData(
        style: (base.filledButtonTheme.style ?? const ButtonStyle()).copyWith(
          minimumSize: size,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: (base.outlinedButtonTheme.style ?? const ButtonStyle()).copyWith(
          minimumSize: size,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Theme(
      data: dashboardTheme(Theme.of(context)),
      child: Builder(builder: (context) => _build(context, ref)),
    );
  }

  Widget _build(BuildContext context, WidgetRef ref) {
    final role =
        ref.watch(authControllerProvider).value?.role ?? UserRole.member;
    // The router never sends a member here; this is the backstop if it
    // ever does. The rules still refuse the data either way.
    if (!role.isStaff) {
      return const Scaffold(
        backgroundColor: AppColors.surface,
        body: StaffOnlyMessage(),
      );
    }

    final extended = MediaQuery.sizeOf(context).width > 1100;

    return Scaffold(
      backgroundColor: AppColors.surface,
      body: OfflineBannerFrame(
        child: Row(
          children: [
            NavigationRail(
              backgroundColor: AppColors.surfaceContainerLow,
              extended: extended,
              selectedIndex: _selectedIndex,
              onDestinationSelected: (index) =>
                  context.go(_destinations[index].path),
              leading: Padding(
                padding: const EdgeInsets.symmetric(vertical: 20),
                child: extended
                    ? Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const DfAppLogo(size: 36),
                            const SizedBox(width: Insets.sm),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  'DEEP FITNESS MYSORE',
                                  style: Theme.of(context).textTheme.labelLarge
                                      ?.copyWith(letterSpacing: 0.6),
                                ),
                                Text(
                                  'STAFF PORTAL',
                                  style: Theme.of(context).textTheme.labelSmall
                                      ?.copyWith(
                                        color: AppColors.primaryContainer,
                                      ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      )
                    : const DfAppLogo(size: 36),
              ),
              trailing: Expanded(
                child: Align(
                  alignment: Alignment.bottomCenter,
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 24),
                    child: IconButton(
                      tooltip: 'Sign out',
                      icon: const Icon(Icons.logout),
                      onPressed: () => _signOut(context, ref),
                    ),
                  ),
                ),
              ),
              destinations: [
                for (final destination in _destinations)
                  NavigationRailDestination(
                    icon: Icon(destination.icon),
                    label: Text(destination.label),
                  ),
              ],
            ),
            const VerticalDivider(width: 1),
            Expanded(child: child),
          ],
        ),
      ),
    );
  }
}

/// A section heading with an optional action, shared by every screen so
/// the dashboard reads as one thing.
class AdminHeader extends StatelessWidget {
  const AdminHeader({super.key, required this.title, this.action});

  final String title;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(32, 32, 32, 16),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: Theme.of(context).textTheme.headlineSmall,
            ),
          ),
          ?action,
        ],
      ),
    );
  }
}

/// A "load more" row for a dashboard list.
///
/// Shown only when the repository reported a further page, so it does
/// not sit at the bottom of a list that is already complete.
class LoadMoreRow extends StatelessWidget {
  const LoadMoreRow({super.key, required this.hasMore, required this.onTap});

  final bool hasMore;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    if (!hasMore) return const SizedBox(height: 24);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 16),
      child: Center(
        child: OutlinedButton(onPressed: onTap, child: const Text('Load more')),
      ),
    );
  }
}

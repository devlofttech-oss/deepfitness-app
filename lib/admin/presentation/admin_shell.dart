import 'package:deepfitness/admin/application/admin_theme_controller.dart';
import 'package:deepfitness/admin/presentation/admin_ui.dart';
import 'package:deepfitness/admin/presentation/staff_denied_screen.dart';
import 'package:deepfitness/app/colors.dart';
import 'package:deepfitness/app/theme.dart';
import 'package:deepfitness/core/models/member.dart';
import 'package:deepfitness/core/widgets/df_chrome.dart';
import 'package:deepfitness/core/widgets/offline_banner.dart';
import 'package:deepfitness/features/auth/application/auth_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// Dashboard frame for web staff: sidebar holds navigation, hover-to-open
/// logo toggle, Light/Dark theme switch, and sign-out directly beside page content.
class AdminShell extends ConsumerStatefulWidget {
  const AdminShell({super.key, required this.child, required this.location});

  final Widget child;
  final String location;

  static const _destinations =
      <({String path, IconData icon, String label, bool adminOnly})>[
    (
      path: '/admin/members',
      icon: Icons.people_outline,
      label: 'Members',
      adminOnly: false,
    ),
    (
      path: '/admin/exercises',
      icon: Icons.fitness_center_outlined,
      label: 'Exercises',
      adminOnly: false,
    ),
    (
      path: '/admin/plans',
      icon: Icons.list_alt_outlined,
      label: 'Workouts',
      adminOnly: false,
    ),
    (
      path: '/admin/events',
      icon: Icons.event_outlined,
      label: 'Events',
      adminOnly: false,
    ),
    (
      path: '/admin/classes',
      icon: Icons.groups_outlined,
      label: 'Upcoming classes',
      adminOnly: false,
    ),
    (
      path: '/admin/banner',
      icon: Icons.image_outlined,
      label: 'Home banner',
      adminOnly: false,
    ),
    (
      path: '/admin/gym',
      icon: Icons.storefront_outlined,
      label: 'Gym & Trainers',
      adminOnly: true,
    ),
    (
      path: '/admin/announcements',
      icon: Icons.campaign_outlined,
      label: 'Notices',
      adminOnly: true,
    ),
  ];

  static List<({String path, IconData icon, String label, bool adminOnly})>
      destinationsFor(UserRole role) {
    if (role == UserRole.admin) return _destinations;
    return _destinations
        .where((destination) => !destination.adminOnly)
        .toList(growable: false);
  }

  /// Desktop-tuned button and control proportions layered onto [base].
  static ThemeData dashboardTheme(ThemeData base) {
    final scheme = base.colorScheme;
    final textTheme = base.textTheme;
    const minSize = WidgetStatePropertyAll(Size(0, 40));
    const padding = WidgetStatePropertyAll(
      EdgeInsets.symmetric(horizontal: 16, vertical: 10),
    );
    final labelStyle = WidgetStatePropertyAll(
      textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
    );

    return base.copyWith(
      filledButtonTheme: FilledButtonThemeData(
        style: (base.filledButtonTheme.style ?? const ButtonStyle()).copyWith(
          minimumSize: minSize,
          padding: padding,
          textStyle: labelStyle,
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(Radii.base),
            ),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: (base.outlinedButtonTheme.style ?? const ButtonStyle()).copyWith(
          minimumSize: minSize,
          padding: padding,
          textStyle: labelStyle,
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(Radii.base),
            ),
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: (base.textButtonTheme.style ?? const ButtonStyle()).copyWith(
          minimumSize: const WidgetStatePropertyAll(Size(0, 36)),
          padding: const WidgetStatePropertyAll(
            EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          ),
          textStyle: WidgetStatePropertyAll(
            textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
          ),
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(Radii.base),
            ),
          ),
        ),
      ),
      inputDecorationTheme: base.inputDecorationTheme.copyWith(
        constraints: const BoxConstraints(minHeight: 44),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 12,
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          foregroundColor: scheme.onSurfaceVariant,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(Radii.base),
          ),
        ),
      ),
    );
  }

  @override
  ConsumerState<AdminShell> createState() => _AdminShellState();
}

class _AdminShellState extends ConsumerState<AdminShell> {
  final _scaffoldKey = GlobalKey<ScaffoldState>();

  /// Manual override for sidebar collapse; null follows the viewport width.
  bool? _collapsedOverride;

  int _selectedIndexFor(UserRole role) {
    final items = AdminShell.destinationsFor(role);
    final index = items.indexWhere(
      (destination) => widget.location.startsWith(destination.path),
    );
    return index < 0 ? 0 : index;
  }

  Future<void> _signOut(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Sign out?'),
        content: const Text('You will be returned to the sign-in screen.'),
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
    await ref.read(authControllerProvider.notifier).signOut();
  }

  static final ThemeData _cachedDarkDashboard = AdminShell.dashboardTheme(
    AppTheme.dark,
  );
  static final ThemeData _cachedLightDashboard = AdminShell.dashboardTheme(
    AppTheme.light,
  );

  void _toggleSidebar(bool currentlyCollapsed, bool isDrawerLayout) {
    if (isDrawerLayout) {
      _scaffoldKey.currentState?.openDrawer();
      return;
    }
    setState(() => _collapsedOverride = !currentlyCollapsed);
  }

  @override
  Widget build(BuildContext context) {
    final themeMode = ref.watch(adminThemeModeProvider);
    final theme = themeMode == ThemeMode.dark
        ? _cachedDarkDashboard
        : _cachedLightDashboard;

    return Theme(
      data: theme,
      child: Builder(builder: (context) => _buildShell(context)),
    );
  }

  Widget _buildShell(BuildContext context) {
    final role = ref.watch(
      authControllerProvider.select((s) => s.value?.role ?? UserRole.member),
    );
    final staffName = ref.watch(
      authControllerProvider.select((s) => s.value?.member?.name),
    );
    final staffEmail = ref.watch(
      authControllerProvider.select(
        (s) => s.value?.member?.email ?? s.value?.user?.email,
      ),
    );
    final palette = AdminPalette.of(context);

    if (!isWebPortalRoleAllowed(role)) {
      return Scaffold(
        backgroundColor: palette.canvas,
        body: const StaffOnlyMessage(),
      );
    }

    final width = MediaQuery.sizeOf(context).width;
    final isDrawerLayout = width < 760;
    final collapsed = !isDrawerLayout && (_collapsedOverride ?? width < 1100);

    final sidebar = _AdminSidebar(
      collapsed: collapsed,
      isDrawerLayout: isDrawerLayout,
      selectedIndex: _selectedIndexFor(role),
      role: role,
      sessionName: staffName,
      sessionEmail: staffEmail,
      onSelect: (path) {
        if (isDrawerLayout) Navigator.of(context).pop();
        context.go(path);
      },
      onToggleSidebar: () {
        if (isDrawerLayout) {
          Navigator.of(context).pop();
        } else {
          _toggleSidebar(collapsed, false);
        }
      },
      onSignOut: () => _signOut(context),
    );

    return Scaffold(
      key: _scaffoldKey,
      backgroundColor: palette.canvas,
      drawer: isDrawerLayout ? Drawer(width: 260, child: sidebar) : null,
      body: OfflineBannerFrame(
        child: Row(
          children: [
            if (!isDrawerLayout) ...[
              RepaintBoundary(child: sidebar),
              Container(width: 1, color: palette.border),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (isDrawerLayout)
                    _NarrowDrawerBar(
                      onOpenDrawer: () =>
                          _toggleSidebar(collapsed, isDrawerLayout),
                    ),
                  Expanded(child: RepaintBoundary(child: widget.child)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NarrowDrawerBar extends StatelessWidget {
  const _NarrowDrawerBar({required this.onOpenDrawer});

  final VoidCallback onOpenDrawer;

  @override
  Widget build(BuildContext context) {
    final palette = AdminPalette.of(context);
    return Container(
      height: 52,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: palette.panel,
        border: Border(bottom: BorderSide(color: palette.border)),
      ),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Open navigation',
            icon: const Icon(Icons.menu),
            onPressed: onOpenDrawer,
          ),
          const SizedBox(width: 8),
          const DfAppLogo(size: 28),
        ],
      ),
    );
  }
}

class _AdminSidebar extends ConsumerWidget {
  const _AdminSidebar({
    required this.collapsed,
    required this.isDrawerLayout,
    required this.selectedIndex,
    required this.role,
    required this.sessionName,
    required this.sessionEmail,
    required this.onSelect,
    required this.onToggleSidebar,
    required this.onSignOut,
  });

  final bool collapsed;
  final bool isDrawerLayout;
  final int selectedIndex;
  final UserRole role;
  final String? sessionName;
  final String? sessionEmail;
  final ValueChanged<String> onSelect;
  final VoidCallback onToggleSidebar;
  final VoidCallback onSignOut;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = AdminPalette.of(context);
    final isDark = ref.watch(adminThemeModeProvider) == ThemeMode.dark;
    final labelName = (sessionName ?? '').trim().isNotEmpty
        ? sessionName!.trim()
        : ((sessionEmail ?? '').trim().isNotEmpty
              ? sessionEmail!.trim()
              : 'Staff account');

    return AnimatedContainer(
      duration: const Duration(milliseconds: 140),
      curve: Curves.easeOut,
      width: collapsed ? 76 : 256,
      color: palette.panel,
      child: LayoutBuilder(
        builder: (context, constraints) {
          // Only render labels once the animated container is wide enough,
          // preventing mid-transition RenderFlex overflow.
          final isCompact = constraints.maxWidth < 180;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _SidebarBrandHeader(
                isCompact: isCompact,
                isDrawerLayout: isDrawerLayout,
                onToggleSidebar: onToggleSidebar,
              ),
              if (!isCompact)
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 18, 20, 8),
                  child: Text(
                    'MANAGEMENT',
                    style: Theme.of(context).textTheme.labelSmall
                        ?.copyWith(color: palette.subtle, letterSpacing: 1.0),
                  ),
                )
              else
                const SizedBox(height: 14),
              Expanded(
                child: Builder(
                  builder: (context) {
                    final items = AdminShell.destinationsFor(role);
                    return ListView(
                      padding: EdgeInsets.symmetric(
                        horizontal: isCompact ? 10 : 12,
                      ),
                      children: [
                        for (var i = 0; i < items.length; i++)
                          _SidebarNavItem(
                            icon: items[i].icon,
                            label: items[i].label,
                            selected: i == selectedIndex,
                            collapsed: isCompact,
                            onTap: () => onSelect(items[i].path),
                          ),
                      ],
                    );
                  },
                ),
              ),
              Container(
                padding: EdgeInsets.all(isCompact ? 10 : 12),
                decoration: BoxDecoration(
                  border: Border(top: BorderSide(color: palette.border)),
                ),
                child: isCompact
                    ? Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Tooltip(
                            message: isDark
                                ? 'Switch to light mode'
                                : 'Switch to dark mode',
                            child: IconButton(
                              key: const ValueKey('admin-theme-toggle'),
                              icon: Icon(
                                isDark
                                    ? Icons.light_mode_outlined
                                    : Icons.dark_mode_outlined,
                                color: palette.accentText,
                              ),
                              onPressed: () => ref
                                  .read(adminThemeModeProvider.notifier)
                                  .toggle(),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Tooltip(
                            message: 'Sign out',
                            child: IconButton(
                              key: const ValueKey('admin-sign-out'),
                              icon: const Icon(Icons.logout),
                              onPressed: onSignOut,
                            ),
                          ),
                        ],
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          OutlinedButton.icon(
                            key: const ValueKey('admin-theme-toggle'),
                            onPressed: () => ref
                                .read(adminThemeModeProvider.notifier)
                                .toggle(),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: palette.text,
                              backgroundColor: palette.hover,
                              side: BorderSide(color: palette.border),
                              minimumSize: const Size(0, 38),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 8,
                              ),
                            ),
                            icon: Icon(
                              isDark
                                  ? Icons.light_mode_outlined
                                  : Icons.dark_mode_outlined,
                              size: 17,
                              color: palette.accentText,
                            ),
                            label: Text(
                              isDark ? 'Light mode' : 'Dark mode',
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(
                                    color: palette.text,
                                    fontWeight: FontWeight.w600,
                                  ),
                            ),
                          ),
                          const SizedBox(height: 10),
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: palette.hover,
                              borderRadius: BorderRadius.circular(Radii.base),
                              border: Border.all(color: palette.border),
                            ),
                            child: Row(
                              children: [
                                CircleAvatar(
                                  radius: 15,
                                  backgroundColor: palette.accentBg,
                                  child: Text(
                                    labelName[0].toUpperCase(),
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      color: palette.onAccentBg,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        labelName,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall
                                            ?.copyWith(
                                              color: palette.text,
                                              fontWeight: FontWeight.w600,
                                            ),
                                      ),
                                      Text(
                                        role.name.toUpperCase(),
                                        style: Theme.of(context)
                                            .textTheme
                                            .labelSmall
                                            ?.copyWith(
                                              color: palette.accentText,
                                            ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 8),
                          AdminActionButton(
                            key: const ValueKey('admin-sign-out'),
                            label: 'Sign out',
                            icon: Icons.logout,
                            compact: false,
                            onPressed: onSignOut,
                          ),
                        ],
                      ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _SidebarBrandHeader extends StatefulWidget {
  const _SidebarBrandHeader({
    required this.isCompact,
    required this.isDrawerLayout,
    required this.onToggleSidebar,
  });

  final bool isCompact;
  final bool isDrawerLayout;
  final VoidCallback onToggleSidebar;

  @override
  State<_SidebarBrandHeader> createState() => _SidebarBrandHeaderState();
}

class _SidebarBrandHeaderState extends State<_SidebarBrandHeader> {
  bool _hoveringLogo = false;

  @override
  void didUpdateWidget(covariant _SidebarBrandHeader oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isCompact != widget.isCompact && _hoveringLogo) {
      _hoveringLogo = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = AdminPalette.of(context);

    if (widget.isCompact) {
      return Container(
        height: 64,
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: palette.border)),
        ),
        child: Center(
          child: MouseRegion(
            key: const ValueKey('admin-logo-hover'),
            cursor: SystemMouseCursors.click,
            onEnter: (_) => setState(() => _hoveringLogo = true),
            onExit: (_) => setState(() => _hoveringLogo = false),
            child: SizedBox(
              width: 44,
              height: 44,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  AnimatedOpacity(
                    opacity: _hoveringLogo ? 0.0 : 1.0,
                    duration: const Duration(milliseconds: 120),
                    child: const DfAppLogo(size: 36),
                  ),
                  if (_hoveringLogo)
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: palette.hover,
                        borderRadius: BorderRadius.circular(Radii.base),
                        border: Border.all(color: palette.border),
                      ),
                      child: IconButton(
                        key: const ValueKey('admin-sidebar-toggle'),
                        tooltip: 'Open sidebar',
                        padding: EdgeInsets.zero,
                        icon: Icon(Icons.menu, size: 20, color: palette.text),
                        onPressed: widget.onToggleSidebar,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      height: 64,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: palette.border)),
      ),
      child: Row(
        children: [
          const DfAppLogo(size: 36),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'DEEP FITNESS MYSORE',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelLarge
                      ?.copyWith(color: palette.text, letterSpacing: 0.6),
                ),
                Text(
                  'STAFF PORTAL',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelSmall
                      ?.copyWith(color: palette.accentText),
                ),
              ],
            ),
          ),
          IconButton(
            key: const ValueKey('admin-sidebar-toggle'),
            tooltip: widget.isDrawerLayout
                ? 'Close navigation'
                : 'Collapse sidebar',
            visualDensity: VisualDensity.compact,
            icon: Icon(
              widget.isDrawerLayout ? Icons.close : Icons.menu_open,
              size: 20,
            ),
            onPressed: widget.onToggleSidebar,
          ),
        ],
      ),
    );
  }
}

class _SidebarNavItem extends StatelessWidget {
  const _SidebarNavItem({
    required this.icon,
    required this.label,
    required this.selected,
    required this.collapsed,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final bool collapsed;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = AdminPalette.of(context);
    final bg = selected ? palette.accentSoftBg : Colors.transparent;
    final fg = selected ? palette.accentText : palette.muted;

    final item = Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Material(
        color: bg,
        borderRadius: BorderRadius.circular(10),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          hoverColor: palette.hover,
          child: Container(
            height: 44,
            padding: EdgeInsets.symmetric(horizontal: collapsed ? 0 : 12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              border: selected
                  ? Border.all(color: palette.accentText.withValues(alpha: 0.3))
                  : null,
            ),
            child: collapsed
                ? Center(child: Icon(icon, size: 20, color: fg))
                : Row(
                    children: [
                      Container(
                        width: 3,
                        height: 18,
                        decoration: BoxDecoration(
                          color: selected
                              ? palette.accentText
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(Radii.full),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Icon(icon, size: 19, color: fg),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodyMedium
                              ?.copyWith(
                                color: selected ? palette.text : palette.muted,
                                fontWeight: selected
                                    ? FontWeight.w600
                                    : FontWeight.w500,
                              ),
                        ),
                      ),
                    ],
                  ),
          ),
        ),
      ),
    );

    return collapsed ? Tooltip(message: label, child: item) : item;
  }
}

/// Section toolbar with page title, optional subtitle, and right-aligned actions.
class AdminHeader extends StatelessWidget {
  const AdminHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.action,
  });

  final String title;
  final String? subtitle;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final palette = AdminPalette.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(28, 24, 28, 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  style: Theme.of(context).textTheme.headlineMedium
                      ?.copyWith(color: palette.text),
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    subtitle!,
                    style: Theme.of(context).textTheme.bodySmall
                        ?.copyWith(color: palette.muted),
                  ),
                ],
              ],
            ),
          ),
          if (action != null) ...[const SizedBox(width: 16), action!],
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
        child: AdminActionButton(
          label: 'Load more',
          icon: Icons.expand_more,
          compact: false,
          onPressed: onTap,
        ),
      ),
    );
  }
}

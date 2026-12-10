import 'package:deepfitness/app/v2_theme.dart';
import 'package:deepfitness/core/widgets/df_network_image.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// The five top-level member tabs: Home · Workouts · Classes · Progress · Profile.
enum NavTab { home, workouts, classes, progress, profile }

extension NavTabInfo on NavTab {
  String get label => switch (this) {
    NavTab.home => 'HOME',
    NavTab.workouts => 'WORKOUTS',
    NavTab.classes => 'CLASSES',
    NavTab.progress => 'PROGRESS',
    NavTab.profile => 'PROFILE',
  };

  IconData get icon => switch (this) {
    NavTab.home => Icons.home_outlined,
    NavTab.workouts => Icons.fitness_center_rounded,
    NavTab.classes => Icons.groups_outlined,
    NavTab.progress => Icons.bar_chart_rounded,
    NavTab.profile => Icons.person_outline_rounded,
  };

  String get route => switch (this) {
    NavTab.home => '/',
    NavTab.workouts => '/plan',
    NavTab.classes => '/classes',
    NavTab.progress => '/reports',
    NavTab.profile => '/profile',
  };
}

/// Matches the active bottom navigation tab by GoRouter [location].
NavTab navTabForLocation(String location) {
  if (location.startsWith('/plan')) return NavTab.workouts;
  if (location.startsWith('/classes') || location.startsWith('/on-demand')) {
    return NavTab.classes;
  }
  if (location.startsWith('/reports') ||
      location.startsWith('/progress') ||
      location.startsWith('/personal-bests') ||
      location.startsWith('/badges') ||
      location.startsWith('/leaderboard')) {
    return NavTab.progress;
  }
  if (location.startsWith('/profile')) return NavTab.profile;
  return NavTab.home;
}

class DfBottomNav extends StatelessWidget {
  const DfBottomNav({
    super.key,
    required this.current,
    this.onSelect,
    this.profilePhotoUrl,
  });

  final NavTab current;
  final ValueChanged<NavTab>? onSelect;

  /// The member's photo, shown on the Profile tab in place of its icon.
  /// Null or empty keeps the icon.
  final String? profilePhotoUrl;

  @override
  Widget build(BuildContext context) {
    final p = context.df;
    return Container(
      padding: EdgeInsets.fromLTRB(
        10,
        8,
        10,
        MediaQuery.of(context).padding.bottom + 10,
      ),
      decoration: BoxDecoration(
        color: p.navBar,
        border: Border(top: BorderSide(color: p.navBorder)),
      ),
      child: Row(
        children: [
          for (final tab in NavTab.values) Expanded(child: _item(context, tab)),
        ],
      ),
    );
  }

  Widget _item(BuildContext context, NavTab tab) {
    final p = context.df;
    final active = tab == current;
    final activeColor = p.isDark ? p.yellow : p.purple;
    final color = active ? activeColor : p.textDim;

    return Semantics(
      selected: active,
      button: true,
      child: InkWell(
        onTap: active
            ? null
            : () {
                if (onSelect != null) {
                  onSelect!(tab);
                  return;
                }
                final router = GoRouter.maybeOf(context);
                if (router != null) {
                  router.go(tab.route);
                }
              },
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (tab == NavTab.profile &&
                  (profilePhotoUrl?.trim().isNotEmpty ?? false))
                _ProfilePhoto(
                  url: profilePhotoUrl!.trim(),
                  active: active,
                  ringColor: activeColor,
                  fallback: Icon(tab.icon, size: 22, color: color),
                )
              else
                Icon(tab.icon, size: 22, color: color),
              const SizedBox(height: 5),
              Text(
                tab.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: DfText.eyebrow(
                  size: 9.5,
                  color: color,
                ).copyWith(letterSpacing: 0.9),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The member's photo in a small circle, ringed when the tab is active;
/// [fallback] (the plain icon) if it fails to load.
class _ProfilePhoto extends StatelessWidget {
  const _ProfilePhoto({
    required this.url,
    required this.active,
    required this.ringColor,
    required this.fallback,
  });

  final String url;
  final bool active;
  final Color ringColor;
  final Widget fallback;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 24,
      height: 24,
      padding: const EdgeInsets.all(1.5),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(
          color: active ? ringColor : Colors.transparent,
          width: 1.5,
        ),
      ),
      child: ClipOval(
        child: Image(
          image: dfAvatarImageProvider(url, cacheSize: 72),
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => fallback,
        ),
      ),
    );
  }
}

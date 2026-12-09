import 'package:deepfitness/app/v2_theme.dart';
import 'package:deepfitness/core/models/member_stats.dart';
import 'package:deepfitness/core/widgets/v2/v2_kit.dart';
import 'package:deepfitness/features/progress/application/progress_providers.dart';
import 'package:deepfitness/features/progress/domain/progress_copy.dart';
import 'package:deepfitness/features/progress/presentation/progress_nav.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// Streaks and badges: the current run against the member's record, and
/// every milestone badge, earned or still locked.
class BadgesScreen extends ConsumerWidget {
  const BadgesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final statsAsync = ref.watch(memberStatsProvider);

    return DfScreen(
      header: DfTopBar(
        title: 'STREAKS & BADGES',
        subtitle: 'Milestones you have hit',
        onBack: () => backToProgress(context),
      ),
      body: statsAsync.when(
        loading: () => const Padding(
          padding: EdgeInsets.only(top: 48),
          child: Center(child: CircularProgressIndicator()),
        ),
        error: (err, _) => const DfBanner(
          tone: BannerTone.warning,
          message: 'Could not load your badges. Check your connection.',
        ),
        data: (stats) {
          final current = stats.effectiveCurrentStreak();
          final longest = stats.longestStreak > current
              ? stats.longestStreak
              : current;

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _StreakPanel(current: current, longest: longest),
              const SizedBox(height: 16),
              SectionHeader(
                title: 'BADGES',
                trailingText: badgesEarnedLine(stats),
              ),
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 3,
                  crossAxisSpacing: 10,
                  mainAxisSpacing: 10,
                  childAspectRatio: 0.88,
                ),
                itemCount: kBadgeCatalogue.length,
                itemBuilder: (_, i) {
                  final badge = kBadgeCatalogue[i];
                  return _BadgeTile(
                    badge: badge,
                    earned: stats.badges[badge.id] != null,
                  );
                },
              ),
              const SizedBox(height: 16),
            ],
          );
        },
      ),
    );
  }
}

class _StreakPanel extends StatelessWidget {
  const _StreakPanel({required this.current, required this.longest});

  final int current;
  final int longest;

  @override
  Widget build(BuildContext context) {
    final p = context.df;
    return GradientPanel(
      beamRight: 34,
      child: Row(
        children: [
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              color: p.yellow,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Icon(
              Icons.local_fire_department_rounded,
              size: 34,
              color: p.buttonFg,
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'CURRENT STREAK',
                  style: DfText.eyebrow(color: p.yellow)
                      .copyWith(letterSpacing: 1.6),
                ),
                const SizedBox(height: 2),
                RichText(
                  text: TextSpan(
                    text: '$current ',
                    style: DfText.number(40, color: p.onHero),
                    children: [
                      TextSpan(
                        text: current == 1 ? 'day' : 'days',
                        style: DfText.number(18, color: p.onHero),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  streakLine(current: current, longest: longest),
                  style: DfText.meta(color: p.onHeroMuted, size: 12),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _BadgeTile extends StatelessWidget {
  const _BadgeTile({required this.badge, required this.earned});

  final BadgeDefinition badge;
  final bool earned;

  @override
  Widget build(BuildContext context) {
    final p = context.df;
    return Semantics(
      label: '${badge.name}, ${earned ? 'earned' : 'locked'}. ${badge.note}',
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 13),
        decoration: BoxDecoration(
          color: earned ? p.yellow.withValues(alpha: 0.08) : p.surfaceMuted,
          borderRadius: BorderRadius.circular(15),
          border: Border.all(
            color: earned ? p.yellow.withValues(alpha: 0.34) : p.borderFaint,
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: earned ? p.yellow : p.iconTileBg,
                borderRadius: BorderRadius.circular(13),
              ),
              child: Icon(
                earned ? _iconForBadge(badge.id) : Icons.lock_outline_rounded,
                size: 21,
                color: earned ? p.buttonFg : p.textFaint,
              ),
            ),
            const SizedBox(height: 9),
            Text(
              badge.name,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: DfText.label(
                color: earned ? p.text : p.textDim,
                size: 11,
              ).copyWith(fontWeight: FontWeight.w700, height: 1.25),
            ),
            const SizedBox(height: 3),
            Text(
              badge.note,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: DfText.meta(color: p.textDim, size: 9.5),
            ),
          ],
        ),
      ),
    );
  }

  static IconData _iconForBadge(String id) => switch (id) {
    'first_session' => Icons.flag_rounded,
    'iron_week' => Icons.fitness_center_rounded,
    'streak_10' => Icons.local_fire_department_rounded,
    'streak_30' => Icons.whatshot_rounded,
    'century' => Icons.workspace_premium_rounded,
    'early_riser' => Icons.wb_sunny_rounded,
    'class_regular' => Icons.groups_rounded,
    'heavy_hitter' => Icons.bolt_rounded,
    'year_one' => Icons.emoji_events_rounded,
    _ => Icons.stars_rounded,
  };
}

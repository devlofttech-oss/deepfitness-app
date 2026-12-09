import 'package:deepfitness/app/v2_theme.dart';
import 'package:deepfitness/core/models/member_stats.dart';
import 'package:deepfitness/core/utils/ist_time.dart';
import 'package:deepfitness/core/widgets/v2/v2_kit.dart';
import 'package:deepfitness/features/auth/application/auth_controller.dart';
import 'package:deepfitness/features/auth/data/member_repository.dart';
import 'package:deepfitness/features/progress/application/progress_providers.dart';
import 'package:deepfitness/features/progress/domain/progress_copy.dart';
import 'package:deepfitness/features/progress/presentation/progress_nav.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// The club leaderboard, ranked by sessions completed this month or all
/// time. Members opt in first; only their name, coach and count are shown.
class LeaderboardScreen extends ConsumerStatefulWidget {
  const LeaderboardScreen({super.key});

  @override
  ConsumerState<LeaderboardScreen> createState() => _LeaderboardScreenState();
}

class _LeaderboardScreenState extends ConsumerState<LeaderboardScreen> {
  int _tab = 0; // 0 = This month, 1 = All time
  bool _toggling = false;

  @override
  Widget build(BuildContext context) {
    final p = context.df;
    final auth = ref.watch(authControllerProvider).value;
    final member = auth?.member;

    if (member != null && !member.showOnLeaderboard) {
      return DfScreen(
        header: DfTopBar(
          title: 'LEADERBOARD',
          subtitle: 'Deep Fitness Mysore',
          onBack: () => backToProgress(context),
        ),
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            GradientPanel(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.leaderboard_rounded, color: p.yellow, size: 34),
                  const SizedBox(height: 12),
                  Text(
                    'JOIN THE CLUB LEADERBOARD',
                    style: DfText.h2(color: p.onHero),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Compare monthly and all-time workout sessions with fellow Mysore members. Opting in shows only your first name, coach, and session count.',
                    style: DfText.body(color: p.onHeroMuted),
                  ),
                ],
              ),
            ),
            const SizedBox(height: DfSpacing.lg),
            const DfBanner(
              icon: Icons.visibility_outlined,
              tone: BannerTone.info,
              message: 'You can opt out any time in Settings, under Show on club leaderboard.',
            ),
          ],
        ),
        footer: PrimaryButton(
          label: 'JOIN LEADERBOARD',
          icon: Icons.check_rounded,
          isLoading: _toggling,
          onPressed: _toggling ? null : () => _joinLeaderboard(member.id),
        ),
      );
    }

    final monthly = _tab == 0;
    final entriesAsync = monthly
        ? ref.watch(monthlyLeaderboardProvider)
        : ref.watch(allTimeLeaderboardProvider);
    final month = formatIstMonth(DateTime.now());

    return DfScreen(
      header: DfTopBar(
        title: 'LEADERBOARD',
        subtitle: 'Deep Fitness Mysore · ${monthly ? month : 'all time'}',
        onBack: () => backToProgress(context),
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SegmentedControl(
            items: const ['THIS MONTH', 'ALL TIME'],
            selectedIndex: _tab,
            height: 38,
            onChanged: (i) => setState(() => _tab = i),
          ),
          const SizedBox(height: 14),
          entriesAsync.when(
            loading: () => const Padding(
              padding: EdgeInsets.only(top: 48),
              child: Center(child: CircularProgressIndicator()),
            ),
            error: (err, _) => const DfBanner(
              tone: BannerTone.warning,
              message: 'Could not load the standings. Check your connection.',
            ),
            data: (entries) {
              final myIndex = member == null
                  ? -1
                  : entries.indexWhere((e) => e.uid == member.id);

              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _RankPanel(
                    entries: entries,
                    myIndex: myIndex,
                    period: monthly ? month.toUpperCase() : 'ALL TIME',
                  ),
                  const SizedBox(height: 14),
                  if (entries.isEmpty)
                    DfCard(
                      child: Text(
                        'No sessions on the board yet.',
                        style: DfText.body(color: p.textMuted),
                      ),
                    )
                  else
                    for (var i = 0; i < entries.length; i++) ...[
                      _LeaderRow(
                        rank: i + 1,
                        entry: entries[i],
                        isSelf: i == myIndex,
                      ),
                      const SizedBox(height: 8),
                    ],
                  const SizedBox(height: 6),
                  Text(
                    monthly
                        ? 'Ranked by sessions completed. Resets on the first of each month.'
                        : 'Ranked by all sessions completed.',
                    textAlign: TextAlign.center,
                    style: DfText.meta(color: p.textDim, size: 11),
                  ),
                  const SizedBox(height: 12),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Future<void> _joinLeaderboard(String uid) async {
    setState(() => _toggling = true);
    try {
      await ref
          .read(memberRepositoryProvider)
          .setShowOnLeaderboard(uid: uid, show: true);
    } finally {
      if (mounted) setState(() => _toggling = false);
    }
  }
}

class _RankPanel extends StatelessWidget {
  const _RankPanel({
    required this.entries,
    required this.myIndex,
    required this.period,
  });

  final List<LeaderboardEntry> entries;
  final int myIndex;
  final String period;

  @override
  Widget build(BuildContext context) {
    final p = context.df;
    final ranked = myIndex >= 0;

    return GradientPanel(
      beamRight: 26,
      radius: 18,
      padding: const EdgeInsets.symmetric(horizontal: 17, vertical: 15),
      child: Row(
        children: [
          Text(
            ranked ? '#${myIndex + 1}' : '—',
            style: DfText.number(34, color: p.yellow),
          ),
          const SizedBox(width: 15),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'YOUR RANK · $period',
                  style: DfText.eyebrow(color: p.yellow)
                      .copyWith(letterSpacing: 1.5),
                ),
                const SizedBox(height: 3),
                Text(
                  ranked
                      ? rankGapLine(entries, myIndex)
                      : 'Finish a workout to get on the board',
                  style: DfText.meta(color: p.onHeroMuted, size: 13),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _LeaderRow extends StatelessWidget {
  const _LeaderRow({
    required this.rank,
    required this.entry,
    required this.isSelf,
  });

  final int rank;
  final LeaderboardEntry entry;
  final bool isSelf;

  @override
  Widget build(BuildContext context) {
    final p = context.df;
    final name = isSelf
        ? 'You'
        : (entry.displayName.trim().isEmpty
              ? 'Member'
              : entry.displayName.trim());
    final coach = entry.trainerName.trim();
    final sessions =
        '${entry.sessions} session${entry.sessions == 1 ? '' : 's'}';

    return DfCard(
      radius: 13,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      background: isSelf ? p.yellow.withValues(alpha: 0.1) : p.surface,
      borderColor: isSelf ? p.yellow : p.border,
      child: Row(
        children: [
          SizedBox(
            width: 26,
            child: Text(
              '$rank',
              style: DfText.number(
                17,
                color: isSelf ? p.yellow : (rank <= 3 ? p.text : p.textFaint),
              ),
            ),
          ),
          const SizedBox(width: 13),
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: isSelf ? p.yellow : p.iconTileBg,
              shape: BoxShape.circle,
            ),
            child: Center(
              child: Text(
                name.substring(0, 1).toUpperCase(),
                style: DfText.number(
                  14,
                  color: isSelf ? p.buttonFg : p.textLilac,
                ),
              ),
            ),
          ),
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  name,
                  style: DfText.label(color: isSelf ? p.yellow : p.text),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 1),
                Text(
                  coach.isEmpty ? sessions : 'Coach $coach · $sessions',
                  style: DfText.meta(color: p.textDim, size: 11),
                ),
              ],
            ),
          ),
          Text(
            '${entry.sessions}',
            style: DfText.number(18, color: isSelf ? p.yellow : p.text),
          ),
        ],
      ),
    );
  }
}

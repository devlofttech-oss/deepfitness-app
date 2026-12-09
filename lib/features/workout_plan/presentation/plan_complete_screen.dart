import 'package:deepfitness/app/v2_theme.dart';
import 'package:deepfitness/core/models/assigned_plan.dart';
import 'package:deepfitness/core/models/member.dart';
import 'package:deepfitness/core/models/member_stats.dart';
import 'package:deepfitness/core/utils/ist_time.dart';
import 'package:deepfitness/core/utils/units.dart';
import 'package:deepfitness/core/widgets/v2/v2_kit.dart';
import 'package:deepfitness/features/auth/application/auth_controller.dart';
import 'package:deepfitness/features/progress/application/progress_providers.dart';
import 'package:deepfitness/features/workout_plan/application/active_workout_controller.dart';
import 'package:deepfitness/features/workout_plan/application/assigned_plan_controller.dart';
import 'package:deepfitness/features/workout_plan/presentation/workout_ui_helpers.dart';
import 'package:deepfitness/features/workout_report/presentation/share_summary.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// The line under SESSION COMPLETE: the streak, then what opened next.
///
/// `That is 4 days in a row. Day 4 · Conditioning is now unlocked.` Parts
/// with nothing true to say are left out, and an empty string means the
/// line is not shown at all.
@visibleForTesting
String sessionCompleteLine({
  required int streak,
  PlanDayGroup? nextDay,
  bool planFinished = false,
  String planTitle = '',
}) {
  final parts = <String>[
    if (streak >= 2) 'That is $streak days in a row.',
    if (planFinished)
      planTitle.isEmpty
          ? 'That was the last day of your plan.'
          : 'That was the last day of $planTitle.'
    else if (nextDay != null)
      'Day ${nextDay.day}'
          '${nextDay.title.trim().isEmpty ? '' : ' · ${nextDay.title.trim()}'}'
          ' is now unlocked.',
  ];
  return parts.join(' ');
}

/// What a new personal best beat: `Beat your 28 October best by 2 reps`.
@visibleForTesting
String personalBestBeatLine(SessionPersonalBestHit hit, WeightUnit unit) {
  final prevWeight = hit.previousWeightKg;
  final prevReps = hit.previousReps;
  if (prevWeight == null && prevReps == null) {
    return 'Your first logged best on this lift';
  }
  final when = hit.previousAchievedAt == null
      ? 'previous'
      : formatIstDateLong(hit.previousAchievedAt!);
  final weightGain = hit.weightKg - (prevWeight ?? 0);
  final by = weightGain > 0.001
      ? formatWeight(weightGain, unit)
      : () {
          final reps = hit.reps - (prevReps ?? 0);
          return '$reps rep${reps == 1 ? '' : 's'}';
        }();
  return 'Beat your $when best by $by';
}

/// The badge earned during this session, if any: one whose `earnedAt` is
/// after the workout started. The stats trigger writes it a moment after
/// the last log, so this appears live.
@visibleForTesting
BadgeDefinition? badgeEarnedSince(MemberStats? stats, DateTime? since) {
  if (stats == null || since == null) return null;
  BadgeDefinition? latest;
  DateTime? latestAt;
  for (final badge in kBadgeCatalogue) {
    final at = stats.badges[badge.id];
    if (at == null || at.isBefore(since)) continue;
    if (latestAt == null || at.isAfter(latestAt)) {
      latest = badge;
      latestAt = at;
    }
  }
  return latest;
}

/// Session Complete: duration, sets and volume, a personal best beaten, a
/// badge earned, what unlocked next, share and Done.
class PlanCompleteScreen extends ConsumerStatefulWidget {
  const PlanCompleteScreen({super.key});

  @override
  ConsumerState<PlanCompleteScreen> createState() => _PlanCompleteScreenState();
}

class _PlanCompleteScreenState extends ConsumerState<PlanCompleteScreen> {
  final _shareKey = GlobalKey();
  late final DateTime _completedAt = DateTime.now();

  void _done() {
    ref.read(activeWorkoutSessionProvider.notifier).reset();
    context.go('/');
  }

  @override
  Widget build(BuildContext context) {
    final p = context.df;
    final auth = ref.watch(authControllerProvider).value;
    final unit = auth?.member?.preferredUnit ?? WeightUnit.kg;
    final session = ref.watch(activeWorkoutSessionProvider);
    final plan = ref.watch(planOnScreenProvider).asData?.value;
    final stats = ref.watch(memberStatsProvider).asData?.value;

    final durationLabel = session == null
        ? '—'
        : formatClockDuration(_completedAt.difference(session.startedAt));
    final setsLabel = '${session?.setsDone ?? 0}';
    final volume = session?.volumeKg ?? 0;
    final volumeLabel = volume > 0
        ? formatGroupedWhole(kgToDisplay(volume, unit))
        : '—';

    // The plan has already advanced, so the day just finished is the last
    // one behind currentIndex, and the one now open is what unlocked.
    final groups = plan?.dayGroups ?? const <PlanDayGroup>[];
    final finished = groups
        .where((g) => g.endIndex < (plan?.currentIndex ?? 0))
        .lastOrNull;
    final nextDay = groups.where((g) => g.isCurrent).firstOrNull;
    final dayTitle = finished?.title.trim() ?? '';
    final eyebrow = finished != null
        ? 'DAY ${finished.day}${dayTitle.isEmpty ? '' : ' · ${dayTitle.toUpperCase()}'}'
        : (session?.dayLabel.isNotEmpty ?? false)
        ? session!.dayLabel.toUpperCase()
        : 'WORKOUT';
    final line = sessionCompleteLine(
      streak: stats?.currentStreak ?? 0,
      nextDay: nextDay,
      planFinished: plan?.isComplete ?? false,
      planTitle: plan?.title ?? '',
    );

    final bestHit = session?.bestHit;
    final badge = badgeEarnedSince(stats, session?.startedAt);

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _done();
      },
      child: DfScreen(
        bodyPadding: const EdgeInsets.fromLTRB(20, 30, 20, 10),
        body: RepaintBoundary(
          key: _shareKey,
          child: Container(
            color: p.bg,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 92,
                    height: 92,
                    decoration: BoxDecoration(
                      color: p.yellow,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.check_rounded,
                      size: 50,
                      color: p.buttonFg,
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                Text(
                  eyebrow,
                  textAlign: TextAlign.center,
                  style: DfText.eyebrow(
                    color: p.isDark ? p.yellow : p.purple,
                    size: 11,
                  ).copyWith(letterSpacing: 2.2),
                ),
                const SizedBox(height: 8),
                Text(
                  'SESSION\nCOMPLETE',
                  textAlign: TextAlign.center,
                  style: DfText.h1(color: p.text).copyWith(fontSize: 40),
                ),
                if (line.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text(
                    line,
                    textAlign: TextAlign.center,
                    style: DfText.body(color: p.textMuted),
                  ),
                ],
                const SizedBox(height: 26),
                Row(
                  children: [
                    Expanded(
                      child: StatTile(
                        value: durationLabel,
                        label: 'DURATION',
                        valueSize: 24,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: StatTile(
                        value: setsLabel,
                        label: 'SETS DONE',
                        valueSize: 24,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: StatTile(
                        value: volumeLabel,
                        label: '${weightUnitLabel(unit).toUpperCase()} VOLUME',
                        valueColor: p.isDark ? p.yellow : p.purple,
                        valueSize: 24,
                      ),
                    ),
                  ],
                ),
                if (bestHit != null) ...[
                  const SizedBox(height: 14),
                  GradientPanel(
                    beamRight: 24,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 17,
                      vertical: 15,
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: p.yellow,
                            borderRadius: BorderRadius.circular(13),
                          ),
                          child: Icon(
                            Icons.emoji_events_outlined,
                            size: 24,
                            color: p.buttonFg,
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                'NEW PERSONAL BEST',
                                style: DfText.eyebrow(
                                  color: p.yellow,
                                  size: 10,
                                ).copyWith(letterSpacing: 1.6),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                [
                                  bestHit.exerciseName.toUpperCase(),
                                  '${bestHit.reps} REPS'
                                      '${bestHit.weightKg > 0 ? ' @ ${formatWeight(bestHit.weightKg, unit).toUpperCase()}' : ''}',
                                ].join(' · '),
                                style: DfText.h4(color: p.onHero)
                                    .copyWith(fontSize: 19),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                personalBestBeatLine(bestHit, unit),
                                style: DfText.meta(
                                  color: p.onHeroMuted,
                                  size: 11.5,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                if (badge != null) ...[
                  const SizedBox(height: 14),
                  DfCard(
                    padding: const EdgeInsets.all(14),
                    onTap: () => context.push('/badges'),
                    child: Row(
                      children: [
                        Container(
                          width: 42,
                          height: 42,
                          decoration: BoxDecoration(
                            color: p.yellow.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Icon(
                            Icons.workspace_premium_outlined,
                            size: 22,
                            color: p.yellow,
                          ),
                        ),
                        const SizedBox(width: 13),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                'BADGE UNLOCKED',
                                style: DfText.number(17, color: p.text),
                              ),
                              const SizedBox(height: 1),
                              Text(
                                '${badge.name} · ${badge.note}',
                                style: DfText.meta(
                                  color: p.textMuted,
                                  size: 11.5,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        footer: Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Row(
            children: [
              IconSquareButton(
                icon: Icons.ios_share_rounded,
                semanticLabel: 'Share summary',
                size: 52,
                borderColor: p.borderStrong,
                onPressed: () => shareSummary(
                  boundaryKey: _shareKey,
                  text:
                      'Finished ${eyebrow.toLowerCase()} at Deep Fitness '
                      'Mysore: $setsLabel sets'
                      '${volume > 0 ? ', ${formatWeight(volume, unit)} lifted' : ''}.',
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: PrimaryButton(
                  label: 'DONE',
                  icon: Icons.check_rounded,
                  onPressed: _done,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

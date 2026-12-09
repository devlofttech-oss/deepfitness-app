import 'package:deepfitness/app/v2_theme.dart';
import 'package:deepfitness/core/models/member.dart';
import 'package:deepfitness/core/utils/ist_time.dart';
import 'package:deepfitness/core/services/analytics_events.dart';
import 'package:deepfitness/core/utils/units.dart';
import 'package:deepfitness/core/widgets/df_chrome.dart' show DfAppLogo;
import 'package:deepfitness/core/widgets/v2/v2_kit.dart';
import 'package:deepfitness/features/auth/application/auth_controller.dart';
import 'package:deepfitness/features/progress/application/progress_providers.dart';
import 'package:deepfitness/features/progress/domain/progress_copy.dart';
import 'package:deepfitness/features/workout_report/data/report_repository.dart';
import 'package:deepfitness/features/workout_report/domain/report_range.dart';
import 'package:deepfitness/features/workout_report/domain/workout_report.dart';
import 'package:deepfitness/features/workout_report/presentation/report_controller.dart';
import 'package:deepfitness/features/workout_report/presentation/share_summary.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// Progress Hub & workout reports (`WEEK`, `MONTH`, `CUSTOM`) plus direct links
/// to Personal Bests, Streaks & Badges, Weight Log, Leaderboard, and Progress Photos.
class ReportScreen extends ConsumerStatefulWidget {
  const ReportScreen({super.key});

  @override
  ConsumerState<ReportScreen> createState() => _ReportScreenState();
}

class _ReportScreenState extends ConsumerState<ReportScreen> {
  final _summaryKey = GlobalKey();

  Future<void> _pickCustomRange() async {
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
    );
    if (picked == null) return;
    ref
        .read(reportRangeProvider.notifier)
        .select(ReportRange.custom(from: picked.start, to: picked.end));
  }

  @override
  Widget build(BuildContext context) {
    final p = context.df;
    final range = ref.watch(reportRangeProvider);
    final report = ref.watch(workoutReportProvider);

    ref.listen(workoutReportProvider, (previous, next) {
      if (next.hasValue && !next.isLoading && previous?.isLoading != false) {
        ref
            .read(analyticsEventsProvider)
            .reportViewed(ref.read(reportRangeProvider).kind.name);
      }
    });

    final selectedIndex = switch (range.kind) {
      ReportRangeKind.week => 0,
      ReportRangeKind.month => 1,
      ReportRangeKind.custom => 2,
    };

    return DfScreen(
      header: DfTopBar(
        showBack: false,
        title: 'YOUR PROGRESS',
        subtitle: rangeSpanLabel(range),
        action: (report.hasValue && !report.requireValue.isEmpty)
            ? IconSquareButton(
                icon: Icons.ios_share,
                semanticLabel: 'Share summary',
                onPressed: () => shareSummary(
                  boundaryKey: _summaryKey,
                  text:
                      'My Deep Fitness Mysore progress, '
                      '${range.label.toLowerCase()}.',
                ),
              )
            : null,
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SegmentedControl(
            items: const ['WEEK', 'MONTH', 'CUSTOM'],
            selectedIndex: selectedIndex,
            onChanged: (idx) {
              if (idx == 0) {
                ref
                    .read(reportRangeProvider.notifier)
                    .select(ReportRange.week());
              } else if (idx == 1) {
                ref
                    .read(reportRangeProvider.notifier)
                    .select(ReportRange.month());
              } else {
                _pickCustomRange();
              }
            },
          ),
          const SizedBox(height: DfSpacing.lg),
          report.when(
            loading: () => const Padding(
              padding: EdgeInsets.symmetric(vertical: 48),
              child: Center(child: CircularProgressIndicator()),
            ),
            error: (_, _) => const DfBanner(
              icon: Icons.wifi_off_rounded,
              tone: BannerTone.warning,
              message: 'Could not load your progress. Check your connection and try again.',
            ),
            data: (data) => data.isEmpty
                ? DfCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(Icons.insights_rounded, color: p.yellow),
                            const SizedBox(width: 10),
                            Text(
                              'NOTHING LOGGED IN THIS PERIOD',
                              style: DfText.h4(color: p.text),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Finish an exercise in your workout plan and your metrics will appear here.',
                          style: DfText.body(color: p.textMuted),
                        ),
                      ],
                    ),
                  )
                : RepaintBoundary(
                    key: _summaryKey,
                    child: ReportSummary(
                      report: data,
                      unit:
                          ref
                              .watch(authControllerProvider)
                              .value
                              ?.member
                              ?.preferredUnit ??
                          WeightUnit.kg,
                    ),
                  ),
          ),
          const SizedBox(height: 13),
          const _ProgressHubLinks(),
          const SizedBox(height: 16),
        ],
      ),
    );
  }
}

class _ProgressHubLinks extends ConsumerWidget {
  const _ProgressHubLinks();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authControllerProvider).asData?.value;
    final member = auth?.member;
    final unit = member?.preferredUnit ?? WeightUnit.kg;
    final stats = ref.watch(memberStatsProvider).asData?.value;
    final measurements = ref.watch(measurementsProvider).asData?.value;
    final photos = ref.watch(progressPhotosProvider).asData?.value;

    final pbCount = stats?.personalBests.length ?? 0;
    final pbNew =
        stats?.personalBests.values.where((p) => p.isNewThisMonth()).length ??
        0;
    final pbSubtitle = pbCount == 0
        ? 'Tracked automatically from logged sets'
        : pbNew > 0
        ? '$pbNew beaten this month'
        : '$pbCount lift${pbCount == 1 ? '' : 's'} tracked';

    final badgeSubtitle = badgesEarnedLine(stats);

    final weightSubtitle = (measurements != null && measurements.isNotEmpty)
        ? weightHubLine(measurements, unit)
        : (member?.currentWeight ?? 0) > 0
        ? '${bodyWeight(member!.currentWeight, unit)} ${weightUnitLabel(unit)} · from your profile'
        : 'Track weigh-ins and BMI';

    final optedIn = member?.showOnLeaderboard ?? false;
    final board = optedIn
        ? ref.watch(monthlyLeaderboardProvider).asData?.value
        : null;
    final myPlace = (board == null || member == null)
        ? -1
        : board.indexWhere((e) => e.uid == member.id);
    final month = formatIstMonth(DateTime.now());
    final leaderboardSubtitle = !optedIn
        ? 'Opt in to see the club standings'
        : myPlace >= 0
        ? 'You are ${ordinal(myPlace + 1)} in $month'
        : 'Not on the board yet in $month';

    final photoCount = photos?.length ?? 0;
    final photoSubtitle = photoCount == 0
        ? 'Private before and after timeline'
        : '$photoCount ${photoCount == 1 ? 'photo' : 'photos'} · private to you';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DfNavRow(
          icon: Icons.emoji_events_outlined,
          label: 'Personal bests',
          subtitle: pbSubtitle,
          onTap: () => context.push('/personal-bests'),
        ),
        const SizedBox(height: 8),
        DfNavRow(
          icon: Icons.local_fire_department_outlined,
          label: 'Streaks and badges',
          subtitle: badgeSubtitle,
          onTap: () => context.push('/badges'),
        ),
        const SizedBox(height: 8),
        DfNavRow(
          icon: Icons.monitor_weight_outlined,
          label: 'Weight log',
          subtitle: weightSubtitle,
          onTap: () => context.push('/weight-log'),
        ),
        const SizedBox(height: 8),
        DfNavRow(
          icon: Icons.leaderboard_outlined,
          label: 'Monthly leaderboard',
          subtitle: leaderboardSubtitle,
          onTap: () => context.push('/leaderboard'),
        ),
        const SizedBox(height: 8),
        DfNavRow(
          icon: Icons.photo_camera_outlined,
          label: 'Progress photos',
          subtitle: photoSubtitle,
          onTap: () => context.push('/progress-photos'),
        ),
      ],
    );
  }
}

/// Shareable report card summarizing completion rate, streak, volume, daily
/// sets chart, per-plan rates, and skip breakdown.
class ReportSummary extends StatelessWidget {
  const ReportSummary({
    super.key,
    required this.report,
    this.unit = WeightUnit.kg,
  });

  final WorkoutReport report;
  final WeightUnit unit;

  @override
  Widget build(BuildContext context) {
    final p = context.df;
    final completionPct = (report.completionRate * 100).round();
    final lifted = report.volumeKg > 0;
    final bars = lifted
        ? volumeBars(report.daily, unit)
        : _buildDailyBars(report.daily);

    return Container(
      color: p.bg,
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (report.truncated) ...[
            DfBanner(
              tone: BannerTone.warning,
              message:
                  'Earlier days in this range were left out. Figures use the latest ${ReportRepository.logCap} logs.',
            ),
            const SizedBox(height: 12),
          ],
          GradientPanel(
            beamRight: 30,
            padding: const EdgeInsets.all(17),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'COMPLETION RATE',
                            style: DfText.eyebrow(color: p.yellow)
                                .copyWith(letterSpacing: 1.6),
                          ),
                          const SizedBox(height: 4),
                          RichText(
                            text: TextSpan(
                              text: '$completionPct',
                              style: DfText.number(42, color: p.onHero),
                              children: [
                                TextSpan(
                                  text: '%',
                                  style: DfText.number(22, color: p.onHero),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '${report.completed} completed · ${report.skipped} skipped',
                            style: DfText.meta(
                              color: p.onHeroMuted,
                              size: 11.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'CONSISTENCY',
                          style: DfText.eyebrow(
                            color: p.textLilac,
                            size: 10,
                          ).copyWith(letterSpacing: 1.4),
                        ),
                        const SizedBox(height: 3),
                        RichText(
                          text: TextSpan(
                            text: '${report.activeDays}',
                            style: DfText.number(24, color: p.onHero),
                            children: [
                              TextSpan(
                                text: '/${report.range.days} days',
                                style: DfText.number(14, color: p.onHero),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 13),
                DfProgressBar(
                  value: report.completionRate,
                  background: Colors.black.withValues(alpha: 0.42),
                ),
              ],
            ),
          ),
          const SizedBox(height: 13),
          Row(
            children: [
              Expanded(
                child: StatTile(
                  value: '${report.currentStreak}',
                  label: 'DAY STREAK',
                  valueColor: p.yellow,
                  onTap: () => context.push('/badges'),
                ),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: StatTile(
                  value: '${report.totalSets}',
                  label: 'SETS DONE',
                  onTap: () => context.push('/personal-bests'),
                ),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: StatTile(value: '${report.skipped}', label: 'SKIPS'),
              ),
            ],
          ),
          if (report.daily.isNotEmpty) ...[
            const SizedBox(height: 13),
            DfCard(
              radius: 18,
              padding: const EdgeInsets.all(15),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SectionHeader(
                    title: lifted ? 'VOLUME LIFTED' : 'SETS COMPLETED',
                    trailingText: lifted
                        ? '${formatGroupedWhole(kgToDisplay(report.volumeKg, unit))} ${weightUnitLabel(unit)} total'
                        : '${report.totalSets} total',
                  ),
                  SimpleBarChart(bars: bars),
                ],
              ),
            ),
          ],
          if (report.missingRepCounts) ...[
            const SizedBox(height: 8),
            Text(
              'Older sessions have no rep count, so they add no volume.',
              style: DfText.meta(color: p.textDim, size: 11),
            ),
          ],
          if (report.perPlan.isNotEmpty) ...[
            const SizedBox(height: 16),
            const SectionHeader(title: 'BY PLAN'),
            for (final plan in report.perPlan) ...[
              _BreakdownRow(
                label: plan.title,
                detail: '${plan.completed} of ${plan.logged} completed',
                value: '${(plan.rate * 100).round()}%',
              ),
              const SizedBox(height: 8),
            ],
          ],
          if (report.skipsByReason.isNotEmpty) ...[
            const SizedBox(height: 12),
            SectionHeader(title: 'SKIPPED (${report.skipped})'),
            for (final entry in report.skipsByReason.entries) ...[
              _BreakdownRow(label: entry.key, value: '${entry.value}'),
              const SizedBox(height: 8),
            ],
          ],
          // Signs the card when it is shared as an image.
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const DfAppLogo(size: 18),
              const SizedBox(width: 7),
              Text(
                'DEEP FITNESS MYSORE',
                style: DfText.eyebrow(color: p.textDim, size: 9),
              ),
            ],
          ),
        ],
      ),
    );
  }

  static List<ChartBar> _buildDailyBars(List<DailyActivity> daily) {
    final visible = daily.length > 7 ? daily.sublist(daily.length - 7) : daily;
    final peak = visible.fold<int>(0, (acc, d) => d.sets > acc ? d.sets : acc);
    return [
      for (final d in visible)
        (
          label: 'MTWTFSS'[d.day.weekday - 1],
          factor: peak == 0 ? 0.0 : d.sets / peak,
          value: d.sets > 0 ? '${d.sets}' : null,
        ),
    ];
  }
}

/// Whole number with thousands separators, e.g. `12,450`.
String formatThousands(int value) {
  final digits = value.abs().toString();
  final grouped = digits.replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (_) => ',',
  );
  return value < 0 ? '-$grouped' : grouped;
}

class _BreakdownRow extends StatelessWidget {
  const _BreakdownRow({required this.label, required this.value, this.detail});

  final String label;
  final String value;
  final String? detail;

  @override
  Widget build(BuildContext context) {
    final p = context.df;
    return DfCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: DfText.label(color: p.textSoft)),
                if (detail != null)
                  Text(detail!, style: DfText.meta(color: p.textDim, size: 11)),
              ],
            ),
          ),
          Text(value, style: DfText.h4(color: p.yellow)),
        ],
      ),
    );
  }
}

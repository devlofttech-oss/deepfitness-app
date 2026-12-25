import 'package:deepfitness/app/v2_theme.dart';
import 'package:deepfitness/core/models/assigned_plan.dart';
import 'package:deepfitness/core/models/completion_log.dart';
import 'package:deepfitness/core/utils/ist_time.dart';
import 'package:deepfitness/core/widgets/v2/v2_kit.dart';
import 'package:deepfitness/features/auth/application/auth_controller.dart';
import 'package:deepfitness/features/workout_plan/application/active_workout_controller.dart';
import 'package:deepfitness/features/workout_plan/application/assigned_plan_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// The weeks shown as chips: at most four, a window around [current] so a
/// long block does not crowd the row (`WK 3 · WK 4 · WK 5 · WK 6`).
@visibleForTesting
List<int> visibleWeeks(int current, int total) {
  if (total <= 4) return [for (var w = 1; w <= total; w++) w];
  final start = (current - 1).clamp(1, total - 3);
  return [for (var w = start; w < start + 4; w++) w];
}

/// The line under a day's name: `Completed Monday · 6 exercises`,
/// `Today · 7 exercises · 55 min`, or `Unlocks after day 3`. [previous] is
/// the day group just before this one, which must be finished first.
@visibleForTesting
String dayRowMeta(
  PlanDayGroup group, {
  DateTime? completedAt,
  PlanDayGroup? previous,
}) {
  final count = group.exercises.length;
  final exercises = '$count exercise${count == 1 ? '' : 's'}';
  if (group.isDone) {
    final when = completedAt == null
        ? 'Completed'
        : sameIstDay(completedAt, DateTime.now())
        ? 'Completed today'
        : 'Completed ${formatIstWeekday(completedAt)}';
    return '$when · $exercises';
  }
  if (group.isLocked) {
    return 'Unlocks after ${unlockAfterLabel(group, previous)}';
  }
  final done = group.completedCount;
  final minutes = group.estimatedMinutes;
  return [
    'Today',
    done > 0 ? '$done of $count done' : exercises,
    if (minutes > 0) '$minutes min',
  ].join(' · ');
}

/// The day that has to be finished before [group] opens: `day 3`, or
/// `week 1 day 4` when it sits in the week before.
@visibleForTesting
String unlockAfterLabel(PlanDayGroup group, PlanDayGroup? previous) {
  if (previous == null) return 'day ${group.day > 1 ? group.day - 1 : 1}';
  return previous.week == group.week
      ? 'day ${previous.day}'
      : 'week ${previous.week} day ${previous.day}';
}

/// Workouts / My Plan: the block, its weeks, and the days of the chosen
/// week, which unlock one at a time.
class PlanV2Screen extends ConsumerStatefulWidget {
  const PlanV2Screen({super.key});

  @override
  ConsumerState<PlanV2Screen> createState() => _PlanV2ScreenState();
}

class _PlanV2ScreenState extends ConsumerState<PlanV2Screen> {
  int? _selectedWeek;
  String? _lastPlanId;

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authControllerProvider).value;
    final member = auth?.member;
    final planAsync = ref.watch(planOnScreenProvider);
    final selectedPlanId = ref.watch(selectedPlanIdProvider);

    final plan = planAsync.asData?.value;
    final historyAction = IconSquareButton(
      icon: Icons.history_rounded,
      semanticLabel: 'Plan history',
      onPressed: () => context.push('/plan/history'),
    );
    final schedule = plan?.schedule;
    final subtitle = schedule != null
        ? [
            if ((plan?.category ?? '').isNotEmpty) plan!.category,
            schedule.summaryLabel,
          ].join(' · ')
        : 'Sequential unlock · finish one to open the next';

    if (planAsync.isLoading && plan == null) {
      return DfScreen(
        header: DfTopBar(
          showBack: false,
          title: 'MY PLAN',
          subtitle: subtitle,
          action: historyAction,
        ),
        body: const Padding(
          padding: EdgeInsets.only(top: 48),
          child: Center(child: CircularProgressIndicator()),
        ),
      );
    }

    if (plan == null && planAsync.hasError) {
      return DfScreen(
        header: DfTopBar(
          showBack: false,
          title: 'MY PLAN',
          subtitle: 'Personal training',
          action: historyAction,
        ),
        body: DfCard(
          leadingAccent: context.df.danger,
          borderColor: context.df.borderStrong,
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'COULD NOT LOAD WORKOUT PLAN',
                style: DfText.h4(color: context.df.text),
              ),
              const SizedBox(height: 4),
              Text(
                '${planAsync.error}',
                style: DfText.meta(color: context.df.textMuted),
              ),
            ],
          ),
        ),
      );
    }

    if (plan == null) {
      return DfScreen(
        header: DfTopBar(
          showBack: false,
          title: 'MY PLAN',
          subtitle: 'Personal training',
          action: historyAction,
        ),
        body: _EmptyPlanBody(onHistory: () => context.push('/plan/history')),
      );
    }

    if (_lastPlanId != plan.base.id) {
      _lastPlanId = plan.base.id;
      _selectedWeek = plan.currentWeek;
    }

    final groups = plan.dayGroups;
    final maxWeek = groups.isEmpty
        ? 1
        : groups.map((g) => g.week).reduce((a, b) => a > b ? a : b);
    final activeWeek = (_selectedWeek ?? plan.currentWeek).clamp(1, maxWeek);
    final weekGroups = groups.where((g) => g.week == activeWeek).toList();
    final currentDayGroup = _currentDayGroup(groups);
    final logs = ref.watch(planLogsProvider(plan.base.id)).value ?? const [];
    final weeks = visibleWeeks(activeWeek, maxWeek);

    return DfScreen(
      header: DfTopBar(
        showBack: false,
        title: 'MY PLAN',
        subtitle: subtitle,
        action: historyAction,
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (member?.isLapsed ?? false) ...[
            DfBanner(
              icon: Icons.lock_clock_outlined,
              tone: BannerTone.warning,
              message: 'Your membership has lapsed. Renew to unlock exercise logging and check-ins.',
            ),
            const SizedBox(height: DfSpacing.gap),
          ],
          if (selectedPlanId != null) ...[
            _ViewingPastBanner(
              onBackToCurrent: () =>
                  ref.read(selectedPlanIdProvider.notifier).select(null),
            ),
            const SizedBox(height: DfSpacing.gap),
          ],
          _PlanHeroPanel(plan: plan, totalWeeks: maxWeek),
          if (plan.schedule != null) ...[
            const SizedBox(height: 12),
            _UpcomingScheduleCard(plan: plan),
          ],
          if (maxWeek > 1) ...[
            const SizedBox(height: 14),
            SegmentedControl(
              items: [for (final w in weeks) 'WK $w'],
              selectedIndex: weeks.indexOf(activeWeek),
              height: 38,
              onChanged: (idx) => setState(() => _selectedWeek = weeks[idx]),
            ),
          ],
          const SizedBox(height: 16),
          SectionHeader(
            title: activeWeek == plan.currentWeek
                ? 'THIS WEEK'
                : 'WEEK $activeWeek',
          ),
          for (var i = 0; i < weekGroups.length; i++) ...[
            _DayRow(
              group: weekGroups[i],
              completedAt: _completedAt(weekGroups[i], logs),
              previous: _previousOf(groups, weekGroups[i]),
              onTap: () => _onDayTap(
                plan,
                weekGroups[i],
                _previousOf(groups, weekGroups[i]),
              ),
            ),
            const SizedBox(height: 9),
          ],
          const SizedBox(height: 8),
        ],
      ),
      footer: Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: _buildFooter(
          plan: plan,
          currentGroup: currentDayGroup,
          isLapsed: member?.isLapsed ?? false,
        ),
      ),
    );
  }


  /// When the last exercise of a finished day was logged.
  static DateTime? _completedAt(PlanDayGroup g, List<CompletionLog> logs) {
    DateTime? latest;
    for (final log in logs) {
      final index = log.exerciseIndex;
      final at = log.completedAt;
      if (index == null || at == null) continue;
      if (index < g.startIndex || index > g.endIndex) continue;
      if (latest == null || at.isAfter(latest)) latest = at;
    }
    return latest;
  }

  static PlanDayGroup? _previousOf(List<PlanDayGroup> groups, PlanDayGroup g) {
    final i = groups.indexOf(g);
    return i > 0 ? groups[i - 1] : null;
  }

  void _onDayTap(AssignedPlan plan, PlanDayGroup g, PlanDayGroup? previous) {
    if (g.isLocked) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Finish ${unlockAfterLabel(g, previous)} first to unlock this day.',
            style: DfText.body(color: context.df.text),
          ),
        ),
      );
      return;
    }
    if (g.isCurrent &&
        !(ref.read(authControllerProvider).value?.isLapsed ?? false)) {
      _openActiveWorkout(plan, g);
      return;
    }
    // A finished day opens its first exercise on the Exercise screen.
    context.push('/plan/exercise', extra: g.startIndex);
  }

  Widget _buildFooter({
    required AssignedPlan plan,
    required PlanDayGroup? currentGroup,
    required bool isLapsed,
  }) {
    if (isLapsed) {
      return SecondaryButton(
        label: 'Renew membership to train',
        tone: SecondaryTone.purple,
        icon: Icons.card_membership_rounded,
        onPressed: () => context.push('/renew'),
      );
    }
    if (plan.isCompletedOn()) {
      final tomorrow = DateTime.now().add(const Duration(days: 1));
      final nextDates = plan.nextScheduledDates(from: tomorrow, limit: 1);
      final label = nextDates.isEmpty
          ? 'DONE TODAY · VIEW PLAN'
          : 'DONE TODAY · NEXT ${formatIstDate(nextDates.first).toUpperCase()}';
      return PrimaryButton(
        label: label,
        icon: Icons.check_circle_outline_rounded,
        onPressed: () => context.push('/plan/complete'),
      );
    }
    if (plan.isComplete || currentGroup == null) {
      return PrimaryButton(
        label: 'VIEW WORKOUT SUMMARY',
        icon: Icons.emoji_events_rounded,
        onPressed: () => context.push('/plan/complete'),
      );
    }
    final dayTitle = currentGroup.title.trim().isNotEmpty
        ? currentGroup.title.trim().toUpperCase()
        : plan.title.toUpperCase();
    return PrimaryButton(
      label: 'START DAY ${currentGroup.day} · $dayTitle',
      icon: Icons.arrow_forward_rounded,
      onPressed: () => _openActiveWorkout(plan, currentGroup),
    );
  }

  PlanDayGroup? _currentDayGroup(List<PlanDayGroup> groups) {
    for (final g in groups) {
      if (g.isCurrent) return g;
    }
    return groups.isEmpty ? null : groups.last;
  }

  void _openActiveWorkout(AssignedPlan plan, PlanDayGroup group) {
    ref
        .read(activeWorkoutSessionProvider.notifier)
        .ensureStarted(planId: plan.base.id, dayLabel: 'Day ${group.day}');
    context.push('/plan/active');
  }
}

class _PlanHeroPanel extends StatelessWidget {
  const _PlanHeroPanel({required this.plan, required this.totalWeeks});

  final AssignedPlan plan;
  final int totalWeeks;

  @override
  Widget build(BuildContext context) {
    final p = context.df;
    final pct = (plan.progress * 100).round();
    final coach = (plan.assignedByName ?? '').trim();
    final ends = plan.endsAt;
    final multiWeek = totalWeeks > 1;

    final metaParts = [
      if (plan.category.isNotEmpty) plan.category,
      if (plan.schedule != null) plan.schedule!.summaryLabel,
      if (coach.isNotEmpty) 'Assigned by $coach',
      if (ends != null) 'ends ${formatIstDateLong(ends)}',
    ];
    final meta = metaParts.isEmpty
        ? '${plan.currentIndex.clamp(0, plan.exercises.length)} of '
              '${plan.exercises.length} exercises done'
        : metaParts.join(' · ');

    return GradientPanel(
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
                      multiWeek ? plan.title.toUpperCase() : 'CURRENT PLAN',
                      style: DfText.eyebrow(color: p.yellow)
                          .copyWith(letterSpacing: 1.6),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 5),
                    Text(
                      multiWeek
                          ? 'WEEK ${plan.currentWeek} OF $totalWeeks'
                          : plan.title.toUpperCase(),
                      style: DfText.h2(color: p.onHero).copyWith(fontSize: 27),
                    ),
                  ],
                ),
              ),
              RichText(
                text: TextSpan(
                  text: '$pct',
                  style: DfText.number(30, color: p.yellow),
                  children: [
                    TextSpan(
                      text: '%',
                      style: DfText.number(16, color: p.yellow),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 13),
          DfProgressBar(
            value: plan.progress,
            background: Colors.black.withValues(alpha: 0.36),
          ),
          const SizedBox(height: 10),
          Text(meta, style: DfText.meta(color: p.onHeroMuted, size: 11.5)),
        ],
      ),
    );
  }
}

class _UpcomingScheduleCard extends StatelessWidget {
  const _UpcomingScheduleCard({required this.plan});

  final AssignedPlan plan;

  @override
  Widget build(BuildContext context) {
    final p = context.df;
    final schedule = plan.schedule!;
    final doneToday = plan.isCompletedOn();
    final upcoming = plan.nextScheduledDates(limit: 5);

    return DfCard(
      leadingAccent: p.purple,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.event_repeat_rounded, size: 17, color: p.yellow),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'UPCOMING SCHEDULED DATES',
                  style: DfText.eyebrow(color: p.yellow),
                ),
              ),
              Text(
                schedule.summaryLabel,
                style: DfText.meta(color: p.textMuted, size: 11.5),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (upcoming.isEmpty)
            Text(
              'Scheduled block ended on ${formatIstDateLong(schedule.endDate)}.',
              style: DfText.body(color: p.textMuted),
            )
          else
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final date in upcoming)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: sameIstDay(date, DateTime.now())
                          ? (doneToday
                                ? p.success.withValues(alpha: 0.16)
                                : p.yellow.withValues(alpha: 0.18))
                          : p.surfaceRaised,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: sameIstDay(date, DateTime.now())
                            ? (doneToday ? p.success : p.yellow)
                            : p.border,
                      ),
                    ),
                    child: Text(
                      sameIstDay(date, DateTime.now())
                          ? (doneToday ? 'Today · Done' : 'Today')
                          : '${formatIstWeekday(date).substring(0, 3)}, ${formatIstDate(date)}',
                      style: DfText.meta(
                        color: sameIstDay(date, DateTime.now())
                            ? (doneToday ? p.success : p.yellow)
                            : p.text,
                        size: 12,
                      ),
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

/// One day: number tile, name, state line, and its exercises when opened.
class _DayRow extends StatelessWidget {
  const _DayRow({
    required this.group,
    required this.completedAt,
    required this.previous,
    required this.onTap,
  });

  final PlanDayGroup group;
  final DateTime? completedAt;
  final PlanDayGroup? previous;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.df;
    final locked = group.isLocked;
    final open = group.isCurrent;
    final done = group.isDone;
    final title = group.title.trim().isNotEmpty
        ? group.title.trim().toUpperCase()
        : 'DAY ${group.day}';

    return SkewCard(
      angleDegrees: -7,
      padding: const EdgeInsets.fromLTRB(15, 13, 15, 13),
      background: open
          ? p.purple.withValues(alpha: 0.14)
          : (locked ? p.surfaceMuted : p.surface),
      borderColor: open ? p.purple : (locked ? p.borderFaint : p.border),
      onTap: onTap,
      semanticLabel: locked ? '$title, locked' : title,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: done
                      ? p.yellow.withValues(alpha: 0.16)
                      : (open ? p.yellow : p.iconTileBg),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Center(
                  child: Text(
                    group.day.toString().padLeft(2, '0'),
                    style: DfText.number(
                      15,
                      color: done ? p.yellow : (open ? p.buttonFg : p.textDim),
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
                      title,
                      style: DfText.h4(color: locked ? p.textDim : p.text)
                          .copyWith(fontSize: 17),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 1),
                    Text(
                      dayRowMeta(
                        group,
                        completedAt: completedAt,
                        previous: previous,
                      ),
                      style: DfText.meta(
                        color: open ? p.textLilac : p.textDim,
                        size: 11.5,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                locked
                    ? Icons.lock_outline_rounded
                    : (done
                          ? Icons.check_rounded
                          : Icons.chevron_right_rounded),
                size: 19,
                color: open ? p.yellow : p.textFaint,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ViewingPastBanner extends StatelessWidget {
  const _ViewingPastBanner({required this.onBackToCurrent});

  final VoidCallback onBackToCurrent;

  @override
  Widget build(BuildContext context) {
    final p = context.df;
    return DfCard(
      background: p.surfaceRaised,
      borderColor: p.purple,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Row(
        children: [
          Icon(Icons.history_rounded, size: 18, color: p.textLilac),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Viewing a saved plan from your history.',
              style: DfText.meta(color: p.textSoft, size: 12),
            ),
          ),
          TextButton(
            onPressed: onBackToCurrent,
            child: Text(
              'Current plan',
              style: DfText.label(color: p.yellow, size: 12),
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyPlanBody extends StatelessWidget {
  const _EmptyPlanBody({required this.onHistory});

  final VoidCallback onHistory;

  @override
  Widget build(BuildContext context) {
    final p = context.df;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GradientPanel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('NO ACTIVE PLAN YET', style: DfText.h2(color: p.onHero)),
              const SizedBox(height: 8),
              Text(
                'Your coach at Deep Fitness Mysore will assign your training split after your induction.',
                style: DfText.body(color: p.onHeroMuted),
              ),
            ],
          ),
        ),
        const SizedBox(height: DfSpacing.lg),
        SecondaryButton(
          label: 'VIEW PREVIOUS PLANS',
          icon: Icons.history_rounded,
          onPressed: onHistory,
        ),
      ],
    );
  }
}

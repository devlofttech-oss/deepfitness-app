import 'dart:async';

import 'package:deepfitness/app/v2_theme.dart';
import 'package:deepfitness/core/models/assigned_plan.dart';
import 'package:deepfitness/core/models/completion_log.dart';
import 'package:deepfitness/core/models/member.dart';
import 'package:deepfitness/core/models/member_stats.dart';
import 'package:deepfitness/core/services/connectivity_service.dart';
import 'package:deepfitness/core/utils/units.dart';
import 'package:deepfitness/core/widgets/v2/v2_kit.dart';
import 'package:deepfitness/features/auth/application/auth_controller.dart';
import 'package:deepfitness/features/progress/application/progress_providers.dart';
import 'package:deepfitness/features/workout_plan/application/active_workout_controller.dart';
import 'package:deepfitness/features/workout_plan/application/assigned_plan_controller.dart';
import 'package:deepfitness/features/workout_plan/presentation/exercise_note_editor.dart';
import 'package:deepfitness/features/workout_plan/presentation/workout_ui_helpers.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

class _SetDraft {
  _SetDraft({
    required this.reps,
    required this.weightKg,
    required this.toFailure,
    required this.restSeconds,
  });

  int reps;
  double weightKg;
  final bool toFailure;
  final int restSeconds;
  bool logged = false;
  DateTime? completedAt;
}

/// Active Workout logging screen: live elapsed clock, offline queue banner,
/// per-set weight/rep editor, countdown rest timer with sound/haptic,
/// personal note editor, and up-next queue.
class ActiveWorkoutScreen extends ConsumerStatefulWidget {
  const ActiveWorkoutScreen({super.key});

  @override
  ConsumerState<ActiveWorkoutScreen> createState() =>
      _ActiveWorkoutScreenState();
}

class _ActiveWorkoutScreenState extends ConsumerState<ActiveWorkoutScreen> {
  Timer? _clockTimer;
  Duration _elapsed = Duration.zero;
  int _restRemainingSeconds = 0;
  bool _restFinishedBanner = false;
  bool _submitting = false;

  String? _loadedExerciseKey;
  bool _userEditedAnySet = false;
  bool _prefilledFromLastLog = false;
  List<_SetDraft> _sets = const [];

  @override
  void initState() {
    super.initState();
    _clockTimer = Timer.periodic(const Duration(seconds: 1), (_) => _onTick());
  }

  @override
  void dispose() {
    _clockTimer?.cancel();
    super.dispose();
  }

  void _onTick() {
    if (!mounted) return;
    final session = ref.read(activeWorkoutSessionProvider);
    final nextElapsed = session == null
        ? Duration.zero
        : DateTime.now().difference(session.startedAt);

    var nextRest = _restRemainingSeconds;
    var justFinishedRest = false;
    if (nextRest > 0) {
      nextRest -= 1;
      if (nextRest == 0) {
        justFinishedRest = true;
      }
    }

    setState(() {
      _elapsed = nextElapsed;
      _restRemainingSeconds = nextRest;
      if (justFinishedRest) {
        _restFinishedBanner = true;
      }
    });

    if (justFinishedRest) {
      _triggerRestFinishedAlert();
    }
  }

  void _triggerRestFinishedAlert() {
    try {
      HapticFeedback.heavyImpact();
      SystemSound.play(SystemSoundType.alert);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final p = context.df;
    final auth = ref.watch(authControllerProvider).value;
    final member = auth?.member;
    final unit = member?.preferredUnit ?? WeightUnit.kg;
    final isOffline = ref.watch(isOfflineProvider).value ?? false;
    final plan = ref.watch(planOnScreenProvider).asData?.value;
    final stats = ref.watch(memberStatsProvider).asData?.value;
    final session = ref.watch(activeWorkoutSessionProvider);

    if (plan == null || plan.isComplete || plan.currentExercise == null) {
      return DfScreen(
        header: const DfTopBar(title: 'WORKOUT'),
        body: GradientPanel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('ALL DONE FOR TODAY', style: DfText.h2(color: p.onHero)),
              const SizedBox(height: 6),
              Text(
                'There are no pending exercises left in this split.',
                style: DfText.body(color: p.onHeroMuted),
              ),
            ],
          ),
        ),
        footer: PrimaryButton(
          label: 'VIEW WORKOUT SUMMARY',
          onPressed: () => context.go('/plan/complete'),
        ),
      );
    }

    final exercise = plan.currentExercise!;
    final currentDay = _currentDayGroup(plan);
    final elapsedText = formatClockDuration(
      session == null ? _elapsed : DateTime.now().difference(session.startedAt),
    );

    // Ensure a session exists if deep-linked straight into `/plan/active`.
    if (session == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        ref
            .read(activeWorkoutSessionProvider.notifier)
            .ensureStarted(
              planId: plan.base.id,
              dayLabel: 'Day ${currentDay.day}',
            );
      });
    }

    final exerciseKey = '${plan.base.id}:${plan.currentIndex}';
    if (_loadedExerciseKey != exerciseKey) {
      _syncExercise(exerciseKey, exercise);
    }

    final lastLog = ref
        .watch(lastLogForExerciseProvider(exercise.exerciseId))
        .asData
        ?.value;
    if (!_prefilledFromLastLog && lastLog != null && !_userEditedAnySet) {
      _prefillWeightsFromLastLog(lastLog);
    }

    final noteAsync = ref.watch(exerciseNoteProvider(exercise.exerciseId));
    final personalNote = noteAsync.asData?.value?.text ?? '';
    final pb = stats?.personalBests[exercise.exerciseId];

    final dayTitle = currentDay.title.trim().isNotEmpty
        ? currentDay.title.trim().toUpperCase()
        : plan.title.toUpperCase();
    final dayPosition = (plan.currentIndex - currentDay.startIndex + 1).clamp(
      1,
      currentDay.exercises.length,
    );

    final nextPendingIdx = _sets.indexWhere((s) => !s.logged);
    final allSetsLogged = nextPendingIdx == -1 && _sets.isNotEmpty;

    return DfScreen(
      header: DfTopBar(
        title: 'DAY ${currentDay.day} · $dayTitle',
        subtitle:
            'Week ${currentDay.week} · exercise $dayPosition of ${currentDay.exercises.length}',
        action: Container(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
          decoration: BoxDecoration(
            color: p.surfaceRaised,
            borderRadius: BorderRadius.circular(11),
            border: Border.all(color: p.borderStrong),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.timer_outlined, size: 15, color: p.yellow),
              const SizedBox(width: 5),
              Text(elapsedText, style: DfText.number(16, color: p.text)),
            ],
          ),
        ),
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (isOffline) ...[
            const DfBanner(
              icon: Icons.cloud_off_rounded,
              tone: BannerTone.warning,
              message: 'Offline — sets are saved on this phone and sync when you reconnect.',
            ),
            const SizedBox(height: DfSpacing.gap),
          ],
          if (member?.isLapsed ?? false) ...[
            const DfBanner(
              icon: Icons.lock_clock_outlined,
              tone: BannerTone.warning,
              message: 'Membership lapsed · Logging is paused until you renew at the gym.',
            ),
            const SizedBox(height: DfSpacing.gap),
          ],
          DfProgressBar(
            value: currentDay.exercises.isEmpty
                ? 0
                : currentDay.completedCount / currentDay.exercises.length,
            height: 7,
            gradient: p.progressWash,
          ),
          const SizedBox(height: DfSpacing.lg),
          if (_restRemainingSeconds > 0) ...[
            _RestTimerCard(
              secondsRemaining: _restRemainingSeconds,
              onSkipRest: () => setState(() {
                _restRemainingSeconds = 0;
                _restFinishedBanner = false;
              }),
            ),
            const SizedBox(height: DfSpacing.gap),
          ] else if (_restFinishedBanner) ...[
            const DfBanner(
              icon: Icons.bolt_rounded,
              tone: BannerTone.success,
              message: 'Rest complete · Ready for your next set!',
            ),
            const SizedBox(height: DfSpacing.gap),
          ],
          _NowLiftingCard(
            exercise: exercise,
            unit: unit,
            lastLog: lastLog,
            personalBest: pb,
            sets: _sets,
            onWatchDemo: () => context.push(
              '/plan/exercise',
              extra: (index: plan.currentIndex, fromActive: true),
            ),
            onToggleSet: (i) => _toggleSetLogged(i),
            onEditSet: (i) => _editSet(i, unit),
          ),
          if (exercise.note.trim().isNotEmpty) ...[
            const SizedBox(height: DfSpacing.gap),
            CoachNoteCallout(note: exercise.note),
          ],
          const SizedBox(height: DfSpacing.gap),
          _PersonalNoteCard(
            noteText: personalNote,
            onEdit: member == null
                ? null
                : () => _openNoteEditor(member.id, exercise, personalNote),
          ),
          ..._buildUpNextQueue(plan, currentDay, unit),
          const SizedBox(height: 16),
        ],
      ),
      footer: _buildFooter(
        member: member,
        plan: plan,
        exercise: exercise,
        currentDay: currentDay,
        stats: stats,
        unit: unit,
        nextPendingIdx: nextPendingIdx,
        allSetsLogged: allSetsLogged,
      ),
    );
  }

  Widget _buildFooter({
    required Member? member,
    required AssignedPlan plan,
    required PlanExercise exercise,
    required PlanDayGroup currentDay,
    required MemberStats? stats,
    required WeightUnit unit,
    required int nextPendingIdx,
    required bool allSetsLogged,
  }) {
    if (member?.isLapsed ?? false) {
      return SecondaryButton(
        label: 'Renew membership to log sets',
        tone: SecondaryTone.purple,
        onPressed: () => context.push('/renew'),
      );
    }

    return Row(
      children: [
        SizedBox(
          width: 104,
          child: SecondaryButton(
            label: 'Skip',
            icon: Icons.skip_next_rounded,
            onPressed: _submitting ? null : () => context.push('/plan/skip'),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: PrimaryButton(
            label: allSetsLogged
                ? 'FINISH EXERCISE'
                : 'LOG SET ${nextPendingIdx + 1} · ${_setCtaSuffix(_sets[nextPendingIdx], unit)}',
            icon: allSetsLogged
                ? Icons.arrow_forward_rounded
                : Icons.check_rounded,
            isLoading: _submitting,
            onPressed: _submitting
                ? null
                : () {
                    if (!allSetsLogged && nextPendingIdx >= 0) {
                      _toggleSetLogged(nextPendingIdx, forceLog: true);
                    } else {
                      _finishExercise(plan, exercise, currentDay, stats);
                    }
                  },
          ),
        ),
      ],
    );
  }

  List<Widget> _buildUpNextQueue(
    AssignedPlan plan,
    PlanDayGroup currentDay,
    WeightUnit unit,
  ) {
    final p = context.df;
    final upNextStart = plan.currentIndex + 1;
    if (upNextStart > currentDay.endIndex) return const [];
    final remaining = <Widget>[
      const SizedBox(height: DfSpacing.lg),
      SectionHeader(
        title: 'UP NEXT',
        trailingText: '${currentDay.endIndex - plan.currentIndex} left',
      ),
    ];

    for (var idx = upNextStart; idx <= currentDay.endIndex; idx++) {
      final ex = plan.exercises[idx];
      remaining.add(
        Padding(
          padding: EdgeInsets.only(bottom: idx == currentDay.endIndex ? 0 : 9),
          child: SkewCard(
            background: p.surfaceMuted,
            child: Row(
              children: [
                Icon(Icons.lock_outline_rounded, size: 17, color: p.textFaint),
                const SizedBox(width: 11),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(ex.name, style: DfText.label(color: p.textMuted)),
                      Text(
                        formatExerciseTargetSummary(ex, unit),
                        style: DfText.meta(color: p.textDim, size: 11),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }
    return remaining;
  }

  void _syncExercise(String key, PlanExercise exercise) {
    _loadedExerciseKey = key;
    _userEditedAnySet = false;
    _prefilledFromLastLog = false;
    final targets = exercise.effectiveSetTargets;
    _sets = [
      for (final t in targets)
        _SetDraft(
          reps: t.reps,
          weightKg: t.weightKg ?? exercise.targetWeightKg ?? 0,
          toFailure: t.toFailure,
          restSeconds: t.restSeconds ?? exercise.restSeconds,
        ),
    ];
  }

  void _prefillWeightsFromLastLog(CompletionLog lastLog) {
    _prefilledFromLastLog = true;
    if (lastLog.sets.isEmpty) return;
    for (var i = 0; i < _sets.length; i++) {
      if (_sets[i].weightKg > 0) continue;
      final source = i < lastLog.sets.length
          ? lastLog.sets[i]
          : lastLog.sets.last;
      if (source.weightKg > 0) {
        _sets[i].weightKg = source.weightKg;
      }
    }
  }

  void _toggleSetLogged(int index, {bool forceLog = false}) {
    final target = _sets[index];
    final nextLogged = forceLog ? true : !target.logged;
    try {
      HapticFeedback.selectionClick();
    } catch (_) {}

    setState(() {
      target.logged = nextLogged;
      target.completedAt = nextLogged ? DateTime.now() : null;
      _restFinishedBanner = false;
      if (nextLogged && _sets.any((s) => !s.logged)) {
        _restRemainingSeconds = target.restSeconds > 0
            ? target.restSeconds
            : 60;
      }
    });
  }

  Future<void> _editSet(int index, WeightUnit unit) async {
    final setDraft = _sets[index];
    final updated = await showModalBottomSheet<({int reps, double weightKg})>(
      context: context,
      isScrollControlled: true,
      backgroundColor: context.df.surface,
      shape: RoundedRectangleBorder(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        side: BorderSide(color: context.df.border),
      ),
      builder: (ctx) => _EditSetSheet(
        setNumber: index + 1,
        initialReps: setDraft.reps,
        initialWeightKg: setDraft.weightKg,
        toFailure: setDraft.toFailure,
        unit: unit,
      ),
    );
    if (updated == null || !mounted) return;
    setState(() {
      _userEditedAnySet = true;
      setDraft.reps = updated.reps;
      setDraft.weightKg = updated.weightKg;
    });
  }

  Future<void> _openNoteEditor(
    String memberId,
    PlanExercise exercise,
    String currentNote,
  ) async {
    final result = await showExerciseNoteEditor(
      context,
      exerciseName: exercise.name,
      initialText: currentNote,
    );
    if (result == null || !mounted) return;
    await saveMemberExerciseNote(
      ref,
      memberId: memberId,
      exerciseId: exercise.exerciseId,
      text: result,
    );
  }

  Future<void> _finishExercise(
    AssignedPlan plan,
    PlanExercise exercise,
    PlanDayGroup currentDay,
    MemberStats? stats,
  ) async {
    final session = ref
        .read(activeWorkoutSessionProvider.notifier)
        .ensureStarted(planId: plan.base.id, dayLabel: 'Day ${currentDay.day}');
    final logged = [
      for (final s in _sets)
        if (s.logged)
          LoggedSet(
            reps: s.reps,
            weightKg: s.weightKg,
            toFailure: s.toFailure,
            completedAt: s.completedAt ?? DateTime.now(),
          ),
    ];
    if (logged.isEmpty) return;

    setState(() => _submitting = true);
    final finishesDay =
        plan.currentIndex >= currentDay.endIndex ||
        plan.currentIndex + 1 >= plan.exercises.length;
    final nextIdx = plan.currentIndex + 1;
    final nextUnlocked = finishesDay
        ? (nextIdx < plan.exercises.length
              ? 'Day ${plan.exercises[nextIdx].day}'
              : 'Plan complete')
        : plan.exercises[nextIdx].name;

    final ok = await ref
        .read(planProgressControllerProvider.notifier)
        .complete(
          plan: plan,
          exercise: exercise,
          setsDone: logged.length,
          sets: logged,
          startedAt: session.startedAt,
          workoutSessionId: session.workoutSessionId,
        );

    if (!mounted) return;
    setState(() => _submitting = false);
    if (!ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Could not log exercise. Please try again.',
            style: DfText.body(color: context.df.text),
          ),
        ),
      );
      return;
    }

    ref
        .read(activeWorkoutSessionProvider.notifier)
        .recordCompletedExercise(
          exerciseName: exercise.name,
          exerciseId: exercise.exerciseId,
          sets: logged,
          dayLabel: 'Day ${currentDay.day}',
          nextUnlockedLabel: nextUnlocked,
          currentStats: stats,
        );

    if (finishesDay) {
      context.go('/plan/complete');
    } else {
      setState(() {
        _restRemainingSeconds = 0;
        _restFinishedBanner = false;
      });
    }
  }

  PlanDayGroup _currentDayGroup(AssignedPlan plan) {
    final groups = plan.dayGroups;
    for (final g in groups) {
      if (g.isCurrent) return g;
    }
    return groups.last;
  }

  String _setCtaSuffix(_SetDraft s, WeightUnit unit) {
    final repsPart = '${s.reps} reps';
    if (s.weightKg <= 0) return repsPart;
    return '${formatWeight(s.weightKg, unit)} × ${s.reps}';
  }
}

class _NowLiftingCard extends StatelessWidget {
  const _NowLiftingCard({
    required this.exercise,
    required this.unit,
    required this.lastLog,
    required this.personalBest,
    required this.sets,
    required this.onWatchDemo,
    required this.onToggleSet,
    required this.onEditSet,
  });

  final PlanExercise exercise;
  final WeightUnit unit;
  final CompletionLog? lastLog;
  final PersonalBestRecord? personalBest;
  final List<_SetDraft> sets;
  final VoidCallback onWatchDemo;
  final ValueChanged<int> onToggleSet;
  final ValueChanged<int> onEditSet;

  @override
  Widget build(BuildContext context) {
    final p = context.df;
    final tags = [
      if (exercise.muscleGroup.trim().isNotEmpty) exercise.muscleGroup.trim(),
      if (exercise.equipment.trim().isNotEmpty) exercise.equipment.trim(),
      if (exercise.difficulty.trim().isNotEmpty) exercise.difficulty.trim(),
    ].join(' · ');

    final lastText = formatLastLogSummary(lastLog, unit);
    final pbText = formatPersonalBestSummary(personalBest, unit);

    return DfCard(
      leadingAccent: p.yellow,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'NOW LIFTING',
                      style: DfText.eyebrow(color: p.yellow, size: 10),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      exercise.name.toUpperCase(),
                      style: DfText.h2(color: p.text),
                    ),
                    if (tags.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(
                        tags,
                        style: DfText.meta(color: p.textMuted, size: 11.5),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 10),
              IconSquareButton(
                icon: Icons.play_arrow_rounded,
                semanticLabel: 'How to do this exercise',
                background: p.purpleDark,
                iconColor: p.yellow,
                borderColor: p.purple,
                onPressed: onWatchDemo,
              ),
            ],
          ),
          const SizedBox(height: 11),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
            decoration: BoxDecoration(
              color: p.surfaceMuted,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: p.borderFaint),
            ),
            child: Text(
              'Last time · $lastText · PB is $pbText',
              style: DfText.meta(color: p.textLilac, size: 11.5),
            ),
          ),
          const SizedBox(height: 13),
          for (var i = 0; i < sets.length; i++) ...[
            if (i > 0) const SizedBox(height: 8),
            _SetLogTile(
              setNumber: i + 1,
              draft: sets[i],
              unit: unit,
              onToggle: () => onToggleSet(i),
              onEdit: () => onEditSet(i),
            ),
          ],
        ],
      ),
    );
  }
}

class _SetLogTile extends StatelessWidget {
  const _SetLogTile({
    required this.setNumber,
    required this.draft,
    required this.unit,
    required this.onToggle,
    required this.onEdit,
  });

  final int setNumber;
  final _SetDraft draft;
  final WeightUnit unit;
  final VoidCallback onToggle;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final p = context.df;
    final weightLabel = draft.weightKg > 0
        ? formatWeight(draft.weightKg, unit)
        : 'Bodyweight';
    final failureTag = draft.toFailure ? ' · To failure' : '';

    return Container(
      decoration: BoxDecoration(
        color: draft.logged
            ? p.success.withValues(alpha: 0.12)
            : p.surfaceRaised,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: draft.logged
              ? p.success.withValues(alpha: 0.45)
              : p.borderStrong,
        ),
      ),
      child: Row(
        children: [
          InkWell(
            onTap: onToggle,
            borderRadius: BorderRadius.circular(12),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 11, 10, 11),
              child: Icon(
                draft.logged
                    ? Icons.check_circle_rounded
                    : Icons.radio_button_unchecked_rounded,
                size: 22,
                color: draft.logged ? p.success : p.textMuted,
              ),
            ),
          ),
          Expanded(
            child: InkWell(
              onTap: onEdit,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 11),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'SET $setNumber',
                      style: DfText.eyebrow(
                        color: draft.logged ? p.success : p.yellow,
                        size: 9.5,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      '$weightLabel · ${draft.reps} reps$failureTag',
                      style: DfText.label(color: p.text, size: 13.5),
                    ),
                  ],
                ),
              ),
            ),
          ),
          IconButton(
            tooltip: 'Edit set $setNumber',
            onPressed: onEdit,
            icon: Icon(Icons.tune_rounded, size: 18, color: p.textLilac),
          ),
        ],
      ),
    );
  }
}

class _RestTimerCard extends StatelessWidget {
  const _RestTimerCard({
    required this.secondsRemaining,
    required this.onSkipRest,
  });

  final int secondsRemaining;
  final VoidCallback onSkipRest;

  @override
  Widget build(BuildContext context) {
    final p = context.df;
    return DfCard(
      background: p.purpleDark.withValues(alpha: 0.65),
      borderColor: p.purple,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      child: Row(
        children: [
          Icon(Icons.hourglass_top_rounded, color: p.yellow, size: 22),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'REST ${formatClockDuration(Duration(seconds: secondsRemaining))}',
                  style: DfText.number(24, color: p.yellow),
                ),
                Text(
                  'Sound and buzz when it hits zero',
                  style: DfText.meta(color: p.onHeroMuted, size: 11),
                ),
              ],
            ),
          ),
          SecondaryButton(
            label: 'Skip',
            expand: false,
            height: 38,
            onPressed: onSkipRest,
          ),
        ],
      ),
    );
  }
}

class _PersonalNoteCard extends StatelessWidget {
  const _PersonalNoteCard({required this.noteText, required this.onEdit});

  final String noteText;
  final VoidCallback? onEdit;

  @override
  Widget build(BuildContext context) {
    final p = context.df;
    final hasNote = noteText.trim().isNotEmpty;
    return DfCard(
      onTap: onEdit,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: p.iconTileBg,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(Icons.edit_note_rounded, size: 19, color: p.iconTileFg),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'YOUR NOTE',
                  style: DfText.eyebrow(color: p.textMuted, size: 9.5),
                ),
                const SizedBox(height: 2),
                Text(
                  hasNote
                      ? noteText
                      : 'Add private cues (seat pin, grip, tempo)...',
                  style: DfText.meta(
                    color: hasNote ? p.textSoft : p.textFaint,
                    size: 12,
                  ),
                ),
              ],
            ),
          ),
          Icon(Icons.chevron_right_rounded, size: 19, color: p.textDim),
        ],
      ),
    );
  }
}

class _EditSetSheet extends StatefulWidget {
  const _EditSetSheet({
    required this.setNumber,
    required this.initialReps,
    required this.initialWeightKg,
    required this.toFailure,
    required this.unit,
  });

  final int setNumber;
  final int initialReps;
  final double initialWeightKg;
  final bool toFailure;
  final WeightUnit unit;

  @override
  State<_EditSetSheet> createState() => _EditSetSheetState();
}

class _EditSetSheetState extends State<_EditSetSheet> {
  late final TextEditingController _weightController;
  late int _reps;

  @override
  void initState() {
    super.initState();
    _reps = widget.initialReps;
    final display = kgToDisplay(widget.initialWeightKg, widget.unit);
    _weightController = TextEditingController(
      text: widget.initialWeightKg <= 0
          ? ''
          : (display == display.roundToDouble()
                ? display.toStringAsFixed(0)
                : display.toStringAsFixed(1)),
    );
  }

  @override
  void dispose() {
    _weightController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.df;
    final unitSuffix = weightUnitLabel(widget.unit);
    final stepDisplay = widget.unit == WeightUnit.kg ? 2.5 : 5.0;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        DfSpacing.screen,
        18,
        DfSpacing.screen,
        MediaQuery.viewInsetsOf(context).bottom + 20,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('EDIT SET ${widget.setNumber}', style: DfText.h3(color: p.text)),
          if (widget.toFailure) ...[
            const SizedBox(height: 3),
            Text('Target: To failure', style: DfText.meta(color: p.yellow)),
          ],
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: DfTextField(
                  label: 'WEIGHT ($unitSuffix)',
                  hint: '0 (bodyweight)',
                  controller: _weightController,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Padding(
                padding: const EdgeInsets.only(top: 18),
                child: Row(
                  children: [
                    IconSquareButton(
                      icon: Icons.remove_rounded,
                      semanticLabel: 'Decrease weight',
                      onPressed: () => _nudgeWeight(-stepDisplay),
                    ),
                    const SizedBox(width: 8),
                    IconSquareButton(
                      icon: Icons.add_rounded,
                      semanticLabel: 'Increase weight',
                      onPressed: () => _nudgeWeight(stepDisplay),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            'REPS COMPLETED',
            style: DfText.eyebrow(color: p.textMuted, size: 10.5),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              IconSquareButton(
                icon: Icons.remove_rounded,
                semanticLabel: 'Decrease reps',
                onPressed: _reps > 1 ? () => setState(() => _reps--) : null,
              ),
              Expanded(
                child: Center(
                  child: Text(
                    '$_reps',
                    style: DfText.number(30, color: p.text),
                  ),
                ),
              ),
              IconSquareButton(
                icon: Icons.add_rounded,
                semanticLabel: 'Increase reps',
                onPressed: () => setState(() => _reps++),
              ),
            ],
          ),
          const SizedBox(height: 18),
          PrimaryButton(
            label: 'SAVE SET',
            onPressed: () {
              final raw = double.tryParse(_weightController.text.trim()) ?? 0;
              final kg = raw <= 0 ? 0.0 : displayToKg(raw, widget.unit);
              Navigator.of(context).pop((reps: _reps, weightKg: kg));
            },
          ),
        ],
      ),
    );
  }

  void _nudgeWeight(double delta) {
    final current = double.tryParse(_weightController.text.trim()) ?? 0;
    final next = (current + delta).clamp(0.0, 999.0);
    _weightController.text = next == next.roundToDouble()
        ? next.toStringAsFixed(0)
        : next.toStringAsFixed(1);
  }
}

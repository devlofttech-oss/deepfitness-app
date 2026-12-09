import 'package:deepfitness/app/v2_theme.dart';
import 'package:deepfitness/core/models/assigned_plan.dart';
import 'package:deepfitness/core/models/member.dart';
import 'package:deepfitness/core/models/workout_plan.dart';
import 'package:deepfitness/core/utils/ist_time.dart';
import 'package:deepfitness/core/utils/units.dart';
import 'package:deepfitness/core/widgets/df_looping_video.dart';
import 'package:deepfitness/core/widgets/df_network_image.dart';
import 'package:deepfitness/core/widgets/v2/v2_kit.dart';
import 'package:deepfitness/features/auth/application/auth_controller.dart';
import 'package:deepfitness/features/progress/application/progress_providers.dart';
import 'package:deepfitness/features/workout_plan/application/active_workout_controller.dart';
import 'package:deepfitness/features/workout_plan/application/assigned_plan_controller.dart';
import 'package:deepfitness/features/workout_plan/presentation/exercise_note_editor.dart';
import 'package:deepfitness/features/workout_plan/presentation/workout_ui_helpers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// V2 Exercise Detail screen: demonstration video/image with fullscreen preview,
/// equipment/difficulty tags, last-time vs personal-best stats, per-set targets,
/// form cues, coach/private notes, and Skip/Start footer.
class ExerciseV2Screen extends ConsumerWidget {
  const ExerciseV2Screen({
    super.key,
    this.exerciseIndex,
    this.returnToActiveOnStart = false,
  });

  final int? exerciseIndex;
  final bool returnToActiveOnStart;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.df;
    final auth = ref.watch(authControllerProvider).value;
    final member = auth?.member;
    final unit = member?.preferredUnit ?? WeightUnit.kg;
    final planAsync = ref.watch(planOnScreenProvider);
    final stats = ref.watch(memberStatsProvider).asData?.value;

    final plan = planAsync.asData?.value;
    if (planAsync.isLoading && plan == null) {
      return const DfScreen(
        header: DfTopBar(title: 'EXERCISE'),
        body: Padding(
          padding: EdgeInsets.only(top: 48),
          child: Center(child: CircularProgressIndicator()),
        ),
      );
    }

    if (plan == null || plan.exercises.isEmpty) {
      return DfScreen(
        header: const DfTopBar(title: 'EXERCISE'),
        body: DfCard(
          child: Text(
            'No assigned exercise found.',
            style: DfText.body(color: p.textMuted),
          ),
        ),
      );
    }

    final idx = (exerciseIndex ?? plan.currentIndex).clamp(
      0,
      plan.exercises.length - 1,
    );
    final locked = !plan.isComplete && idx > plan.currentIndex;
    final exercise = plan.exercises[idx];
    final lastLog = ref
        .watch(lastLogForExerciseProvider(exercise.exerciseId))
        .asData
        ?.value;
    final pb = stats?.personalBests[exercise.exerciseId];
    final personalNote =
        ref
            .watch(exerciseNoteProvider(exercise.exerciseId))
            .asData
            ?.value
            ?.text ??
        '';
    final daySubtitle = exerciseSubtitle(plan.exercises, idx, plan.title);

    return DfScreen(
      header: DfTopBar(title: 'EXERCISE', subtitle: daySubtitle),
      body: locked
          ? DfBanner(
              icon: Icons.lock_outline_rounded,
              tone: BannerTone.warning,
              message:
                  'Complete the preceding exercises in sequence to unlock ${exercise.name}.',
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _MediaPreviewCard(exercise: exercise),
                const SizedBox(height: 14),
                Text(
                  exercise.name.toUpperCase(),
                  style: DfText.h2(color: p.text),
                ),
                const SizedBox(height: 10),
                ExerciseTagPills(exercise: exercise),
                const SizedBox(height: 14),
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        child: _MiniStat(
                          label:
                              lastLog?.completedAt == null || lastLog!.skipped
                              ? 'LAST TIME'
                              : 'LAST TIME · ${formatIstDate(lastLog.completedAt!).toUpperCase()}',
                          value: formatLastLogSummary(lastLog, unit),
                          note: lastLog == null || lastLog.skipped
                              ? 'Nothing logged yet'
                              : (lastLog.volumeKg > 0
                                    ? '${formatWeight(lastLog.volumeKg, unit)} volume'
                                    : '${lastLog.setsDone} sets done'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _MiniStat(
                          label: 'PERSONAL BEST',
                          value: formatPersonalBestSummary(pb, unit),
                          note: pb?.achievedAt == null
                              ? 'Not set yet'
                              : 'Set ${formatIstDate(pb!.achievedAt!)}',
                          highlight: true,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                _TargetsCard(exercise: exercise, unit: unit),
                const SizedBox(height: 14),
                _MemberExerciseNoteBox(
                  noteText: personalNote,
                  onEdit: member == null
                      ? null
                      : () async {
                          final next = await showExerciseNoteEditor(
                            context,
                            exerciseName: exercise.name,
                            initialText: personalNote,
                          );
                          if (next == null) return;
                          await saveMemberExerciseNote(
                            ref,
                            memberId: member.id,
                            exerciseId: exercise.exerciseId,
                            text: next,
                          );
                        },
                ),
                if (exercise.note.trim().isNotEmpty) ...[
                  const SizedBox(height: DfSpacing.md),
                  CoachNoteCallout(note: exercise.note),
                ],
                if (exercise.instructions.isNotEmpty ||
                    exercise.description.trim().isNotEmpty) ...[
                  const SizedBox(height: DfSpacing.md),
                  _InstructionsCard(exercise: exercise),
                ],
                const SizedBox(height: 16),
              ],
            ),
      footer:
          (!locked &&
              idx == plan.currentIndex &&
              !plan.isComplete &&
              !(member?.isLapsed ?? false))
          ? Row(
              children: [
                SizedBox(
                  width: 104,
                  child: SecondaryButton(
                    label: 'Skip',
                    icon: Icons.skip_next_rounded,
                    onPressed: () => context.push('/plan/skip'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: PrimaryButton(
                    label: returnToActiveOnStart
                        ? 'RESUME WORKOUT'
                        : 'START EXERCISE',
                    icon: Icons.play_arrow_rounded,
                    onPressed: () {
                      if (returnToActiveOnStart && context.canPop()) {
                        context.pop();
                        return;
                      }
                      ref
                          .read(activeWorkoutSessionProvider.notifier)
                          .ensureStarted(
                            planId: plan.base.id,
                            dayLabel: 'Day ${exercise.day}',
                          );
                      context.pushReplacement('/plan/active');
                    },
                  ),
                ),
              ],
            )
          : null,
    );
  }
}

class _MediaPreviewCard extends StatelessWidget {
  const _MediaPreviewCard({required this.exercise});

  final PlanExercise exercise;

  @override
  Widget build(BuildContext context) {
    final p = context.df;
    final media = exercise.videoUrl == null
        ? DfNetworkImage(url: exercise.stillUrl)
        : DfLoopingVideo(
            videoUrl: exercise.videoUrl!,
            posterUrl: exercise.stillUrl,
          );

    return ClipRRect(
      borderRadius: BorderRadius.circular(DfSpacing.rPanel),
      child: Container(
        decoration: BoxDecoration(
          color: p.surfaceRaised,
          borderRadius: BorderRadius.circular(DfSpacing.rPanel),
          border: Border.all(color: p.borderStrong),
        ),
        child: AspectRatio(
          aspectRatio: 16 / 10,
          child: Stack(
            fit: StackFit.expand,
            children: [
              media,
              Positioned(
                left: 12,
                top: 12,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.6),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    'DEMONSTRATION',
                    style: DfText.eyebrow(color: p.yellow, size: 9.5),
                  ),
                ),
              ),
              Positioned(
                right: 12,
                bottom: 12,
                child: Material(
                  color: Colors.black.withValues(alpha: 0.68),
                  borderRadius: BorderRadius.circular(10),
                  child: InkWell(
                    onTap: () => showDialog<void>(
                      context: context,
                      builder: (ctx) => Dialog.fullscreen(
                        backgroundColor: Colors.black,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            InteractiveViewer(child: Center(child: media)),
                            Positioned(
                              top: 44,
                              right: 18,
                              child: IconSquareButton(
                                icon: Icons.close_rounded,
                                semanticLabel: 'Close full screen preview',
                                onPressed: () => Navigator.of(ctx).pop(),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    borderRadius: BorderRadius.circular(10),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 7,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.fullscreen_rounded,
                            size: 16,
                            color: p.yellow,
                          ),
                          const SizedBox(width: 5),
                          Text(
                            'FULL SCREEN',
                            style: DfText.eyebrow(
                              color: Colors.white,
                              size: 9.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TargetsCard extends StatelessWidget {
  const _TargetsCard({required this.exercise, required this.unit});

  final PlanExercise exercise;
  final WeightUnit unit;

  @override
  Widget build(BuildContext context) {
    final p = context.df;
    final targets = exercise.effectiveSetTargets;

    return DfCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text("TODAY'S TARGET", style: DfText.h4(color: p.text)),
              ),
              Text(
                '${targets.length} sets · ${exercise.restSeconds}s rest',
                style: DfText.meta(color: p.textDim, size: 11.5),
              ),
            ],
          ),
          const SizedBox(height: 11),
          for (var i = 0; i < targets.length; i++) ...[
            if (i > 0) const SizedBox(height: 7),
            _TargetSetLine(
              index: i + 1,
              target: targets[i],
              fallbackWeightKg: exercise.targetWeightKg,
              unit: unit,
            ),
          ],
        ],
      ),
    );
  }
}

class _TargetSetLine extends StatelessWidget {
  const _TargetSetLine({
    required this.index,
    required this.target,
    required this.fallbackWeightKg,
    required this.unit,
  });

  final int index;
  final SetTarget target;
  final double? fallbackWeightKg;
  final WeightUnit unit;

  @override
  Widget build(BuildContext context) {
    final p = context.df;
    final weight = target.weightKg ?? fallbackWeightKg;
    final weightText = weight != null && weight > 0
        ? ' @ ${formatWeight(weight, unit)}'
        : '';
    final failureText = target.toFailure ? ' · To failure' : '';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: p.surfaceRaised,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          Text('SET $index', style: DfText.eyebrow(color: p.yellow, size: 10)),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              '${target.reps} reps$weightText$failureText',
              style: DfText.label(color: p.textSoft, size: 13),
            ),
          ),
        ],
      ),
    );
  }
}

class _InstructionsCard extends StatelessWidget {
  const _InstructionsCard({required this.exercise});

  final PlanExercise exercise;

  @override
  Widget build(BuildContext context) {
    final p = context.df;
    return DfCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('HOW TO DO IT', style: DfText.h4(color: p.text)),
          if (exercise.description.trim().isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              exercise.description.trim(),
              style: DfText.body(color: p.textMuted),
            ),
          ],
          if (exercise.instructions.isNotEmpty) ...[
            const SizedBox(height: 10),
            for (var i = 0; i < exercise.instructions.length; i++)
              Padding(
                padding: EdgeInsets.only(
                  bottom: i == exercise.instructions.length - 1 ? 0 : 7,
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: 24,
                      child: Text(
                        '${i + 1}.',
                        style: DfText.label(color: p.yellow, size: 13),
                      ),
                    ),
                    Expanded(
                      child: Text(
                        exercise.instructions[i],
                        style: DfText.body(color: p.textSoft),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class _MemberExerciseNoteBox extends StatelessWidget {
  const _MemberExerciseNoteBox({required this.noteText, required this.onEdit});

  final String noteText;
  final VoidCallback? onEdit;

  @override
  Widget build(BuildContext context) {
    final p = context.df;
    final hasNote = noteText.trim().isNotEmpty;
    return DfCard(
      onTap: onEdit,
      child: Row(
        children: [
          Icon(Icons.edit_note_rounded, size: 22, color: p.textLilac),
          const SizedBox(width: 11),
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
                  hasNote ? noteText : 'Tap to jot down bench setting, cues, or progression...',
                  style: DfText.meta(
                    color: hasNote ? p.textSoft : p.textFaint,
                    size: 12,
                  ),
                ),
              ],
            ),
          ),
          Text(
            hasNote ? 'Edit' : 'Add',
            style: DfText.label(color: p.yellow, size: 12.5),
          ),
        ],
      ),
    );
  }
}

/// `Day 3 · Legs & core · 3 of 7`: the exercise's day and its place in it.
@visibleForTesting
String exerciseSubtitle(List<PlanExercise> all, int index, String planTitle) {
  final ex = all[index];
  final sameDay = [
    for (var i = 0; i < all.length; i++)
      if (all[i].week == ex.week && all[i].day == ex.day) i,
  ];
  final position = sameDay.indexOf(index) + 1;
  final title = ex.dayTitle.trim().isNotEmpty ? ex.dayTitle.trim() : planTitle;
  return 'Day ${ex.day} · $title · $position of ${sameDay.length}';
}

/// Last time / personal best tile: label, value and a small note, with the
/// personal best picked out in yellow.
class _MiniStat extends StatelessWidget {
  const _MiniStat({
    required this.label,
    required this.value,
    required this.note,
    this.highlight = false,
  });

  final String label;
  final String value;
  final String note;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final p = context.df;
    return DfCard(
      radius: 16,
      padding: const EdgeInsets.all(13),
      background: highlight ? p.yellow.withValues(alpha: 0.1) : p.surface,
      borderColor: highlight ? p.yellow.withValues(alpha: 0.35) : p.border,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: DfText.eyebrow(
              size: 9.5,
              color: highlight ? p.yellow : p.textMuted,
            ).copyWith(letterSpacing: 1.2),
          ),
          const SizedBox(height: 6),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: DfText.number(19, color: highlight ? p.yellow : p.text),
          ),
          const SizedBox(height: 4),
          Text(note, style: DfText.meta(color: p.textDim, size: 11)),
        ],
      ),
    );
  }
}

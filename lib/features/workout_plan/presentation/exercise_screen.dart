import 'package:deepfitness/core/haptics.dart';
import 'package:deepfitness/app/colors.dart';
import 'package:deepfitness/core/constants/app_constants.dart';
import 'package:deepfitness/core/models/assigned_plan.dart';
import 'package:deepfitness/core/repositories/repository_failure.dart';
import 'package:deepfitness/core/widgets/df_button.dart';
import 'package:deepfitness/core/widgets/df_card.dart';
import 'package:deepfitness/core/widgets/df_chrome.dart';
import 'package:deepfitness/features/auth/application/auth_controller.dart';
import 'package:deepfitness/features/workout_plan/application/assigned_plan_controller.dart';
import 'package:deepfitness/features/workout_plan/presentation/skip_reason_sheet.dart';
import 'package:deepfitness/core/widgets/df_looping_video.dart';
import 'package:deepfitness/core/widgets/df_network_image.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The exercise the member is on: tick off sets, then complete or skip.
///
/// It always shows the current exercise of the plan on screen (the one
/// picked on the home screen, or the default) rather than an index passed
/// in, so a plan advanced on another device cannot leave this screen
/// logging against the wrong one.
class ExerciseScreen extends ConsumerStatefulWidget {
  const ExerciseScreen({super.key});

  @override
  ConsumerState<ExerciseScreen> createState() => _ExerciseScreenState();
}

class _ExerciseScreenState extends ConsumerState<ExerciseScreen> {
  int _setsDone = 0;

  Future<void> _finish(
    AssignedPlan plan,
    PlanExercise exercise, {
    required bool skipped,
  }) async {
    final isLapsed = ref.read(authControllerProvider).value?.isLapsed ?? false;
    if (isLapsed) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text(AppConstants.lapsedActionMessage)),
      );
      return;
    }

    SkipChoice? choice;
    if (skipped) {
      // A skip is refused without a reason, and still advances the plan,
      // so a member is never stuck on an exercise they cannot do today.
      choice = await showSkipReasonSheet(context);
      if (choice == null || !mounted) return;
    }

    final controller = ref.read(planProgressControllerProvider.notifier);
    final ok = skipped
        ? await controller.skip(
            plan: plan,
            exercise: exercise,
            reason: choice!.reason,
            note: choice.note,
          )
        : await controller.complete(
            plan: plan,
            exercise: exercise,
            setsDone: _setsDone,
          );

    if (!mounted) return;
    if (ok) {
      if (!skipped) Haptics.success();
      setState(() => _setsDone = 0);
      Navigator.of(context).pop();
    } else {
      final error = ref.read(planProgressControllerProvider).error;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            error is RepositoryFailure
                ? error.message
                : 'Could not save that. Try again.',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final plan = ref.watch(planOnScreenProvider).value;
    final exercise = plan?.currentExercise;
    final busy = ref.watch(planProgressControllerProvider).isLoading;
    final isLapsed = ref.watch(authControllerProvider).value?.isLapsed ?? false;
    final theme = Theme.of(context).textTheme;

    if (plan == null || exercise == null) {
      return Scaffold(
        backgroundColor: AppColors.surface,
        appBar: AppBar(),
        body: const DfMessage(
          icon: Icons.check_circle_outline,
          title: 'Nothing to do',
          body: 'Every exercise in this plan is behind you.',
        ),
      );
    }

    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: AppBar(
        title: DfBrandTitle('EXERCISE ${plan.currentIndex + 1}'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: Insets.margin),
            child: Center(
              child: DfLabel(
                '${plan.exercises.length - plan.currentIndex} remaining',
              ),
            ),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
            Insets.margin,
            Insets.md,
            Insets.margin,
            Insets.xl,
          ),
          children: [
            if (exercise.stillUrl != null || exercise.videoUrl != null)
              _Demonstration(
                stillUrl: exercise.stillUrl,
                // A trainer's own photo is a deliberate choice, so it is
                // shown as it is rather than covered by the pack's clip.
                videoUrl: exercise.photoUrl == null ? exercise.videoUrl : null,
              ),
            const SizedBox(height: Insets.md),
            Text(exercise.name.toUpperCase(), style: theme.headlineLarge),
            const SizedBox(height: Insets.xs),
            Row(
              children: [
                const Icon(
                  Icons.track_changes,
                  size: 14,
                  color: AppColors.primaryContainer,
                ),
                const SizedBox(width: Insets.xs),
                DfLabel(
                  '${exercise.sets} sets × ${exercise.reps} reps',
                  colour: AppColors.onSurfaceVariant,
                ),
                if (exercise.muscleGroup.isNotEmpty) ...[
                  const SizedBox(width: Insets.sm),
                  DfLabel('• ${exercise.muscleGroup}'),
                ],
              ],
            ),
            if (exercise.description.isNotEmpty) ...[
              const SizedBox(height: Insets.md),
              Text(
                exercise.description,
                style: theme.bodyMedium?.copyWith(
                  color: AppColors.onSurfaceVariant,
                ),
              ),
            ],
            if (exercise.instructions.isNotEmpty) ...[
              const SizedBox(height: Insets.md),
              _Instructions(steps: exercise.instructions),
            ],
            if (exercise.note.isNotEmpty) ...[
              const SizedBox(height: Insets.md),
              DfCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const DfLabel(
                      "Trainer's note",
                      colour: AppColors.primaryContainer,
                    ),
                    const SizedBox(height: Insets.xs),
                    Text(exercise.note, style: theme.bodyMedium),
                  ],
                ),
              ),
            ],
            const SizedBox(height: Insets.lg),
            DfCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Expanded(child: DfLabel('Sets logged')),
                      DfLabel(
                        '$_setsDone of ${exercise.sets}',
                        colour: AppColors.primaryContainer,
                      ),
                    ],
                  ),
                  const SizedBox(height: Insets.md),
                  _SetGrid(
                    total: exercise.sets,
                    reps: exercise.reps,
                    done: _setsDone,
                    onChanged: busy
                        ? null
                        : (value) => setState(() => _setsDone = value),
                  ),
                ],
              ),
            ),
            const SizedBox(height: Insets.lg),
            if (isLapsed) ...[
              const DfLapsedBanner(),
              const SizedBox(height: Insets.md),
            ],
            DfPrimaryButton(
              label: 'Mark complete',
              trailingIcon: Icons.check,
              busy: busy,
              onPressed: () => _finish(plan, exercise, skipped: false),
            ),
            const SizedBox(height: Insets.sm),
            DfSecondaryButton(
              label: 'Skip this exercise',
              icon: Icons.skip_next,
              onPressed: busy
                  ? null
                  : () => _finish(plan, exercise, skipped: true),
            ),
          ],
        ),
      ),
    );
  }
}

/// The demonstration for the current exercise: the looping clip where the
/// exercise has one, else its still.
///
/// Square, because the animation pack is square and cropping a body
/// demonstration to a letterbox cuts off the head and the feet — which is
/// most of what makes the movement readable. Capped so it does not take the
/// whole screen on a tall phone and push the set grid below the fold.
///
/// It reserves its space before the image arrives, so the controls under it
/// do not jump once the network answers.
class _Demonstration extends StatelessWidget {
  const _Demonstration({this.stillUrl, this.videoUrl});

  final String? stillUrl;
  final String? videoUrl;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 320),
        child: AspectRatio(
          aspectRatio: 1,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(Radii.base),
            child: ColoredBox(
              color: AppColors.surfaceContainerLow,
              // A missing demonstration is not worth an error state: the
              // name, the sets and the instructions are all still there.
              child: videoUrl == null
                  ? DfNetworkImage(url: stillUrl)
                  : DfLoopingVideo(videoUrl: videoUrl!, posterUrl: stillUrl),
            ),
          ),
        ),
      ),
    );
  }
}

/// One tile per set, showing the target, filling as they are logged.
class _SetGrid extends StatelessWidget {
  const _SetGrid({
    required this.total,
    required this.reps,
    required this.done,
    this.onChanged,
  });

  final int total;
  final int reps;
  final int done;
  final ValueChanged<int>? onChanged;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: Insets.sm,
      runSpacing: Insets.sm,
      children: List.generate(total, (index) {
        final filled = index < done;
        return GestureDetector(
          // Tapping the last filled tile undoes it, so a mis-tap does
          // not need the screen to be left and come back.
          onTap: onChanged == null
              ? null
              : () =>
                    onChanged!(filled && index == done - 1 ? index : index + 1),
          child: Container(
            width: 88,
            padding: const EdgeInsets.symmetric(vertical: Insets.sm),
            decoration: BoxDecoration(
              color: filled
                  ? AppColors.primaryContainer
                  : AppColors.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(Radii.sm),
            ),
            child: Column(
              children: [
                DfLabel(
                  'Set ${index + 1}',
                  colour: filled
                      ? AppColors.onPrimaryContainer
                      : AppColors.onSurfaceVariant,
                ),
                const SizedBox(height: 2),
                Text(
                  '× $reps',
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    color: filled
                        ? AppColors.onPrimaryContainer
                        : AppColors.onSurface,
                  ),
                ),
              ],
            ),
          ),
        );
      }),
    );
  }
}

/// The pack's step-by-step coaching, numbered.
class _Instructions extends StatelessWidget {
  const _Instructions({required this.steps});

  final List<String> steps;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    return DfCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const DfLabel('How to do it', colour: AppColors.primaryContainer),
          const SizedBox(height: Insets.sm),
          for (var i = 0; i < steps.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: Insets.xs),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 24,
                    child: Text(
                      '${i + 1}.',
                      style: theme.bodyMedium?.copyWith(
                        color: AppColors.primaryContainer,
                      ),
                    ),
                  ),
                  Expanded(child: Text(steps[i], style: theme.bodyMedium)),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

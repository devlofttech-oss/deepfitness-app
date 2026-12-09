import 'package:deepfitness/app/v2_theme.dart';
import 'package:deepfitness/core/widgets/v2/v2_kit.dart';
import 'package:deepfitness/features/auth/application/auth_controller.dart';
import 'package:deepfitness/features/workout_plan/application/active_workout_controller.dart';
import 'package:deepfitness/features/workout_plan/application/assigned_plan_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// Design reasons offered on the dedicated Skip Exercise screen. The label
/// is what is stored as the skip reason; the note only explains it.
const List<String> kSkipScreenReasons = [
  'Equipment in use',
  'Sore or injured',
  'Short on time',
  'Too difficult today',
  'Other',
];

const Map<String, String> _reasonNotes = {
  'Equipment in use': 'Someone else had the station',
  'Sore or injured': 'Flagged to your trainer',
  'Short on time': 'Cut the session early',
  'Too difficult today': 'Trainer may scale it down',
  'Other': 'Add a note below',
};

/// Full-screen Skip Exercise flow capturing the reason and trainer note while
/// warning that three skips in a row alert the trainer.
class SkipReasonScreen extends ConsumerStatefulWidget {
  const SkipReasonScreen({super.key});

  @override
  ConsumerState<SkipReasonScreen> createState() => _SkipReasonScreenState();
}

class _SkipReasonScreenState extends ConsumerState<SkipReasonScreen> {
  final _noteController = TextEditingController();
  String? _selectedReason;
  bool _submitting = false;

  @override
  void dispose() {
    _noteController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.df;
    final auth = ref.watch(authControllerProvider).value;
    final isLapsed = auth?.isLapsed ?? false;
    final plan = ref.watch(planOnScreenProvider).asData?.value;
    final exercise = plan?.currentExercise;

    if (plan == null || exercise == null) {
      return DfScreen(
        header: const DfTopBar(title: 'SKIP EXERCISE'),
        body: DfCard(
          child: Text(
            'Nothing left to skip in this workout.',
            style: DfText.body(color: p.textMuted),
          ),
        ),
        footer: PrimaryButton(
          label: 'BACK TO PLAN',
          onPressed: () => context.go('/plan'),
        ),
      );
    }

    return DfScreen(
      header: DfTopBar(title: 'SKIP EXERCISE', subtitle: exercise.name),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Skipping is logged against the session so your completion rate '
            'stays honest. Pick the closest reason.',
            style: DfText.body(color: p.textMuted, size: 13),
          ),
          const SizedBox(height: DfSpacing.lg),
          for (var i = 0; i < kSkipScreenReasons.length; i++) ...[
            if (i > 0) const SizedBox(height: 9),
            _ReasonOptionCard(
              label: kSkipScreenReasons[i],
              note: _reasonNotes[kSkipScreenReasons[i]] ?? '',
              selected: _selectedReason == kSkipScreenReasons[i],
              onTap: _submitting
                  ? null
                  : () =>
                        setState(() => _selectedReason = kSkipScreenReasons[i]),
            ),
          ],
          const SizedBox(height: DfSpacing.lg),
          DfTextField(
            label: 'ANYTHING TO ADD? (OPTIONAL)',
            controller: _noteController,
            hint: 'Tell your trainer what happened',
            maxLines: 3,
          ),
          const SizedBox(height: DfSpacing.md),
          const DfBanner(
            message:
                'A skipped exercise still unlocks the next day. '
                'Skipping three in a row tells your trainer to check in.',
          ),
          const SizedBox(height: 16),
        ],
      ),
      footer: isLapsed
          ? SecondaryButton(
              label: 'Renew membership to continue',
              tone: SecondaryTone.purple,
              onPressed: () => context.push('/renew'),
            )
          : Row(
              children: [
                SizedBox(
                  width: 110,
                  child: SecondaryButton(
                    label: 'Cancel',
                    onPressed: _submitting
                        ? null
                        : () => context.canPop()
                              ? context.pop()
                              : context.go('/plan/active'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: PrimaryButton(
                    label: 'CONFIRM SKIP',
                    isLoading: _submitting,
                    onPressed: _selectedReason == null || _submitting
                        ? null
                        : _confirmSkip,
                  ),
                ),
              ],
            ),
    );
  }

  Future<void> _confirmSkip() async {
    final plan = ref.read(planOnScreenProvider).asData?.value;
    final exercise = plan?.currentExercise;
    final reason = _selectedReason;
    if (plan == null || exercise == null || reason == null) return;

    setState(() => _submitting = true);
    final session = ref.read(activeWorkoutSessionProvider);
    final trimmedNote = _noteController.text.trim();
    final currentGroups = plan.dayGroups;
    final currentDay = currentGroups.isEmpty
        ? null
        : currentGroups.firstWhere(
            (g) => g.isCurrent,
            orElse: () => currentGroups.last,
          );
    final finishingDayOrPlan = currentDay != null
        ? plan.currentIndex >= currentDay.endIndex
        : plan.currentIndex + 1 >= plan.exercises.length;
    final nextIdx = plan.currentIndex + 1;
    final nextLabel = nextIdx < plan.exercises.length
        ? plan.exercises[nextIdx].name
        : 'Plan complete';

    final ok = await ref
        .read(planProgressControllerProvider.notifier)
        .skip(
          plan: plan,
          exercise: exercise,
          reason: reason,
          note: trimmedNote.isEmpty ? null : trimmedNote,
          startedAt: session?.startedAt,
          workoutSessionId: session?.workoutSessionId,
        );

    if (!mounted) return;
    setState(() => _submitting = false);

    if (!ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Could not record skip. Check your connection or membership.',
            style: DfText.body(color: context.df.text),
          ),
        ),
      );
      return;
    }

    ref
        .read(activeWorkoutSessionProvider.notifier)
        .recordSkippedExercise(
          dayLabel: 'Day ${exercise.day}',
          nextUnlockedLabel: nextLabel,
        );

    if (finishingDayOrPlan) {
      context.go('/plan/complete');
    } else if (context.canPop()) {
      context.pop();
    } else {
      context.go('/plan/active');
    }
  }
}

class _ReasonOptionCard extends StatelessWidget {
  const _ReasonOptionCard({
    required this.label,
    required this.note,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final String note;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.df;
    return Semantics(
      inMutuallyExclusiveGroup: true,
      checked: selected,
      button: true,
      child: Material(
        color: selected ? p.yellow.withValues(alpha: 0.1) : p.surface,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: selected ? p.yellow : p.borderStrong),
            ),
            child: Row(
              children: [
                Icon(
                  selected
                      ? Icons.radio_button_checked_rounded
                      : Icons.radio_button_unchecked_rounded,
                  size: 22,
                  color: selected ? p.yellow : p.textFaint,
                ),
                const SizedBox(width: 13),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(label, style: DfText.label(color: p.text, size: 14)),
                      if (note.isNotEmpty) ...[
                        const SizedBox(height: 1),
                        Text(
                          note,
                          style: DfText.meta(color: p.textDim, size: 11.5),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

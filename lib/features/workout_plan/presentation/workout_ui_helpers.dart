import 'package:deepfitness/app/v2_theme.dart';
import 'package:deepfitness/core/models/assigned_plan.dart';
import 'package:deepfitness/core/models/completion_log.dart';
import 'package:deepfitness/core/models/member.dart';
import 'package:deepfitness/core/models/member_stats.dart';
import 'package:deepfitness/core/utils/units.dart';
import 'package:deepfitness/core/widgets/v2/v2_kit.dart';
import 'package:material_ui/material_ui.dart';

const _months = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

/// Formats a date compactly as `14 Apr`.
String formatShortMonthDay(DateTime date) =>
    '${date.day} ${_months[date.month - 1]}';

/// Formats an elapsed workout or rest duration as `MM:SS` or `H:MM:SS`.
String formatClockDuration(Duration duration) {
  final totalSeconds = duration.inSeconds < 0 ? 0 : duration.inSeconds;
  final hours = totalSeconds ~/ 3600;
  final minutes = (totalSeconds % 3600) ~/ 60;
  final seconds = totalSeconds % 60;
  final mm = minutes.toString().padLeft(2, '0');
  final ss = seconds.toString().padLeft(2, '0');
  return hours > 0 ? '$hours:$mm:$ss' : '$mm:$ss';
}

/// Compact summary of the last non-skipped log for an exercise.
String formatLastLogSummary(CompletionLog? log, WeightUnit unit) {
  if (log == null || log.skipped) return 'No prior log';
  if (log.sets.isNotEmpty) {
    var topWeight = 0.0;
    for (final s in log.sets) {
      if (s.weightKg > topWeight) topWeight = s.weightKg;
    }
    final firstReps = log.sets.first.reps;
    final setsReps = '${log.sets.length}×$firstReps';
    if (topWeight > 0) {
      return '$setsReps @ ${formatWeight(topWeight, unit)}';
    }
    return '$setsReps reps';
  }
  final repsPart = log.repsDone != null && log.repsDone! > 0
      ? '×${log.repsDone}'
      : '';
  return '${log.setsDone}$repsPart';
}

/// Compact personal best summary formatted in [unit].
String formatPersonalBestSummary(PersonalBestRecord? pb, WeightUnit unit) {
  if (pb == null || (pb.weightKg <= 0 && pb.reps <= 0)) return '—';
  if (pb.weightKg <= 0) return '${pb.reps} reps';
  return '${formatWeight(pb.weightKg, unit)} × ${pb.reps}';
}

/// Builds a concise target summary for an exercise in [unit].
String formatExerciseTargetSummary(PlanExercise ex, WeightUnit unit) {
  final base = '${ex.sets} sets × ${ex.reps} reps';
  final weight = ex.targetWeightKg;
  if (weight == null || weight <= 0) return base;
  return '$base @ ${formatWeight(weight, unit)}';
}

/// Tag pills (`muscleGroup`, `equipment`, `difficulty`) shown on exercise cards.
class ExerciseTagPills extends StatelessWidget {
  const ExerciseTagPills({super.key, required this.exercise});

  final PlanExercise exercise;

  @override
  Widget build(BuildContext context) {
    final p = context.df;
    final tags = [
      if (exercise.muscleGroup.trim().isNotEmpty) exercise.muscleGroup.trim(),
      if (exercise.equipment.trim().isNotEmpty) exercise.equipment.trim(),
      if (exercise.difficulty.trim().isNotEmpty) exercise.difficulty.trim(),
    ];
    if (tags.isEmpty) return const SizedBox.shrink();

    return Wrap(
      spacing: 7,
      runSpacing: 7,
      children: [
        for (final tag in tags)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: p.purple.withValues(alpha: 0.18),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: p.purple),
            ),
            child: Text(tag, style: DfText.label(color: p.textLilac, size: 11)),
          ),
      ],
    );
  }
}

/// Highlighted trainer instruction pill when an exercise has a trainer note.
class CoachNoteCallout extends StatelessWidget {
  const CoachNoteCallout({super.key, required this.note});

  final String note;

  @override
  Widget build(BuildContext context) {
    final trimmed = note.trim();
    if (trimmed.isEmpty) return const SizedBox.shrink();
    final p = context.df;
    return DfCard(
      background: p.surfaceMuted,
      borderColor: p.purple.withValues(alpha: 0.45),
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
      radius: DfSpacing.rRow,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.record_voice_over_rounded, size: 16, color: p.textLilac),
          const SizedBox(width: 9),
          Expanded(
            child: RichText(
              text: TextSpan(
                text: 'COACH: ',
                style: DfText.eyebrow(color: p.textLilac, size: 10),
                children: [
                  TextSpan(
                    text: trimmed,
                    style: DfText.meta(color: p.textSoft, size: 12),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Inline status pill (`UP NEXT`, `DONE`, `LOCKED`, `NEW PB`, etc.).
class WorkoutStatusPill extends StatelessWidget {
  const WorkoutStatusPill({
    super.key,
    required this.label,
    required this.foreground,
    required this.background,
    this.borderColor,
  });

  final String label;
  final Color foreground;
  final Color background;
  final Color? borderColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(8),
        border: borderColor == null ? null : Border.all(color: borderColor!),
      ),
      child: Text(label, style: DfText.eyebrow(color: foreground, size: 9.5)),
    );
  }
}

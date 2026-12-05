import 'package:deepfitness/app/colors.dart';
import 'package:deepfitness/core/widgets/df_button.dart';
import 'package:deepfitness/core/widgets/df_card.dart';
import 'package:material_ui/material_ui.dart';

/// The fixed list the specification sets: one tap picks the reason, and
/// reports group skips by it.
const kSkipReasons = <String>['Injury', 'Equipment unavailable', 'Other'];

/// What the member chose: one of [kSkipReasons], and optional words.
typedef SkipChoice = ({String reason, String? note});

/// Asks why an exercise is being skipped.
///
/// Returns the choice, or null if the member backed out. The document
/// requires a reason on every skip: it is what keeps a skipped exercise
/// readable in a report instead of an unexplained gap. The note is
/// optional for every reason.
Future<SkipChoice?> showSkipReasonSheet(BuildContext context) {
  return showModalBottomSheet<SkipChoice>(
    context: context,
    isScrollControlled: true,
    // Level 2 surface with its own border, so it reads as floating
    // above the cards rather than merging with them.
    backgroundColor: AppColors.surfaceContainerHigh,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(Radii.lg)),
      side: BorderSide(color: AppColors.surfaceContainerHighest),
    ),
    builder: (context) => const _SkipReasonSheet(),
  );
}

class _SkipReasonSheet extends StatefulWidget {
  const _SkipReasonSheet();

  @override
  State<_SkipReasonSheet> createState() => _SkipReasonSheetState();
}

class _SkipReasonSheetState extends State<_SkipReasonSheet> {
  final _noteController = TextEditingController();
  String? _selected;

  @override
  void dispose() {
    _noteController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        left: 24,
        right: 24,
        top: 24,
        bottom: MediaQuery.viewInsetsOf(context).bottom + 24,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(Radii.full),
              ),
            ),
          ),
          const SizedBox(height: Insets.lg),
          Text(
            'WHY ARE YOU SKIPPING THIS?',
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const SizedBox(height: Insets.xs),
          Text(
            'The plan still moves on, so you are never stuck. The reason '
            'is what makes this readable in your report later.',
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: AppColors.onSurfaceVariant),
          ),
          const SizedBox(height: Insets.md),
          // Plain tiles rather than RadioListTile: the radio group API has
          // churned across Flutter versions and this needs no part of it.
          for (final reason in kSkipReasons)
            Padding(
              padding: const EdgeInsets.only(bottom: Insets.sm),
              child: DfCard(
                onTap: () => setState(() => _selected = reason),
                padding: const EdgeInsets.symmetric(
                  horizontal: Insets.md,
                  vertical: Insets.md,
                ),
                colour: AppColors.surfaceContainer,
                borderColour: _selected == reason
                    ? AppColors.primaryContainer
                    : AppColors.surfaceContainerHighest,
                child: Row(
                  children: [
                    Icon(
                      _selected == reason
                          ? Icons.radio_button_checked
                          : Icons.radio_button_unchecked,
                      size: 20,
                      color: _selected == reason
                          ? AppColors.primaryContainer
                          : AppColors.outline,
                    ),
                    const SizedBox(width: Insets.md),
                    Expanded(child: Text(reason)),
                  ],
                ),
              ),
            ),
          TextField(
            controller: _noteController,
            textCapitalization: TextCapitalization.sentences,
            maxLength: 200,
            decoration: const InputDecoration(
              labelText: 'Add a note (optional)',
            ),
          ),
          const SizedBox(height: Insets.md),
          DfPrimaryButton(
            label: 'Skip and move on',
            trailingIcon: Icons.skip_next,
            // Disabled until a reason is picked, because a skip without
            // one is exactly what the rule exists to stop.
            onPressed: _selected == null
                ? null
                : () {
                    final note = _noteController.text.trim();
                    Navigator.of(context).pop<SkipChoice>((
                      reason: _selected!,
                      note: note.isEmpty ? null : note,
                    ));
                  },
          ),
          const SizedBox(height: 8),
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancel'),
          ),
        ],
      ),
    );
  }
}

import 'package:deepfitness/app/v2_theme.dart';
import 'package:deepfitness/core/models/progress_items.dart';
import 'package:deepfitness/core/widgets/v2/v2_kit.dart';
import 'package:material_ui/material_ui.dart';

/// Shared bottom sheet to edit a member's private personal note for an exercise
/// (up to 500 characters). Returns trimmed text or `null` if cancelled.
Future<String?> showExerciseNoteEditor(
  BuildContext context, {
  required String exerciseName,
  required String initialText,
}) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    backgroundColor: context.df.surface,
    shape: RoundedRectangleBorder(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
      side: BorderSide(color: context.df.border),
    ),
    builder: (context) => _ExerciseNoteEditorSheet(
      exerciseName: exerciseName,
      initialText: initialText,
    ),
  );
}

class _ExerciseNoteEditorSheet extends StatefulWidget {
  const _ExerciseNoteEditorSheet({
    required this.exerciseName,
    required this.initialText,
  });

  final String exerciseName;
  final String initialText;

  @override
  State<_ExerciseNoteEditorSheet> createState() =>
      _ExerciseNoteEditorSheetState();
}

class _ExerciseNoteEditorSheetState extends State<_ExerciseNoteEditorSheet> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialText);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.df;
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
          Text('YOUR NOTE', style: DfText.h3(color: p.text)),
          const SizedBox(height: 4),
          Text(
            '${widget.exerciseName} · saved privately to your account',
            style: DfText.meta(color: p.textMuted),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _controller,
            maxLines: 4,
            maxLength: ExerciseNote.maxLength,
            autofocus: true,
            cursorColor: p.yellow,
            style: DfText.body(color: p.text),
            decoration: InputDecoration(
              filled: true,
              fillColor: p.bg,
              hintText: 'Form cues, seat height, grip width...',
              hintStyle: DfText.meta(color: p.textFaint),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(13),
                borderSide: BorderSide(color: p.borderStrong),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(13),
                borderSide: BorderSide(color: p.borderStrong),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(13),
                borderSide: BorderSide(color: p.yellow, width: 1.4),
              ),
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              SizedBox(
                width: 100,
                child: SecondaryButton(
                  label: 'Clear',
                  onPressed: () => Navigator.of(context).pop(''),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: PrimaryButton(
                  label: 'SAVE NOTE',
                  onPressed: () =>
                      Navigator.of(context).pop(_controller.text.trim()),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

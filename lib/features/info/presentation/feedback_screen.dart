import 'package:deepfitness/app/v2_theme.dart';
import 'package:deepfitness/core/models/gym_info.dart';
import 'package:deepfitness/core/repositories/repository_failure.dart';
import 'package:deepfitness/core/widgets/v2/v2_kit.dart';
import 'package:deepfitness/features/auth/application/auth_controller.dart';
import 'package:deepfitness/features/info/data/info_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// V2 Send Feedback screen (`phase6.png`): topic chips (`FeedbackCategory`),
/// 1–5 rating bar, multiline message, contact permission toggle, submitting
/// directly into the private `feedback` Firestore collection.
class FeedbackScreen extends ConsumerStatefulWidget {
  const FeedbackScreen({super.key});

  @override
  ConsumerState<FeedbackScreen> createState() => _FeedbackScreenState();
}

class _FeedbackScreenState extends ConsumerState<FeedbackScreen> {
  final _messageController = TextEditingController();
  FeedbackCategory _category = FeedbackCategory.suggestion;
  int _rating = 5;
  bool _contactOk = true;
  bool _submitting = false;

  @override
  void dispose() {
    _messageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.df;
    final memberId = ref.watch(authControllerProvider).value?.member?.id;

    return DfScreen(
      header: const DfTopBar(
        title: 'SEND FEEDBACK',
        subtitle: 'Goes to the Deep Fitness team',
      ),
      footer: PrimaryButton(
        label: 'SEND FEEDBACK',
        icon: Icons.arrow_forward_rounded,
        isLoading: _submitting,
        onPressed: (memberId == null || _submitting)
            ? null
            : () => _submit(memberId),
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Tell us what is working and what is not. This goes straight to the gym, not to an app store.',
            style: DfText.body(color: p.textMuted),
          ),
          const SizedBox(height: 18),
          Text(
            'WHAT IS THIS ABOUT?',
            style: DfText.eyebrow(color: p.textMuted, size: 10.5),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 9,
            runSpacing: 9,
            children: [
              for (final cat in FeedbackCategory.values)
                ChoiceChipButton(
                  label: cat.label,
                  selected: _category == cat,
                  onPressed: () => setState(() => _category = cat),
                ),
            ],
          ),
          const SizedBox(height: 18),
          Text(
            'HOW IS THE APP TREATING YOU?',
            style: DfText.eyebrow(color: p.textMuted, size: 10.5),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              for (var n = 1; n <= 5; n++) ...[
                if (n > 1) const SizedBox(width: 9),
                Expanded(
                  child: Semantics(
                    label: 'Rate $n out of 5',
                    selected: n == _rating,
                    button: true,
                    child: GestureDetector(
                      onTap: () => setState(() => _rating = n),
                      child: Container(
                        height: 52,
                        decoration: BoxDecoration(
                          color: n == _rating ? p.yellow : p.surface,
                          borderRadius: BorderRadius.circular(13),
                          border: Border.all(
                            color: n == _rating ? p.yellow : p.borderStrong,
                          ),
                        ),
                        child: Center(
                          child: Text(
                            '$n',
                            style: DfText.number(
                              19,
                              color: n == _rating
                                  ? p.buttonFg
                                  : p.textChipMuted,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Not great', style: DfText.meta(color: p.textDim, size: 11)),
              Text('Love it', style: DfText.meta(color: p.textDim, size: 11)),
            ],
          ),
          const SizedBox(height: 18),
          DfTextField(
            label: 'YOUR MESSAGE',
            controller: _messageController,
            hint: 'The more specific the better — which screen, what you expected, what happened.',
            maxLines: 5,
          ),
          const SizedBox(height: 12),
          InkWell(
            onTap: () => setState(() => _contactOk = !_contactOk),
            borderRadius: BorderRadius.circular(10),
            child: Row(
              children: [
                Checkbox(
                  value: _contactOk,
                  onChanged: (v) => setState(() => _contactOk = v ?? false),
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    'You can contact me about this',
                    style: DfText.body(color: p.textSoft, size: 13),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
        ],
      ),
    );
  }

  Future<void> _submit(String memberId) async {
    final text = _messageController.text.trim();
    if (text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter a short message first.')),
      );
      return;
    }

    setState(() => _submitting = true);
    try {
      await ref
          .read(infoRepositoryProvider)
          .submitFeedback(
            memberId: memberId,
            category: _category,
            rating: _rating,
            message: text,
            contactOk: _contactOk,
          );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Thanks! Feedback sent to the team.')),
      );
      final router = GoRouter.maybeOf(context);
      if (router != null && router.canPop()) {
        router.pop();
      } else {
        Navigator.of(context).maybePop();
      }
    } on RepositoryFailure catch (err) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(err.message)));
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }
}

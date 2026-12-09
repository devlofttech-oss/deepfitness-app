import 'package:deepfitness/app/v2_theme.dart';
import 'package:deepfitness/core/widgets/v2/v2_kit.dart';
import 'package:deepfitness/features/info/application/info_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// V2 Help & FAQ screen (`phase6.png`): live search bar, collapsible FAQ
/// accordion backed by `config/faq`, and direct link to Send Feedback.
class HelpFaqScreen extends ConsumerStatefulWidget {
  const HelpFaqScreen({super.key});

  @override
  ConsumerState<HelpFaqScreen> createState() => _HelpFaqScreenState();
}

class _HelpFaqScreenState extends ConsumerState<HelpFaqScreen> {
  int? _openIndex = 0;
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final p = context.df;
    final faqsAsync = ref.watch(faqsProvider);

    return DfScreen(
      header: const DfTopBar(
        title: 'HELP & FAQ',
        subtitle: 'Booking, plans and membership',
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            height: 48,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(
              color: p.surface,
              borderRadius: BorderRadius.circular(13),
              border: Border.all(color: p.borderStrong),
            ),
            child: Row(
              children: [
                Icon(Icons.search_rounded, size: 18, color: p.textDim),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    style: DfText.label(color: p.text, size: 14),
                    cursorColor: p.yellow,
                    onChanged: (v) => setState(() => _query = v.trim()),
                    decoration: InputDecoration(
                      isDense: true,
                      border: InputBorder.none,
                      hintText: 'Search help',
                      hintStyle: DfText.meta(color: p.textFaint, size: 14),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          faqsAsync.when(
            loading: () => const Padding(
              padding: EdgeInsets.only(top: 32),
              child: Center(child: CircularProgressIndicator()),
            ),
            error: (err, _) => DfBanner(
              tone: BannerTone.warning,
              message: 'Could not load FAQ entries: $err',
            ),
            data: (faqs) {
              final q = _query.toLowerCase();
              final filtered = q.isEmpty
                  ? faqs
                  : faqs
                        .where(
                          (f) =>
                              f.question.toLowerCase().contains(q) ||
                              f.answer.toLowerCase().contains(q),
                        )
                        .toList();

              if (filtered.isEmpty) {
                return DfCard(
                  child: Text(
                    faqs.isEmpty
                        ? 'FAQs will appear here shortly.'
                        : 'No help articles match "$_query".',
                    style: DfText.body(color: p.textMuted),
                  ),
                );
              }

              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var i = 0; i < filtered.length; i++) ...[
                    if (i > 0) const SizedBox(height: 10),
                    _FaqAccordionTile(
                      question: filtered[i].question,
                      answer: filtered[i].answer,
                      expanded: _openIndex == i,
                      onTap: () => setState(
                        () => _openIndex = _openIndex == i ? null : i,
                      ),
                    ),
                  ],
                ],
              );
            },
          ),
          const SizedBox(height: 14),
          InkWell(
            onTap: () => context.push('/feedback'),
            borderRadius: BorderRadius.circular(15),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 14),
              decoration: BoxDecoration(
                color: p.purple.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(15),
                border: Border.all(color: p.purple),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.chat_bubble_outline_rounded,
                    size: 20,
                    color: p.iconTileFg,
                  ),
                  const SizedBox(width: 13),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Still stuck?',
                          style: DfText.label(color: p.text, size: 13.5),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Send us feedback and our Mysore team will follow up',
                          style: DfText.meta(color: p.textLilac, size: 11.5),
                        ),
                      ],
                    ),
                  ),
                  Icon(
                    Icons.chevron_right_rounded,
                    size: 20,
                    color: p.iconTileFg,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
        ],
      ),
    );
  }
}

class _FaqAccordionTile extends StatelessWidget {
  const _FaqAccordionTile({
    required this.question,
    required this.answer,
    required this.expanded,
    required this.onTap,
  });

  final String question;
  final String answer;
  final bool expanded;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.df;
    return Semantics(
      button: true,
      expanded: expanded,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(15),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 14),
          decoration: BoxDecoration(
            color: expanded ? p.yellow.withValues(alpha: 0.08) : p.surface,
            borderRadius: BorderRadius.circular(15),
            border: Border.all(
              color: expanded ? p.yellow.withValues(alpha: 0.35) : p.border,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      question,
                      style: DfText.label(color: p.text, size: 14),
                    ),
                  ),
                  const SizedBox(width: 10),
                  AnimatedRotation(
                    duration: const Duration(milliseconds: 160),
                    turns: expanded ? 0.25 : 0,
                    child: Icon(
                      Icons.chevron_right_rounded,
                      size: 20,
                      color: expanded ? p.yellow : p.textFaint,
                    ),
                  ),
                ],
              ),
              if (expanded) ...[
                const SizedBox(height: 10),
                Text(answer, style: DfText.body(color: p.textSoft, size: 13)),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

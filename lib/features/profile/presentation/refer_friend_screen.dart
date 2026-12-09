import 'package:deepfitness/app/v2_theme.dart';
import 'package:deepfitness/core/widgets/v2/v2_kit.dart';
import 'package:deepfitness/features/auth/application/auth_controller.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

/// V2 Refer a Friend screen (`phase6.png`) showing the member's `referralCode`,
/// clipboard Copy, how-it-works steps, and native Share sheet. Referral reward
/// tracking is omitted for v1 per plan scope.
class ReferFriendScreen extends ConsumerWidget {
  const ReferFriendScreen({super.key});

  static const _steps = [
    'Share your code with a friend from any app on your phone.',
    'They show it at the front desk when they sign up.',
    'The front desk notes your referral against both profiles.',
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.df;
    final member = ref.watch(authControllerProvider).value?.member;
    final rawCode = member?.referralCode?.trim() ?? '';
    final code = rawCode.isNotEmpty
        ? rawCode.toUpperCase()
        : (member != null
              ? 'DF${member.memberNumber ?? member.id.substring(0, 6).toUpperCase()}'
              : 'DEEPFIT');

    return DfScreen(
      header: const DfTopBar(title: 'REFER A FRIEND'),
      footer: PrimaryButton(
        label: 'SHARE INVITE',
        icon: Icons.ios_share_rounded,
        iconLeading: true,
        onPressed: () {
          SharePlus.instance.share(
            ShareParams(
              text:
                  'Join me at Deep Fitness Mysore! Show my invite code $code at the front desk.',
            ),
          );
        },
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          GradientPanel(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
            beamRight: 40,
            child: Column(
              children: [
                Container(
                  width: 62,
                  height: 62,
                  decoration: BoxDecoration(
                    color: p.yellow,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Icon(
                    Icons.card_giftcard_rounded,
                    size: 30,
                    color: p.buttonFg,
                  ),
                ),
                const SizedBox(height: 15),
                Text(
                  'TRAIN TOGETHER\nLIFT HEAVIER',
                  textAlign: TextAlign.center,
                  style: DfText.h1(color: p.onHero),
                ),
                const SizedBox(height: 10),
                Text(
                  'Invite friends to train at Deep Fitness Mysore by sharing your personal code below.',
                  textAlign: TextAlign.center,
                  style: DfText.body(color: p.onHeroMuted, size: 13),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          Text(
            'YOUR INVITE CODE',
            style: DfText.eyebrow(color: p.textMuted, size: 10.5),
          ),
          const SizedBox(height: 9),
          DfCard(
            borderColor: p.purple,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    code,
                    style: DfText.number(
                      26,
                      color: p.yellow,
                    ).copyWith(letterSpacing: 3),
                  ),
                ),
                SecondaryButton(
                  label: 'Copy',
                  expand: false,
                  height: 40,
                  tone: SecondaryTone.purple,
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: code));
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Invite code copied.')),
                    );
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          Text(
            'HOW IT WORKS',
            style: DfText.eyebrow(color: p.textMuted, size: 10.5),
          ),
          const SizedBox(height: 10),
          for (var i = 0; i < _steps.length; i++) ...[
            if (i > 0) const SizedBox(height: 9),
            DfCard(
              padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 13),
              child: Row(
                children: [
                  Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: p.yellow.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Center(
                      child: Text(
                        '${i + 1}',
                        style: DfText.number(15, color: p.yellow),
                      ),
                    ),
                  ),
                  const SizedBox(width: 13),
                  Expanded(
                    child: Text(
                      _steps[i],
                      style: DfText.body(color: p.textSoft),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 16),
        ],
      ),
    );
  }
}

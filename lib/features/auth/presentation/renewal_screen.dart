import 'package:deepfitness/app/v2_theme.dart';
import 'package:deepfitness/core/constants/app_constants.dart';
import 'package:deepfitness/core/utils/ist_time.dart';
import 'package:deepfitness/core/widgets/df_chrome.dart';
import 'package:deepfitness/core/widgets/v2/v2_kit.dart';
import 'package:deepfitness/features/auth/application/auth_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// Shown when a membership has lapsed. The member stays signed in and keeps
/// access to past workout history, weight logs, progress photos, and profile.
class RenewalScreen extends ConsumerWidget {
  const RenewalScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.df;
    final member = ref.watch(authControllerProvider).value?.member;
    final expiry = member?.expiryDate;

    return DfScreen(
      body: Padding(
        padding: const EdgeInsets.symmetric(vertical: 28),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Center(child: DfAppLogo(size: 64, highQuality: true)),
            const SizedBox(height: 24),
            GradientPanel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'MEMBERSHIP LAPSED',
                    style: DfText.eyebrow(color: p.yellow, size: 11),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'TIME TO RENEW AT THE FRONT DESK',
                    style: DfText.h2(color: p.onHero),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    expiry == null
                        ? 'Speak to reception to reactivate class booking and training plans.'
                        : 'Ended on ${formatIstDate(expiry)} ${expiry.year}. '
                              'Speak to reception to renew and unlock booking right away.',
                    style: DfText.body(color: p.onHeroMuted, size: 13),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            const DfBanner(
              message:
                  'Your history, weight log, progress photos, and on-demand classes '
                  'remain available while lapsed.',
              icon: Icons.lock_open_rounded,
              tone: BannerTone.info,
            ),
            const SizedBox(height: 24),
            PrimaryButton(
              label: 'SEE MY PAST WORKOUTS',
              icon: Icons.arrow_forward_rounded,
              onPressed: () => context.go('/reports'),
            ),
            const SizedBox(height: 12),
            SecondaryButton(
              label: 'MY PROFILE',
              tone: SecondaryTone.purple,
              onPressed: () => context.go('/profile'),
            ),
            const SizedBox(height: 20),
            Text(
              AppConstants.supportEmail,
              textAlign: TextAlign.center,
              style: DfText.meta(color: p.textDim),
            ),
          ],
        ),
      ),
    );
  }
}

import 'package:deepfitness/app/v2_theme.dart';
import 'package:deepfitness/core/models/member.dart';
import 'package:deepfitness/core/utils/ist_time.dart';
import 'package:deepfitness/core/widgets/df_chrome.dart';
import 'package:deepfitness/core/widgets/df_network_image.dart';
import 'package:deepfitness/core/widgets/v2/v2_kit.dart';
import 'package:deepfitness/features/auth/application/auth_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// Digital membership card displaying member ID, plan label, and expiry status.
class MembershipCardScreen extends ConsumerWidget {
  const MembershipCardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final member = ref.watch(authControllerProvider).value?.member;

    return DfScreen(
      header: const DfTopBar(title: 'MEMBERSHIP CARD'),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _MembershipPosterCard(member: member),
          const SizedBox(height: 18),
          const DfBanner(
            message: 'Show this at the front desk. It updates the moment reception renews your membership.',
            tone: BannerTone.info,
          ),
          const SizedBox(height: 12),
          const DfBanner(
            icon: Icons.notifications_none_rounded,
            message: 'We will remind you 7 days before expiry so booking never locks up.',
            tone: BannerTone.success,
          ),
        ],
      ),
    );
  }
}

class _MembershipPosterCard extends StatelessWidget {
  const _MembershipPosterCard({required this.member});

  final Member? member;

  static const _months = [
    'JAN',
    'FEB',
    'MAR',
    'APR',
    'MAY',
    'JUN',
    'JUL',
    'AUG',
    'SEP',
    'OCT',
    'NOV',
    'DEC',
  ];

  String _formatMonthYear(DateTime? dt) {
    if (dt == null) return '—';
    final ist = toIst(dt);
    return '${_months[ist.month - 1]} ${ist.year}';
  }

  String _formatDayMonthYear(DateTime? dt) {
    if (dt == null) return 'OPEN';
    final ist = toIst(dt);
    return '${ist.day} ${_months[ist.month - 1]} ${ist.year}';
  }

  @override
  Widget build(BuildContext context) {
    final p = context.df;
    final name = (member?.name ?? '').trim();
    final initial = name.isEmpty ? 'M' : name[0].toUpperCase();
    final numberText = member?.memberNumber?.toString() ?? '—';
    final planText = (member?.effectivePlanLabel ?? 'Member').toUpperCase();
    final lapsed = member?.isLapsed ?? false;
    final expiry = member?.expiryDate;
    final daysRemaining = expiry?.difference(DateTime.now()).inDays;

    final statusLabel = lapsed
        ? 'Lapsed · Renew at front desk'
        : daysRemaining == null
        ? 'Active membership'
        : 'Active · ${daysRemaining.clamp(0, 9999)} days remaining';

    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        gradient: p.heroWash,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Stack(
        children: [
          const LightBeam(
            right: 44,
            width: 24,
            height: 320,
            top: -70,
            color: Color(0x80FFC800),
          ),
          Padding(
            padding: const EdgeInsets.all(22),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    const DfAppLogo(size: 36, radius: 11),
                    const SizedBox(width: 12),
                    Text(
                      'DEEP FITNESS MYSORE',
                      style: DfText.eyebrow(
                        color: p.onHeroMuted,
                        size: 10.5,
                      ).copyWith(letterSpacing: 1.8),
                    ),
                  ],
                ),
                const SizedBox(height: 22),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Container(
                      width: 76,
                      height: 76,
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.36),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.3),
                          width: 1.5,
                        ),
                        image:
                            member?.photoUrl != null &&
                                member!.photoUrl!.isNotEmpty
                            ? DecorationImage(
                                image: dfAvatarImageProvider(
                                  member!.photoUrl!,
                                  cacheSize: 160,
                                ),
                                fit: BoxFit.cover,
                              )
                            : null,
                      ),
                      child:
                          member?.photoUrl != null &&
                              member!.photoUrl!.isNotEmpty
                          ? null
                          : Center(
                              child: Text(
                                initial,
                                style: DfText.number(30, color: p.onHero),
                              ),
                            ),
                    ),
                    const SizedBox(width: 15),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            name.isEmpty ? 'MEMBER' : name.toUpperCase(),
                            style: DfText.h2(color: p.onHero)
                                .copyWith(fontSize: 28),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 5),
                          Text(
                            'Member ID $numberText',
                            style: DfText.meta(color: p.onHeroMuted, size: 12),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 22),
                Wrap(
                  spacing: 22,
                  runSpacing: 10,
                  children: [
                    _Field(
                      label: 'MEMBER SINCE',
                      value: _formatMonthYear(
                        member?.joinedAt ?? member?.base.createdAt,
                      ),
                    ),
                    _Field(
                      label: 'VALID UNTIL',
                      value: _formatDayMonthYear(expiry),
                    ),
                    _Field(label: 'PLAN', value: planText),
                  ],
                ),
                const SizedBox(height: 20),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 13,
                    vertical: 11,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.36),
                    borderRadius: BorderRadius.circular(13),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 9,
                        height: 9,
                        decoration: BoxDecoration(
                          color: lapsed ? p.danger : DfPalette.dark.success,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 11),
                      Expanded(
                        child: Text(
                          statusLabel,
                          style: DfText.label(color: p.onHero, size: 12.5),
                        ),
                      ),
                      if (expiry != null)
                        Text(
                          'Renews ${formatIstDate(expiry)}',
                          style: DfText.meta(color: p.onHeroMuted, size: 11),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Field extends StatelessWidget {
  const _Field({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final p = context.df;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          style: DfText.eyebrow(
            color: p.onHeroMuted,
            size: 9.5,
          ).copyWith(letterSpacing: 1.3),
        ),
        const SizedBox(height: 3),
        Text(value, style: DfText.number(17, color: p.onHero)),
      ],
    );
  }
}

import 'package:cloud_functions/cloud_functions.dart';
import 'package:deepfitness/app/v2_theme.dart';
import 'package:deepfitness/core/models/gym_info.dart';
import 'package:deepfitness/core/models/member.dart';
import 'package:deepfitness/core/services/functions_provider.dart';
import 'package:deepfitness/core/utils/ist_time.dart';
import 'package:deepfitness/core/utils/units.dart';
import 'package:deepfitness/core/widgets/df_network_image.dart';
import 'package:deepfitness/core/widgets/v2/v2_kit.dart';
import 'package:deepfitness/features/auth/application/auth_controller.dart';
import 'package:deepfitness/features/info/application/info_providers.dart';
import 'package:deepfitness/features/progress/application/progress_providers.dart';
import 'package:deepfitness/features/workout_plan/presentation/workout_ui_helpers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

/// V2 Profile screen (`phase6.png`): identity header, BMI / Weight / Sessions
/// tiles, Goal panel, Staff trainer card with direct Call/WhatsApp, and nav
/// links to Membership Card, Weight Log, Photos, Gym Info, FAQ, Feedback,
/// Refer a Friend, and Settings.
class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.df;
    final auth = ref.watch(authControllerProvider).value;
    final member = auth?.member;

    if (member == null) {
      return DfScreen(
        header: const DfTopBar(showBack: false, title: 'PROFILE'),
        body: const Padding(
          padding: EdgeInsets.only(top: 48),
          child: Center(child: CircularProgressIndicator()),
        ),
      );
    }

    final stats = ref.watch(memberStatsProvider).asData?.value;
    final unit = member.preferredUnit;
    final bmi = member.bmi;
    final bmiLabel = bmiCategoryLabel(bmi).toUpperCase();
    final weightDisplay = member.currentWeight > 0
        ? formatWeightNumber(member.currentWeight, unit)
        : '—';
    final sessionsDisplay = '${stats?.totalSessions ?? 0}';
    final goalText = member.goal.trim().isNotEmpty
        ? MemberGoal.labelFor(member.goal).toUpperCase()
        : 'SET YOUR GOAL';

    final trainerId = member.trainerId?.trim() ?? '';
    final staffAsync = trainerId.isNotEmpty
        ? ref.watch(staffMemberProvider(trainerId))
        : const AsyncValue<StaffMember?>.data(null);
    final trainer = staffAsync.asData?.value;

    return DfScreen(
      header: DfTopBar(
        showBack: false,
        title: 'PROFILE',
        action: IconSquareButton(
          icon: Icons.settings_outlined,
          semanticLabel: 'Settings',
          onPressed: () => context.push('/settings'),
        ),
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _IdentityHeader(member: member),
          const SizedBox(height: DfSpacing.lg),
          Row(
            children: [
              Expanded(
                child: StatTile(
                  value: bmi == null ? '—' : bmi.toStringAsFixed(1),
                  label: bmi == null ? 'BMI' : 'BMI · $bmiLabel',
                  valueColor: p.yellow,
                  valueSize: 22,
                ),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: StatTile(
                  value: weightDisplay,
                  label: 'WEIGHT (${weightUnitLabel(unit).toUpperCase()})',
                  valueSize: 22,
                  onTap: () => context.push('/weight-log'),
                ),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: StatTile(
                  value: sessionsDisplay,
                  label: 'SESSIONS',
                  valueSize: 22,
                  onTap: () => context.go('/reports'),
                ),
              ),
            ],
          ),
          const SizedBox(height: DfSpacing.lg),
          GestureDetector(
            onTap: () => context.push('/profile/edit'),
            child: GradientPanel(
              padding: const EdgeInsets.symmetric(horizontal: 17, vertical: 15),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'YOUR GOAL',
                    style: DfText.eyebrow(color: p.yellow, size: 10),
                  ),
                  const SizedBox(height: 5),
                  Text(goalText, style: DfText.h2(color: p.onHero)),
                  const SizedBox(height: 3),
                  Text(
                    'Managed by Deep Fitness staff · tap to view profile',
                    style: DfText.meta(color: p.onHeroMuted, size: 11.5),
                  ),
                ],
              ),
            ),
          ),
          if (trainer != null ||
              (member.trainerName?.trim().isNotEmpty ?? false)) ...[
            const SizedBox(height: DfSpacing.lg),
            _TrainerContactCard(
              name: trainer?.name ?? member.trainerName!,
              role: trainer?.role ?? 'Trainer',
              phone: trainer?.phone,
              whatsapp: trainer?.whatsapp,
              photoUrl: trainer?.photoUrl,
              specialty: trainer?.specialty,
              bio: trainer?.bio,
            ),
          ],
          const SizedBox(height: DfSpacing.lg),
          DfNavRow(
            icon: Icons.badge_outlined,
            label: 'Membership card',
            subtitle:
                '${member.effectivePlanLabel}${member.memberNumber != null ? ' · ID ${member.memberNumber}' : ''}',
            onTap: () => context.push('/membership-card'),
          ),
          const SizedBox(height: 8),
          DfNavRow(
            icon: Icons.monitor_weight_outlined,
            label: 'Weight log',
            onTap: () => context.push('/weight-log'),
          ),
          const SizedBox(height: 8),
          DfNavRow(
            icon: Icons.photo_camera_outlined,
            label: 'Progress photos',
            onTap: () => context.push('/progress-photos'),
          ),
          const SizedBox(height: 8),
          DfNavRow(
            icon: Icons.info_outline_rounded,
            label: 'Gym information',
            onTap: () => context.push('/gym-info'),
          ),
          const SizedBox(height: 8),
          DfNavRow(
            icon: Icons.card_giftcard_rounded,
            label: 'Refer a friend',
            onTap: () => context.push('/refer-friend'),
          ),
          const SizedBox(height: 8),
          DfNavRow(
            icon: Icons.settings_outlined,
            label: 'Settings',
            onTap: () => context.push('/settings'),
          ),
          const SizedBox(height: 16),
        ],
      ),
    );
  }
}

class _IdentityHeader extends StatelessWidget {
  const _IdentityHeader({required this.member});

  final Member member;

  @override
  Widget build(BuildContext context) {
    final p = context.df;
    final initial = member.name.trim().isEmpty
        ? 'M'
        : member.name.trim()[0].toUpperCase();
    final joined = member.joinedAt ?? member.base.createdAt;
    final memberIdLabel = member.memberNumber != null
        ? 'ID ${member.memberNumber}'
        : 'ID ${member.id.length > 6 ? member.id.substring(0, 6).toUpperCase() : member.id}';
    final subLine = [
      if (joined != null)
        'Member since ${formatIstMonth(joined)} ${toIst(joined).year}',
      memberIdLabel,
    ].join(' · ');

    final lapsed = member.isLapsed;
    final daysLeft = member.expiryDate?.difference(DateTime.now()).inDays;
    final statusBadge = lapsed
        ? 'MEMBERSHIP LAPSED'
        : (daysLeft != null && daysLeft >= 0
              ? 'ACTIVE · $daysLeft DAYS LEFT'
              : 'ACTIVE MEMBER');

    return Row(
      children: [
        Container(
          width: 66,
          height: 66,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [p.purple, p.purpleDeep],
            ),
          ),
          child: member.photoUrl != null
              ? DfNetworkImage(url: member.photoUrl)
              : Center(
                  child: Text(
                    initial,
                    style: DfText.number(26, color: p.onHero),
                  ),
                ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                member.name.toUpperCase(),
                style: DfText.h2(color: p.text),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 3),
              Text(
                subLine,
                style: DfText.meta(color: p.textMuted, size: 12),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 7),
              GestureDetector(
                onTap: lapsed ? () => context.push('/renew') : null,
                child: WorkoutStatusPill(
                  label: statusBadge,
                  foreground: lapsed ? p.danger : p.success,
                  background: (lapsed ? p.danger : p.success).withValues(
                    alpha: 0.14,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        IconSquareButton(
          icon: Icons.photo_camera_outlined,
          semanticLabel: 'Update profile photo',
          borderColor: p.borderStrong,
          onPressed: () => context.push('/profile/edit'),
        ),
      ],
    );
  }
}

class _TrainerContactCard extends StatelessWidget {
  const _TrainerContactCard({
    required this.name,
    required this.role,
    this.phone,
    this.whatsapp,
    this.photoUrl,
    this.specialty,
    this.bio,
  });

  final String name;
  final String role;
  final String? phone;
  final String? whatsapp;
  final String? photoUrl;
  final String? specialty;
  final String? bio;

  @override
  Widget build(BuildContext context) {
    final p = context.df;
    final initial = name.trim().isEmpty ? 'T' : name.trim()[0].toUpperCase();
    final hasPhone = phone?.trim().isNotEmpty ?? false;
    final waSource = (whatsapp?.trim().isNotEmpty ?? false) ? whatsapp! : phone;
    final hasWa = waSource?.trim().isNotEmpty ?? false;
    final subParts = [
      if (specialty?.trim().isNotEmpty ?? false) specialty!.trim(),
      if (bio?.trim().isNotEmpty ?? false) bio!.trim(),
    ];

    return DfCard(
      padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 13),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: p.iconTileBg,
              borderRadius: BorderRadius.circular(13),
            ),
            child: photoUrl != null
                ? DfNetworkImage(url: photoUrl)
                : Center(
                    child: Text(
                      initial,
                      style: DfText.number(18, color: p.iconTileFg),
                    ),
                  ),
          ),
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'YOUR ${role.toUpperCase()}',
                  style: DfText.eyebrow(color: p.textMuted, size: 9.5),
                ),
                const SizedBox(height: 2),
                Text(
                  name.toUpperCase(),
                  style: DfText.h4(color: p.text),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                if (subParts.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    subParts.join(' · '),
                    style: DfText.meta(color: p.textMuted, size: 11.5),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ],
            ),
          ),
          if (hasPhone) ...[
            IconSquareButton(
              icon: Icons.call_outlined,
              semanticLabel: 'Call $name',
              size: 40,
              background: p.yellow.withValues(alpha: 0.14),
              iconColor: p.yellow,
              onPressed: () => launchUrl(Uri.parse('tel:${phone!.trim()}')),
            ),
          ],
          if (hasPhone && hasWa) const SizedBox(width: 8),
          if (hasWa)
            IconSquareButton(
              icon: Icons.chat_bubble_outline_rounded,
              semanticLabel: 'Message $name on WhatsApp',
              size: 40,
              background: p.success.withValues(alpha: 0.14),
              iconColor: p.success,
              onPressed: () {
                final uri = _whatsAppUri(waSource!);
                if (uri != null) {
                  launchUrl(uri, mode: LaunchMode.externalApplication);
                }
              },
            ),
        ],
      ),
    );
  }

  static Uri? _whatsAppUri(String raw) {
    final trimmed = raw.trim();
    if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      return Uri.tryParse(trimmed);
    }
    final digits = trimmed.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.isEmpty) return null;
    final normalized = digits.length == 10 ? '91$digits' : digits;
    return Uri.parse('https://wa.me/$normalized');
  }
}

/// Asks once, then closes the member's account for good via `deleteOwnAccount`
/// and signs out cleanly.
Future<void> deleteAccountFlow(BuildContext context, WidgetRef ref) async {
  final p = context.df;
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Delete your account?'),
      content: const Text(
        'This cannot be undone. Your profile, workout history, plans, '
        'measurements, photos, and class bookings are erased, and any class '
        'place you hold is given to the next person waiting.\n\n'
        'Your gym membership itself is not cancelled; speak to the front desk '
        'about that.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        TextButton(
          key: const Key('confirm-delete-account'),
          style: TextButton.styleFrom(foregroundColor: p.danger),
          onPressed: () => Navigator.of(context).pop(true),
          child: const Text('Delete'),
        ),
      ],
    ),
  );
  if (confirmed != true || !context.mounted) return;

  final navigator = Navigator.of(context, rootNavigator: true);
  final messenger = ScaffoldMessenger.of(context);
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => const PopScope(
      canPop: false,
      child: Center(child: CircularProgressIndicator()),
    ),
  );
  try {
    await ref
        .read(functionsProvider)
        .httpsCallable('deleteOwnAccount')
        .call<Object?>();
  } on FirebaseFunctionsException catch (error) {
    navigator.pop();
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          error.code == 'failed-precondition'
              ? (error.message ?? 'This account cannot be deleted here.')
              : 'Could not delete your account. Check your connection and try again.',
        ),
      ),
    );
    return;
  } on Object {
    navigator.pop();
    messenger.showSnackBar(
      const SnackBar(
        content: Text(
          'Could not delete your account. Check your connection and try again.',
        ),
      ),
    );
    return;
  }
  navigator.pop();
  messenger.showSnackBar(
    const SnackBar(content: Text('Your account has been deleted.')),
  );
  await ref.read(authControllerProvider.notifier).signOut();
}

import 'package:deepfitness/app/v2_theme.dart';
import 'package:deepfitness/core/models/member.dart';
import 'package:deepfitness/core/services/messaging_service.dart';
import 'package:deepfitness/core/widgets/v2/v2_kit.dart';
import 'package:deepfitness/features/auth/application/auth_controller.dart';
import 'package:deepfitness/features/auth/data/member_repository.dart';
import 'package:deepfitness/features/profile/presentation/profile_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// V2 Settings screen (`phase6.png`): live Light/Dark/System appearance switch,
/// kg/lb weight unit toggle, granular notification toggles + FCM topic sync,
/// leaderboard opt-in toggle, support links, Sign out, and Delete Account.
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.df;
    final member = ref.watch(authControllerProvider).value?.member;

    if (member == null) {
      return const DfScreen(
        header: DfTopBar(title: 'SETTINGS'),
        body: Padding(
          padding: EdgeInsets.only(top: 48),
          child: Center(child: CircularProgressIndicator()),
        ),
      );
    }

    final themeIdx = switch (member.themeMode) {
      AppThemeMode.light => 0,
      AppThemeMode.dark => 1,
      AppThemeMode.system => 2,
    };
    final unitIdx = member.preferredUnit == WeightUnit.kg ? 0 : 1;
    final prefs = member.notificationPrefs;

    return DfScreen(
      header: const DfTopBar(
        title: 'SETTINGS',
        subtitle: 'Deep Fitness Mysore · App v2',
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _sectionLabel(p, 'APPEARANCE'),
          SegmentedControl(
            items: const ['LIGHT', 'DARK', 'SYSTEM'],
            selectedIndex: themeIdx,
            inset: true,
            onChanged: (i) {
              final next = switch (i) {
                0 => AppThemeMode.light,
                1 => AppThemeMode.dark,
                _ => AppThemeMode.system,
              };
              ref
                  .read(memberRepositoryProvider)
                  .setThemeMode(uid: member.id, themeMode: next);
            },
          ),
          const SizedBox(height: 18),
          _sectionLabel(p, 'UNITS'),
          SegmentedControl(
            items: const ['KILOGRAMS', 'POUNDS'],
            selectedIndex: unitIdx,
            inset: true,
            onChanged: (i) {
              final next = i == 0 ? WeightUnit.kg : WeightUnit.lb;
              ref
                  .read(memberRepositoryProvider)
                  .setPreferredUnit(uid: member.id, unit: next);
            },
          ),
          const SizedBox(height: 7),
          Text(
            'Changes every weight in plans, logs and personal bests.',
            style: DfText.meta(color: p.textDim, size: 11.5),
          ),
          const SizedBox(height: 18),
          _sectionLabel(p, 'NOTIFICATIONS'),
          DfToggleRow(
            title: 'Class and event reminders',
            subtitle: 'Before a session you booked',
            value: prefs.reminders,
            onChanged: (v) =>
                _savePrefs(ref, member, prefs.copyWith(reminders: v)),
          ),
          const SizedBox(height: 9),
          DfToggleRow(
            title: 'Gym announcements',
            subtitle: 'News from the front desk',
            value: prefs.announcements,
            onChanged: (v) async {
              await _savePrefs(ref, member, prefs.copyWith(announcements: v));
              await ref
                  .read(messagingServiceProvider)
                  .syncAnnouncementsTopic(v);
            },
          ),
          const SizedBox(height: 9),
          DfToggleRow(
            title: 'Leaderboard updates',
            subtitle: 'New personal bests and badges',
            value: prefs.leaderboard,
            onChanged: (v) =>
                _savePrefs(ref, member, prefs.copyWith(leaderboard: v)),
          ),
          const SizedBox(height: 8),
          Text(
            'Booking confirmations always arrive, even with these off.',
            style: DfText.meta(color: p.textDim, size: 11.5),
          ),
          const SizedBox(height: 18),
          _sectionLabel(p, 'PRIVACY'),
          DfToggleRow(
            title: 'Show on club leaderboard',
            subtitle: 'Display your first name and session count',
            value: member.showOnLeaderboard,
            onChanged: (v) => ref
                .read(memberRepositoryProvider)
                .setShowOnLeaderboard(uid: member.id, show: v),
          ),
          const SizedBox(height: 18),
          _sectionLabel(p, 'SUPPORT'),
          DfNavRow(
            icon: Icons.help_outline_rounded,
            label: 'Help and FAQ',
            onTap: () => context.push('/help-faq'),
          ),
          const SizedBox(height: 8),
          DfNavRow(
            icon: Icons.chat_bubble_outline_rounded,
            label: 'Send feedback',
            onTap: () => context.push('/feedback'),
          ),
          const SizedBox(height: 8),
          DfNavRow(
            icon: Icons.info_outline_rounded,
            label: 'Gym information',
            onTap: () => context.push('/gym-info'),
          ),
          const SizedBox(height: 20),
          SecondaryButton(
            label: 'SIGN OUT',
            height: 48,
            tone: SecondaryTone.danger,
            onPressed: () =>
                ref.read(authControllerProvider.notifier).signOut(),
          ),
          const SizedBox(height: 10),
          SecondaryButton(
            label: 'DELETE ACCOUNT',
            height: 46,
            tone: SecondaryTone.danger,
            onPressed: () => deleteAccountFlow(context, ref),
          ),
          const SizedBox(height: 16),
        ],
      ),
    );
  }

  Widget _sectionLabel(DfPalette p, String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 9),
      child: Text(text, style: DfText.eyebrow(color: p.textMuted, size: 10.5)),
    );
  }

  Future<void> _savePrefs(
    WidgetRef ref,
    Member member,
    NotificationPrefs next,
  ) {
    return ref
        .read(memberRepositoryProvider)
        .setNotificationPrefs(uid: member.id, prefs: next);
  }
}

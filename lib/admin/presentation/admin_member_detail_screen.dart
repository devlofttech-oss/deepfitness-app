import 'package:deepfitness/admin/application/admin_controllers.dart';
import 'package:deepfitness/admin/data/admin_repository.dart';
import 'package:deepfitness/admin/domain/plan_assignment.dart';
import 'package:deepfitness/admin/presentation/admin_plans_screen.dart';
import 'package:deepfitness/admin/presentation/admin_shell.dart';
import 'package:deepfitness/admin/presentation/admin_ui.dart';
import 'package:deepfitness/admin/presentation/changed_by.dart';
import 'package:deepfitness/admin/presentation/edit_member_login_dialog.dart';
import 'package:deepfitness/core/models/assigned_plan.dart';
import 'package:deepfitness/core/models/completion_log.dart';
import 'package:deepfitness/core/models/exercise.dart';
import 'package:deepfitness/core/models/member.dart';
import 'package:deepfitness/core/models/workout_plan.dart';
import 'package:deepfitness/core/utils/units.dart';
import 'package:deepfitness/core/widgets/df_network_image.dart';
import 'package:deepfitness/features/auth/application/auth_controller.dart';
import 'package:deepfitness/features/workout_report/domain/report_range.dart';
import 'package:deepfitness/features/workout_report/domain/workout_report.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// The most logs the detail page reads for its report.
const kMemberDetailLogCap = 500;

final _memberProvider = FutureProvider.family<Member?, String>(
  (ref, uid) => ref.watch(adminRepositoryProvider).member(uid),
);

final _memberPlansProvider = FutureProvider.family<List<AssignedPlan>, String>(
  (ref, uid) => ref.watch(adminRepositoryProvider).assignedPlansFor(uid),
);

/// The member's last 30 days, built with the same report maths the
/// member's own Reports screen uses. There is one implementation.
final _memberReportProvider = FutureProvider.family<WorkoutReport, String>((
  ref,
  uid,
) async {
  final range = ReportRange.month();
  final page = await ref
      .watch(adminRepositoryProvider)
      .memberHistory(uid, limit: kMemberDetailLogCap);
  return reportFromHistory(
    range: range,
    logs: page.items,
    capped: page.hasMore,
  );
});

/// The report for [range] from a newest-first history page.
///
/// When the page was capped and its oldest log is still inside the range,
/// earlier days in the range were not read, and the report says so.
WorkoutReport reportFromHistory({
  required ReportRange range,
  required List<CompletionLog> logs,
  required bool capped,
}) {
  final inRange = logs.where((log) {
    final at = log.completedAt;
    return at != null && !at.isBefore(range.start) && at.isBefore(range.end);
  }).toList();
  final oldest = logs.isEmpty ? null : logs.last.completedAt;
  final truncated = capped && oldest != null && !oldest.isBefore(range.start);
  return WorkoutReport.from(
    range: range,
    logs: inRange.reversed.toList(),
    truncated: truncated,
  );
}

/// One member, for staff: details, membership, plans and their last month.
class AdminMemberDetailScreen extends ConsumerWidget {
  const AdminMemberDetailScreen({super.key, required this.uid});

  final String uid;

  Future<void> _editMembership(
    BuildContext context,
    WidgetRef ref,
    Member member,
  ) async {
    final expiry = await showDatePicker(
      context: context,
      initialDate: member.expiryDate ?? DateTime.now(),
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
      helpText: 'Membership runs until',
    );
    if (expiry == null) return;

    final saved = await ref
        .read(adminActionProvider.notifier)
        .run(
          (repository) => repository.setMembership(
            memberId: member.id,
            status: MembershipStatus.active,
            expiryDate: expiry,
          ),
          refresh: [_memberProvider(uid), adminMembersProvider],
        );
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(saved ? 'Membership updated.' : 'Could not update it.'),
      ),
    );
  }

  Future<void> _changeRole(
    BuildContext context,
    WidgetRef ref,
    Member member,
    UserRole role,
  ) async {
    if (role == member.role) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          'Make ${member.name.isEmpty ? 'this member' : member.name} '
          '${role == UserRole.member ? 'a member' : 'a ${role.name}'}?',
        ),
        content: Text(switch (role) {
          UserRole.admin =>
            'An admin can use the whole dashboard, send notices and change '
                'roles, including yours.',
          UserRole.trainer =>
            'A trainer can use the dashboard but cannot send notices or '
                'change roles.',
          UserRole.member =>
            'They lose dashboard access and use the member app only.',
        }),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Change role'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    final saved = await ref
        .read(adminActionProvider.notifier)
        .run(
          (repository) => repository.setRole(uid: member.id, role: role),
          refresh: [_memberProvider(uid)],
        );
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          saved
              ? 'Role changed. It applies the next time they open the app.'
              : 'Could not change the role. Only an admin can.',
        ),
      ),
    );
  }

  Future<void> _editLogin(
    BuildContext context,
    WidgetRef ref,
    Member member,
  ) async {
    final saved = await showEditMemberLoginDialog(
      context,
      uid: member.id,
      name: member.name,
      currentEmail: member.email ?? '',
    );
    if (!saved) return;
    ref.invalidate(_memberProvider(uid));
    ref.invalidate(adminMembersProvider);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final member = ref.watch(_memberProvider(uid));

    return member.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (_, _) => const Center(child: Text('Could not load this member.')),
      data: (data) {
        if (data == null) {
          return const Center(child: Text('That member no longer exists.'));
        }
        final memberName = data.name.isEmpty ? 'Unnamed member' : data.name;
        final session = ref.watch(authControllerProvider).value;
        final canEditLogin =
            session?.role == UserRole.admin &&
            data.role == UserRole.member &&
            session?.member?.id != data.id;
        return ListView(
          padding: const EdgeInsets.only(bottom: 32),
          children: [
            AdminHeader(
              title: memberName,
              subtitle: [
                if ((data.email ?? '').isNotEmpty) data.email!,
                if ((data.phone ?? '').isNotEmpty) data.phone!,
              ].join(' · '),
              action: AdminActionButton(
                label: 'All members',
                icon: Icons.arrow_back,
                compact: false,
                onPressed: () => context.go('/admin/members'),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 28),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final detailsCard = _DetailsCard(
                    member: data,
                    onMembership: () => _editMembership(context, ref, data),
                    onRole: ref.watch(isAdminProvider)
                        ? (role) => _changeRole(context, ref, data, role)
                        : null,
                    onLogin: canEditLogin
                        ? () => _editLogin(context, ref, data)
                        : null,
                  );
                  final activityCards = Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      AdminSurfaceCard(child: _Plans(uid: uid)),
                      const SizedBox(height: 20),
                      AdminSurfaceCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Last 30 days',
                              style: Theme.of(context).textTheme.titleLarge,
                            ),
                            const SizedBox(height: 12),
                            _Report(uid: uid),
                          ],
                        ),
                      ),
                    ],
                  );

                  if (constraints.maxWidth >= 980) {
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(width: 380, child: detailsCard),
                        const SizedBox(width: 24),
                        Expanded(child: activityCards),
                      ],
                    );
                  }

                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      detailsCard,
                      const SizedBox(height: 20),
                      activityCards,
                    ],
                  );
                },
              ),
            ),
          ],
        );
      },
    );
  }
}

String _date(DateTime? value) =>
    value == null ? 'not set' : '${value.day}/${value.month}/${value.year}';

class _DetailsCard extends StatelessWidget {
  const _DetailsCard({
    required this.member,
    required this.onMembership,
    this.onRole,
    this.onLogin,
  });

  final Member member;
  final VoidCallback onMembership;

  /// Null hides the role picker: only an admin may change a role.
  final ValueChanged<UserRole>? onRole;

  /// Null hides login editing: admins only, and only for a member account
  /// that is not the signed-in admin.
  final VoidCallback? onLogin;

  @override
  Widget build(BuildContext context) {
    final palette = AdminPalette.of(context);
    final name = member.name.isEmpty ? 'Unnamed member' : member.name;
    final bmi = member.bmi;
    final rows = <(String, String)>[
      ('Email', member.email ?? '—'),
      ('Phone', member.phone ?? '—'),
      (
        'Goal',
        member.goal.trim().isEmpty ? '—' : MemberGoal.labelFor(member.goal),
      ),
      ('Height', member.heightCm > 0 ? '${member.heightCm.round()} cm' : '—'),
      (
        'Weight',
        member.currentWeight > 0
            ? formatWeight(member.currentWeight, member.preferredUnit)
            : '—',
      ),
      ('BMI', bmi == null ? '—' : bmi.toStringAsFixed(1)),
      ('Runs until', _date(member.expiryDate)),
      ('Joined', _date(member.joinedAt)),
    ];

    return AdminSurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 26,
                backgroundColor: palette.hover,
                backgroundImage: member.photoUrl == null
                    ? null
                    : dfAvatarImageProvider(member.photoUrl!),
                child: member.photoUrl == null
                    ? Text(
                        name[0].toUpperCase(),
                        style: Theme.of(context).textTheme.titleLarge,
                      )
                    : null,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(name, style: Theme.of(context).textTheme.titleMedium),
                    const SizedBox(height: 6),
                    AdminStatusBadge(
                      label: member.isLapsed ? 'Lapsed' : 'Active',
                      foreground: member.isLapsed
                          ? palette.dangerFg
                          : palette.successFg,
                      background: member.isLapsed
                          ? palette.dangerBg
                          : palette.successBg,
                      showDot: true,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Container(height: 1, color: palette.border),
          const SizedBox(height: 14),
          for (final (label, value) in rows)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                children: [
                  SizedBox(
                    width: 112,
                    child: Text(
                      label,
                      style: Theme.of(context).textTheme.bodySmall
                          ?.copyWith(color: palette.muted),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      value,
                      style: Theme.of(context).textTheme.bodyMedium
                          ?.copyWith(color: palette.text),
                    ),
                  ),
                ],
              ),
            ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(
              children: [
                SizedBox(
                  width: 112,
                  child: Text(
                    'Role',
                    style: Theme.of(context).textTheme.bodySmall
                        ?.copyWith(color: palette.muted),
                  ),
                ),
                if (onRole == null)
                  Text(member.role.name)
                else
                  DropdownButton<UserRole>(
                    value: member.role,
                    items: [
                      for (final role in UserRole.values)
                        DropdownMenuItem(value: role, child: Text(role.name)),
                    ],
                    onChanged: (role) {
                      if (role != null) onRole!(role);
                    },
                  ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          ChangedByLine(base: member.base),
          const SizedBox(height: 18),
          FilledButton.icon(
            onPressed: onMembership,
            icon: const Icon(Icons.event_repeat_outlined, size: 18),
            label: const Text('Update membership'),
          ),
          if (onLogin != null) ...[
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: onLogin,
              icon: const Icon(Icons.key_outlined, size: 18),
              label: const Text('Edit login'),
            ),
          ],
        ],
      ),
    );
  }
}

class _Plans extends ConsumerWidget {
  const _Plans({required this.uid});

  final String uid;

  void _snack(BuildContext context, String message) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  /// The library the snapshot is built from. Null when it is not ready,
  /// after telling the admin why.
  List<Exercise>? _library(BuildContext context, WidgetRef ref) {
    final state = ref.read(adminExercisesProvider);
    final library = state.value;
    if (library != null && library.isNotEmpty) return library;
    _snack(
      context,
      state.isLoading
          ? 'Exercise library is still loading.'
          : 'The exercise library is empty, so this plan cannot be saved.',
    );
    return null;
  }

  Future<void> _assign(BuildContext context, WidgetRef ref) async {
    final state = ref.read(adminPlansProvider);
    if (state.isLoading && (state.value ?? const <WorkoutPlan>[]).isEmpty) {
      _snack(context, 'Workout plans are still loading.');
      return;
    }
    final picked = await showDialog<WorkoutPlan>(
      context: context,
      builder: (context) => const _PickPlanDialog(),
    );
    if (picked == null || !context.mounted) return;
    final library = _library(context, ref);
    if (library == null) return;

    final saved = await ref
        .read(adminActionProvider.notifier)
        .run(
          (repository) => repository.assignPlan(
            plan: picked,
            library: library,
            memberIds: [uid],
            authorId: ref.read(adminAuthorIdProvider),
          ),
          refresh: [_memberPlansProvider(uid)],
        );
    if (!context.mounted) return;
    _snack(
      context,
      saved
          ? 'Assigned. The member sees it on their home screen.'
          : 'Could not assign that plan.',
    );
  }

  Future<void> _edit(
    BuildContext context,
    WidgetRef ref,
    AssignedPlan plan,
  ) async {
    final library = _library(context, ref);
    if (library == null) return;
    final draft = await showDialog<WorkoutPlan>(
      context: context,
      builder: (context) => PlanBuilderDialog(
        existing: templateFromAssignment(plan),
        library: library,
        dialogTitle: "Edit this member's plan",
      ),
    );
    if (draft == null || !context.mounted) return;

    final saved = await ref
        .read(adminActionProvider.notifier)
        .run(
          (repository) => repository.updateAssignedPlan(
            current: plan,
            edited: draft,
            library: library,
          ),
          refresh: [_memberPlansProvider(uid)],
        );
    if (!context.mounted) return;
    _snack(
      context,
      saved
          ? 'Plan updated. Their place in it is kept.'
          : 'Could not update that plan.',
    );
  }

  Future<void> _updateFromTemplate(
    BuildContext context,
    WidgetRef ref,
    AssignedPlan plan,
  ) async {
    final state = ref.read(adminPlansProvider);
    final templates = state.value ?? const <WorkoutPlan>[];
    if (state.isLoading && templates.isEmpty) {
      _snack(context, 'Workout plans are still loading.');
      return;
    }
    final match = templates
        .where((item) => item.id == plan.planId && plan.planId.isNotEmpty)
        .firstOrNull;
    if (match == null) {
      final more = ref.read(adminPlansProvider.notifier).hasMore;
      _snack(
        context,
        more
            ? 'That template is not in the plans loaded so far. Open Plans and load the rest, or use Edit.'
            : "That template is gone. Use Edit to change this member's copy.",
      );
      return;
    }
    final library = _library(context, ref);
    if (library == null || !context.mounted) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Update from template?'),
        content: Text(
          'Replace "${plan.title}" with the latest "${match.title}"? '
          'This member starts again at the first exercise.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Update'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;

    final saved = await ref
        .read(adminActionProvider.notifier)
        .run(
          (repository) => repository.updateAssignedPlan(
            current: plan,
            edited: match,
            library: library,
            resetProgress: true,
          ),
          refresh: [_memberPlansProvider(uid)],
        );
    if (!context.mounted) return;
    _snack(
      context,
      saved
          ? 'Updated from the template. They start at the first exercise.'
          : 'Could not update that plan.',
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final plans = ref.watch(_memberPlansProvider(uid));
    // Loaded here so assign and edit have the library and templates ready.
    ref.watch(adminExercisesProvider);
    ref.watch(adminPlansProvider);
    final palette = AdminPalette.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Assigned plans',
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ),
            AdminActionButton(
              label: 'Assign plan',
              icon: Icons.playlist_add_outlined,
              tone: AdminButtonTone.accent,
              onPressed: () => _assign(context, ref),
            ),
          ],
        ),
        const SizedBox(height: 12),
        plans.when(
          loading: () => const LinearProgressIndicator(),
          error: (_, _) => const Text('Could not load the plans.'),
          data: (list) => list.isEmpty
              ? Text(
                  'No plans assigned.',
                  style: Theme.of(context).textTheme.bodyMedium
                      ?.copyWith(color: palette.muted),
                )
              : Column(
                  children: [
                    for (var i = 0; i < list.length; i++) ...[
                      if (i > 0) Container(height: 1, color: palette.border),
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              list[i].title,
                              style: Theme.of(context).textTheme.bodyMedium
                                  ?.copyWith(fontWeight: FontWeight.w600),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '${list[i].status.name} · exercise '
                              '${(list[i].currentIndex + 1).clamp(1, list[i].exercises.length.clamp(1, 1 << 31))}'
                              ' of ${list[i].exercises.length}',
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(color: palette.muted),
                            ),
                            const SizedBox(height: 6),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                AdminActionButton(
                                  label: 'Edit',
                                  icon: Icons.edit_outlined,
                                  onPressed: () => _edit(context, ref, list[i]),
                                ),
                                AdminActionButton(
                                  label: 'Update from template',
                                  icon: Icons.update,
                                  onPressed: () => _updateFromTemplate(
                                    context,
                                    ref,
                                    list[i],
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
        ),
      ],
    );
  }
}

/// Picks one workout template to assign to the member already on screen.
class _PickPlanDialog extends ConsumerWidget {
  const _PickPlanDialog();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final plans = ref.watch(adminPlansProvider);

    return AlertDialog(
      title: const Text('Assign a plan'),
      content: SizedBox(
        width: 420,
        height: 420,
        child: plans.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (_, _) => const Text('Could not load plans.'),
          data: (list) => list.isEmpty
              ? const Text('No plans yet. Create one under Plans first.')
              : ListView.builder(
                  itemCount: list.length + 1,
                  itemBuilder: (context, index) {
                    if (index == list.length) {
                      return LoadMoreRow(
                        hasMore: ref.read(adminPlansProvider.notifier).hasMore,
                        onTap: () =>
                            ref.read(adminPlansProvider.notifier).loadMore(),
                      );
                    }
                    final plan = list[index];
                    return ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(plan.title),
                      subtitle: Text('${plan.exerciseRefs.length} exercises'),
                      onTap: () => Navigator.of(context).pop(plan),
                    );
                  },
                ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
      ],
    );
  }
}

class _Report extends ConsumerWidget {
  const _Report({required this.uid});

  final String uid;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final report = ref.watch(_memberReportProvider(uid));
    final palette = AdminPalette.of(context);

    return report.when(
      loading: () => const LinearProgressIndicator(),
      error: (_, _) => const Text('Could not build the report.'),
      data: (r) {
        final figures = <(String, String)>[
          ('Completed', '${r.completed}'),
          ('Skipped', '${r.skipped}'),
          ('Completion rate', '${(r.completionRate * 100).round()}%'),
          ('Active days', '${r.activeDays}'),
          ('Consistency', '${(r.consistency * 100).round()}%'),
          ('Current streak', '${r.currentStreak} days'),
          ('Longest streak', '${r.longestStreak} days'),
          ('Volume', '${r.volume}${r.missingRepCounts ? '*' : ''}'),
        ];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (r.totalLogged == 0)
              Text(
                'Nothing logged in the last 30 days.',
                style: Theme.of(context).textTheme.bodyMedium
                    ?.copyWith(color: palette.muted),
              )
            else ...[
              Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  for (final (label, value) in figures)
                    Container(
                      width: 168,
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: palette.hover,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: palette.border),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            label,
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: palette.muted),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            value,
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                        ],
                      ),
                    ),
                ],
              ),
              if (r.perPlan.isNotEmpty) ...[
                const SizedBox(height: 16),
                for (final plan in r.perPlan)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Text(
                      '${plan.title}: ${plan.completed} done, '
                      '${plan.skipped} skipped '
                      '(${(plan.rate * 100).round()}%)',
                    ),
                  ),
              ],
              if (r.missingRepCounts) ...[
                const SizedBox(height: 8),
                Text(
                  '* Some logs have no rep count and add nothing to volume.',
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: palette.muted),
                ),
              ],
              if (r.truncated) ...[
                const SizedBox(height: 8),
                Text(
                  'Only the newest $kMemberDetailLogCap logs were read, so '
                  'the earliest days are missing.',
                  style: TextStyle(color: palette.accentText),
                ),
              ],
            ],
          ],
        );
      },
    );
  }
}

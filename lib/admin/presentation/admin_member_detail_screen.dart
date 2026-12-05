import 'package:deepfitness/admin/application/admin_controllers.dart';
import 'package:deepfitness/admin/data/admin_repository.dart';
import 'package:deepfitness/admin/presentation/admin_shell.dart';
import 'package:deepfitness/app/colors.dart';
import 'package:deepfitness/core/models/assigned_plan.dart';
import 'package:deepfitness/core/models/completion_log.dart';
import 'package:deepfitness/core/models/member.dart';
import 'package:deepfitness/features/workout_report/domain/report_range.dart';
import 'package:deepfitness/features/workout_report/domain/workout_report.dart';
import 'package:deepfitness/admin/presentation/changed_by.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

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
        return ListView(
          padding: const EdgeInsets.only(bottom: 32),
          children: [
            AdminHeader(
              title: data.name.isEmpty ? 'Unnamed member' : data.name,
              action: TextButton.icon(
                onPressed: () => context.go('/admin/members'),
                icon: const Icon(Icons.arrow_back),
                label: const Text('All members'),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 32),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _Details(
                    member: data,
                    onMembership: () => _editMembership(context, ref, data),
                    onRole: ref.watch(isAdminProvider)
                        ? (role) => _changeRole(context, ref, data, role)
                        : null,
                  ),
                  const SizedBox(height: 32),
                  Text(
                    'Assigned plans',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 8),
                  _Plans(uid: uid),
                  const SizedBox(height: 32),
                  Text(
                    'Last 30 days',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 8),
                  _Report(uid: uid),
                ],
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

class _Details extends StatelessWidget {
  const _Details({
    required this.member,
    required this.onMembership,
    this.onRole,
  });

  final Member member;
  final VoidCallback onMembership;

  /// Null hides the role picker: only an admin may change a role.
  final ValueChanged<UserRole>? onRole;

  @override
  Widget build(BuildContext context) {
    final rows = <(String, String)>[
      ('Email', member.email ?? '—'),
      ('Phone', member.phone ?? '—'),
      ('Membership', member.isLapsed ? 'Lapsed' : member.membershipStatus.name),
      ('Runs until', _date(member.expiryDate)),
      ('Joined', _date(member.joinedAt)),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final (label, value) in rows)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              children: [
                SizedBox(
                  width: 140,
                  child: Text(
                    label,
                    style: TextStyle(color: AppColors.onSurfaceVariant),
                  ),
                ),
                Expanded(
                  child: Text(
                    value,
                    style: TextStyle(
                      color: label == 'Membership' && member.isLapsed
                          ? AppColors.error
                          : null,
                    ),
                  ),
                ),
              ],
            ),
          ),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(
            children: [
              SizedBox(
                width: 140,
                child: Text(
                  'Role',
                  style: TextStyle(color: AppColors.onSurfaceVariant),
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
        ChangedByLine(base: member.base),
        const SizedBox(height: 12),
        OutlinedButton(
          onPressed: onMembership,
          child: const Text('Change membership'),
        ),
      ],
    );
  }
}

class _Plans extends ConsumerWidget {
  const _Plans({required this.uid});

  final String uid;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final plans = ref.watch(_memberPlansProvider(uid));

    return plans.when(
      loading: () => const LinearProgressIndicator(),
      error: (_, _) => const Text('Could not load the plans.'),
      data: (list) => list.isEmpty
          ? Text(
              'No plans assigned.',
              style: TextStyle(color: AppColors.onSurfaceVariant),
            )
          : Column(
              children: [
                for (final plan in list)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(plan.title),
                    subtitle: Text(
                      '${plan.status.name} · exercise '
                      '${(plan.currentIndex + 1).clamp(1, plan.exercises.length.clamp(1, 1 << 31))}'
                      ' of ${plan.exercises.length}',
                    ),
                  ),
              ],
            ),
    );
  }
}

class _Report extends ConsumerWidget {
  const _Report({required this.uid});

  final String uid;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final report = ref.watch(_memberReportProvider(uid));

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
                style: TextStyle(color: AppColors.onSurfaceVariant),
              )
            else ...[
              Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  for (final (label, value) in figures)
                    Container(
                      width: 160,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppColors.surfaceContainerLow,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            label,
                            style: TextStyle(
                              color: AppColors.onSurfaceVariant,
                              fontSize: 12,
                            ),
                          ),
                          const SizedBox(height: 4),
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
                  Text(
                    '${plan.title}: ${plan.completed} done, '
                    '${plan.skipped} skipped '
                    '(${(plan.rate * 100).round()}%)',
                  ),
              ],
              if (r.missingRepCounts) ...[
                const SizedBox(height: 8),
                Text(
                  '* Some logs have no rep count and add nothing to volume.',
                  style: TextStyle(
                    color: AppColors.onSurfaceVariant,
                    fontSize: 12,
                  ),
                ),
              ],
              if (r.truncated) ...[
                const SizedBox(height: 8),
                Text(
                  'Only the newest $kMemberDetailLogCap logs were read, so '
                  'the earliest days are missing.',
                  style: TextStyle(color: AppColors.primaryContainer),
                ),
              ],
            ],
          ],
        );
      },
    );
  }
}

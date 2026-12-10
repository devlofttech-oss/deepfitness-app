import 'package:deepfitness/admin/application/admin_controllers.dart';
import 'package:deepfitness/admin/data/admin_repository.dart';
import 'package:deepfitness/admin/presentation/admin_shell.dart';
import 'package:deepfitness/admin/presentation/admin_ui.dart';
import 'package:deepfitness/admin/presentation/deleted_items_dialog.dart';
import 'package:deepfitness/admin/presentation/group_class_dialog.dart';
import 'package:deepfitness/core/models/class_session.dart';
import 'package:deepfitness/core/models/group_class.dart';
import 'package:deepfitness/core/repositories/base_repository.dart';
import 'package:deepfitness/core/repositories/repository_failure.dart';
import 'package:deepfitness/features/group_classes/presentation/classes_controller.dart';
import 'package:deepfitness/core/utils/ist_time.dart';
import 'package:deepfitness/admin/presentation/changed_by.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Bookings on one session, for the admin view.
final sessionBookingsProvider =
    FutureProvider.family<List<Map<String, dynamic>>, String>(
      (ref, sessionId) async =>
          (await ref.watch(adminRepositoryProvider).sessionBookings(sessionId))
              .items,
    );

/// Classes, their sessions, and who is booked on each.
class AdminClassesScreen extends ConsumerStatefulWidget {
  const AdminClassesScreen({super.key});

  @override
  ConsumerState<AdminClassesScreen> createState() => _AdminClassesScreenState();
}

class _AdminClassesScreenState extends ConsumerState<AdminClassesScreen> {
  String? _selectedClassId;

  Future<void> _editClass({GroupClass? existing}) async {
    final draft = await showDialog<GroupClass>(
      context: context,
      builder: (context) => GroupClassDialog(
        existing: existing,
        knownCategories: {
          for (final c
              in ref.read(classesProvider).value ?? const <GroupClass>[])
            if (c.category.trim().isNotEmpty) c.category.trim(),
        }.toList()..sort(),
      ),
    );
    if (draft == null) return;

    final saved = await ref
        .read(adminActionProvider.notifier)
        .run(
          (repository) => repository.saveGroupClass(
            groupClass: draft,
            authorId: ref.read(adminAuthorIdProvider),
          ),
          refresh: [classesProvider],
        );

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(saved ? 'Saved.' : 'Could not save that.')),
    );
  }

  Future<void> _addSession(GroupClass groupClass) async {
    final draft =
        await showDialog<
          ({
            DateTime startsAt,
            String instructor,
            int capacity,
            int reminderMinutes,
          })
        >(context: context, builder: (context) => const _SessionDialog());
    if (draft == null) return;

    final saved = await ref
        .read(adminActionProvider.notifier)
        .run(
          (repository) => repository.saveClassSession(
            classId: groupClass.id,
            instructor: draft.instructor,
            startsAt: draft.startsAt,
            capacity: draft.capacity,
            reminderMinutesBefore: draft.reminderMinutes,
            authorId: ref.read(adminAuthorIdProvider),
          ),
        );

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(saved ? 'Session added.' : 'Could not add that session.'),
      ),
    );
  }

  Future<void> _deleteClass(GroupClass groupClass) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Delete ${groupClass.title}?'),
        content: const Text(
          'It leaves the class library. Sessions already scheduled are not '
          'cancelled; cancel those first if they should not run. Find the '
          'class under Deleted to restore it.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    final ok = await ref
        .read(adminActionProvider.notifier)
        .run(
          (repository) =>
              repository.softDelete(Collections.groupClasses, groupClass.id),
          refresh: [classesProvider],
        );
    if (ok && mounted && _selectedClassId == groupClass.id) {
      setState(() => _selectedClassId = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final classes = ref.watch(classesProvider);

    final palette = AdminPalette.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AdminHeader(
          title: 'Group classes',
          subtitle:
              'Add a class, its video, and the sessions members book.',
          action: Wrap(
            spacing: 10,
            runSpacing: 8,
            children: [
              DeletedButton(
                onPressed: () => showDeletedItems(
                  context,
                  collection: Collections.groupClasses,
                  title: 'classes',
                  refresh: [classesProvider],
                ),
              ),
              FilledButton.icon(
                onPressed: () => _editClass(),
                icon: const Icon(Icons.add, size: 18),
                label: const Text('New class'),
              ),
            ],
          ),
        ),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(28, 0, 28, 24),
            child: classes.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (error, _) => Center(child: Text('$error')),
              data: (list) => list.isEmpty
                  ? const AdminSurfaceCard(
                      child: Center(child: Text('No classes yet.')),
                    )
                  : Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SizedBox(
                          width: 320,
                          child: AdminSurfaceCard(
                            padding: EdgeInsets.zero,
                            child: ListView.separated(
                              itemCount: list.length,
                              separatorBuilder: (_, _) =>
                                  Container(height: 1, color: palette.border),
                              itemBuilder: (context, index) {
                                final groupClass = list[index];
                                final selected =
                                    _selectedClassId == groupClass.id;
                                return ListTile(
                                  selected: selected,
                                  selectedTileColor: palette.accentSoftBg,
                                  title: Text(groupClass.title),
                                  subtitle: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        '${groupClass.durationMins} min · '
                                        '${groupClass.videoProvider.label}',
                                      ),
                                      ChangedByLine(base: groupClass.base),
                                    ],
                                  ),
                                  onTap: () => setState(
                                    () => _selectedClassId = groupClass.id,
                                  ),
                                  trailing: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      IconButton(
                                        tooltip: 'Edit',
                                        icon: const Icon(Icons.edit_outlined),
                                        onPressed: () =>
                                            _editClass(existing: groupClass),
                                      ),
                                      IconButton(
                                        tooltip: 'Delete',
                                        icon: const Icon(Icons.delete_outline),
                                        onPressed: () =>
                                            _deleteClass(groupClass),
                                      ),
                                    ],
                                  ),
                                );
                              },
                            ),
                          ),
                        ),
                        const SizedBox(width: 20),
                        Expanded(
                          child: AdminSurfaceCard(
                            padding: EdgeInsets.zero,
                            child: _selectedClassId == null
                                ? Center(
                                    child: Text(
                                      'Pick a class to see its sessions.',
                                      style: TextStyle(color: palette.muted),
                                    ),
                                  )
                                : _SessionsPanel(
                                    groupClass: list.firstWhere(
                                      (item) => item.id == _selectedClassId,
                                      orElse: () => list.first,
                                    ),
                                    onAddSession: _addSession,
                                  ),
                          ),
                        ),
                      ],
                    ),
            ),
          ),
        ),
      ],
    );
  }
}

class _SessionsPanel extends ConsumerWidget {
  const _SessionsPanel({required this.groupClass, required this.onAddSession});

  final GroupClass groupClass;
  final ValueChanged<GroupClass> onAddSession;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sessions = ref.watch(classSessionsProvider(groupClass.id));

    final palette = AdminPalette.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  groupClass.title,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              FilledButton.icon(
                onPressed: () => onAddSession(groupClass),
                icon: const Icon(Icons.add, size: 18),
                label: const Text('New session'),
              ),
            ],
          ),
        ),
        Container(height: 1, color: palette.border),
        Expanded(
          child: sessions.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (_, _) => const Center(child: Text('Could not load these.')),
            data: (list) => list.isEmpty
                ? const Center(child: Text('Nothing scheduled.'))
                : ListView(
                    padding: const EdgeInsets.fromLTRB(16, 0, 32, 16),
                    children: [
                      for (final session in list)
                        _SessionTile(session: session),
                    ],
                  ),
          ),
        ),
      ],
    );
  }
}

class _SessionTile extends ConsumerWidget {
  const _SessionTile({required this.session});

  final ClassSession session;

  Future<bool> _confirm(BuildContext context, String title, String body) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Keep'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Yes'),
          ),
        ],
      ),
    );
    return ok ?? false;
  }

  void _report(BuildContext context, WidgetRef ref, bool ok, String done) {
    final error = ref.read(adminActionProvider).error;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          ok
              ? done
              : error is RepositoryFailure
              ? error.message
              : 'That did not work. Try again.',
        ),
      ),
    );
  }

  Future<void> _cancelSession(BuildContext context, WidgetRef ref) async {
    final confirmed = await _confirm(
      context,
      'Cancel this session?',
      'Everyone booked or waiting is taken off and told. Nobody is '
          'moved up, and the session cannot be booked again.',
    );
    if (!confirmed || !context.mounted) return;

    final ok = await ref
        .read(adminActionProvider.notifier)
        .run(
          (repository) => repository.cancelSession(session.id),
          refresh: [sessionBookingsProvider(session.id)],
        );
    if (!context.mounted) return;
    _report(context, ref, ok, 'Session cancelled.');
  }

  Future<void> _removeMember(
    BuildContext context,
    WidgetRef ref,
    String memberId,
  ) async {
    final confirmed = await _confirm(
      context,
      'Remove this member?',
      'Their place goes to the first person on the waitlist, if anyone '
          'is waiting.',
    );
    if (!confirmed || !context.mounted) return;

    final ok = await ref
        .read(adminActionProvider.notifier)
        .run(
          (repository) => repository.removeMemberFromSession(
            sessionId: session.id,
            memberId: memberId,
          ),
          refresh: [sessionBookingsProvider(session.id)],
        );
    if (!context.mounted) return;
    _report(context, ref, ok, 'Member removed.');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final starts = session.startsAt;
    final bookings = ref.watch(sessionBookingsProvider(session.id));

    final palette = AdminPalette.of(context);
    return ExpansionTile(
      trailing: AdminActionButton(
        label: 'Cancel session',
        icon: Icons.cancel_outlined,
        tone: AdminButtonTone.danger,
        onPressed: () => _cancelSession(context, ref),
      ),
      title: Text(starts == null ? 'Time to be confirmed' : formatIst(starts)),
      subtitle: Text(
        '${session.bookedCount}/${session.capacity} booked'
        '${session.waitlistCount > 0 ? ' · ${session.waitlistCount} waiting' : ''}'
        '${session.instructor.isEmpty ? '' : ' · ${session.instructor}'}',
        style: TextStyle(color: session.isFull ? palette.accentText : null),
      ),
      children: [
        bookings.when(
          loading: () => const LinearProgressIndicator(),
          error: (_, _) => const Text('Could not load the bookings.'),
          data: (list) => list.isEmpty
              ? const Padding(
                  padding: EdgeInsets.all(16),
                  child: Text('Nobody booked yet.'),
                )
              : Column(
                  children: [
                    for (final booking in list)
                      ListTile(
                        dense: true,
                        leading: Icon(
                          booking['status'] == 'waitlisted'
                              ? Icons.hourglass_empty
                              : Icons.check_circle_outline,
                          size: 18,
                        ),
                        title: Text('${booking['memberId']}'),
                        subtitle: Text(
                          booking['status'] == 'waitlisted'
                              ? 'Waitlisted, number ${booking['position']}'
                              : 'Booked',
                        ),
                        trailing: IconButton(
                          tooltip: 'Remove from this session',
                          icon: const Icon(Icons.person_remove_outlined),
                          onPressed: () => _removeMember(
                            context,
                            ref,
                            '${booking['memberId']}',
                          ),
                        ),
                      ),
                  ],
                ),
        ),
      ],
    );
  }
}

class _SessionDialog extends StatefulWidget {
  const _SessionDialog();

  @override
  State<_SessionDialog> createState() => _SessionDialogState();
}

class _SessionDialogState extends State<_SessionDialog> {
  final _instructor = TextEditingController();
  final _capacity = TextEditingController(text: '12');
  int _reminderMinutes = kDefaultClassReminderMinutes;

  static const _reminderChoices = <int, String>{
    15: '15 minutes before',
    30: '30 minutes before',
    60: '1 hour before',
    120: '2 hours before',
    360: '6 hours before',
    720: '12 hours before',
    1440: '1 day before',
  };
  DateTime? _startsAt;

  @override
  void dispose() {
    _instructor.dispose();
    _capacity.dispose();
    super.dispose();
  }

  Future<void> _pickDateTime() async {
    // Dates and times here are the gym's clock, India time, so a staff
    // browser in another zone still schedules the class it means.
    final today = istToday();
    final date = await showDatePicker(
      context: context,
      initialDate: today,
      firstDate: today,
      lastDate: DateTime(2100),
    );
    if (date == null || !mounted) return;

    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.now(),
    );
    if (!mounted) return;

    setState(() {
      _startsAt = fromIstWallClock(
        date.year,
        date.month,
        date.day,
        time?.hour ?? 0,
        time?.minute ?? 0,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final starts = _startsAt;

    return AlertDialog(
      title: const Text('New session'),
      content: SizedBox(
        width: 380,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _instructor,
              decoration: const InputDecoration(labelText: 'Instructor'),
            ),
            TextField(
              controller: _capacity,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Capacity'),
            ),
            const SizedBox(height: 12),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(
                starts == null
                    ? 'No time set'
                    : '${formatIst(starts)} (India time)',
              ),
              trailing: TextButton(
                onPressed: _pickDateTime,
                child: const Text('Pick time'),
              ),
            ),
            DropdownButtonFormField<int>(
              initialValue: _reminderMinutes,
              decoration: const InputDecoration(
                labelText: 'Remind booked members',
              ),
              items: [
                for (final entry in _reminderChoices.entries)
                  DropdownMenuItem(value: entry.key, child: Text(entry.value)),
              ],
              onChanged: (value) =>
                  setState(() => _reminderMinutes = value ?? _reminderMinutes),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
            final capacity = int.tryParse(_capacity.text) ?? 0;
            // A session with no capacity would waitlist everyone who
            // tapped Book, so it is refused here rather than confusing
            // members later.
            if (_startsAt == null || capacity <= 0) return;
            Navigator.of(context).pop((
              startsAt: _startsAt!,
              instructor: _instructor.text.trim(),
              capacity: capacity,
              reminderMinutes: _reminderMinutes,
            ));
          },
          child: const Text('Add'),
        ),
      ],
    );
  }
}

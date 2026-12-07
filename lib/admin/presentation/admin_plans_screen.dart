import 'package:deepfitness/admin/application/admin_controllers.dart';
import 'package:deepfitness/admin/application/exercise_search.dart';
import 'package:deepfitness/admin/domain/plan_assignment.dart';
import 'package:deepfitness/admin/presentation/admin_shell.dart';
import 'package:deepfitness/admin/presentation/admin_ui.dart';
import 'package:deepfitness/admin/presentation/deleted_items_dialog.dart';
import 'package:deepfitness/core/models/base_fields.dart';
import 'package:deepfitness/core/models/exercise.dart';
import 'package:deepfitness/core/models/workout_plan.dart';
import 'package:deepfitness/core/repositories/base_repository.dart';
import 'package:deepfitness/admin/presentation/changed_by.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Plan templates, and assigning one to a member.
class AdminPlansScreen extends ConsumerWidget {
  const AdminPlansScreen({super.key});

  Future<void> _build(
    BuildContext context,
    WidgetRef ref, {
    WorkoutPlan? existing,
  }) async {
    final library = ref.read(adminExercisesProvider).value ?? const [];
    final draft = await showDialog<WorkoutPlan>(
      context: context,
      builder: (context) =>
          _PlanBuilderDialog(existing: existing, library: library),
    );
    if (draft == null) return;

    await ref
        .read(adminActionProvider.notifier)
        .run(
          (repository) => repository.savePlan(
            draft,
            authorId: ref.read(adminAuthorIdProvider),
          ),
          refresh: [adminPlansProvider],
        );
  }

  Future<void> _assign(
    BuildContext context,
    WidgetRef ref,
    WorkoutPlan plan,
  ) async {
    final memberIds = await showDialog<List<String>>(
      context: context,
      builder: (context) => const _PickMembersDialog(),
    );
    if (memberIds == null || memberIds.isEmpty) return;

    final assigned = await ref
        .read(adminActionProvider.notifier)
        .run(
          (repository) => repository.assignPlan(
            plan: plan,
            library: ref.read(adminExercisesProvider).value ?? const [],
            memberIds: memberIds,
            authorId: ref.read(adminAuthorIdProvider),
          ),
        );

    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          assigned
              ? (memberIds.length == 1
                    ? 'Assigned. The member sees it on their home screen.'
                    : 'Assigned to ${memberIds.length} members.')
              : 'Could not assign that plan.',
        ),
      ),
    );
  }

  Future<void> _duplicate(
    BuildContext context,
    WidgetRef ref,
    WorkoutPlan plan,
  ) async {
    final ok = await ref
        .read(adminActionProvider.notifier)
        .run(
          (repository) => repository.duplicatePlan(
            plan.id,
            authorId: ref.read(adminAuthorIdProvider),
          ),
          refresh: [adminPlansProvider],
        );
    if (!context.mounted) return;
    final message = ok
        ? 'Copied as "Copy of ${plan.title}".'
        : 'Could not copy that plan.';
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _delete(
    BuildContext context,
    WidgetRef ref,
    WorkoutPlan plan,
  ) async {
    final ok = await ref
        .read(adminActionProvider.notifier)
        .run(
          (repository) => repository.deletePlan(plan.id),
          refresh: [adminPlansProvider],
        );
    if (!context.mounted) return;
    final message = ok
        ? '"${plan.title}" deleted. Find it under Deleted to restore it.'
        : 'Could not delete that plan.';
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final plans = ref.watch(adminPlansProvider);
    // Loaded here so the builder dialog has the library to hand.
    ref.watch(adminExercisesProvider);
    ref.watch(adminMembersProvider);

    final palette = AdminPalette.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AdminHeader(
          title: 'Workout plans',
          subtitle: 'Create reusable workout templates and assign them to members.',
          action: Wrap(
            spacing: 10,
            runSpacing: 8,
            children: [
              DeletedButton(
                onPressed: () => showDeletedItems(
                  context,
                  collection: Collections.workoutPlans,
                  title: 'plans',
                  refresh: [adminPlansProvider],
                ),
              ),
              FilledButton.icon(
                onPressed: () => _build(context, ref),
                icon: const Icon(Icons.add, size: 18),
                label: const Text('New plan'),
              ),
            ],
          ),
        ),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(28, 0, 28, 24),
            child: AdminSurfaceCard(
              padding: EdgeInsets.zero,
              child: plans.when(
                loading: () =>
                    const Center(child: CircularProgressIndicator()),
                error: (error, _) => Center(child: Text('$error')),
                data: (list) => list.isEmpty
                    ? const Center(child: Text('No plans yet.'))
                    : ListView.separated(
                        itemCount: list.length + 1,
                        separatorBuilder: (_, _) => Container(
                          height: 1,
                          color: palette.border,
                        ),
                        itemBuilder: (context, index) {
                          if (index == list.length) {
                            return LoadMoreRow(
                              hasMore: ref
                                  .read(adminPlansProvider.notifier)
                                  .hasMore,
                              onTap: () => ref
                                  .read(adminPlansProvider.notifier)
                                  .loadMore(),
                            );
                          }
                          final plan = list[index];
                          return ListTile(
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 20,
                              vertical: 8,
                            ),
                            title: Text(plan.title),
                            subtitle: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text('${plan.exerciseRefs.length} exercises'),
                                ChangedByLine(base: plan.base),
                              ],
                            ),
                            onTap: () => _build(context, ref, existing: plan),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  tooltip: 'Duplicate',
                                  icon: const Icon(Icons.copy_outlined),
                                  onPressed: () =>
                                      _duplicate(context, ref, plan),
                                ),
                                IconButton(
                                  tooltip: 'Delete',
                                  icon: const Icon(Icons.delete_outline),
                                  onPressed: () =>
                                      _delete(context, ref, plan),
                                ),
                                const SizedBox(width: 8),
                                AdminActionButton(
                                  label: 'Assign',
                                  icon: Icons.person_add_alt_1_outlined,
                                  tone: AdminButtonTone.accent,
                                  onPressed: () =>
                                      _assign(context, ref, plan),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Builds a plan: a title, and exercises picked in the order a member
/// will work through them.
class _PlanBuilderDialog extends StatefulWidget {
  const _PlanBuilderDialog({this.existing, required this.library});

  final WorkoutPlan? existing;
  final List<Exercise> library;

  @override
  State<_PlanBuilderDialog> createState() => _PlanBuilderDialogState();
}

/// One row of the plan being built, holding the editors for its overrides.
class _ItemDraft {
  _ItemDraft({
    required this.exerciseId,
    required int sets,
    required int reps,
    String note = '',
  }) : sets = TextEditingController(text: '$sets'),
       reps = TextEditingController(text: '$reps'),
       note = TextEditingController(text: note);

  final String exerciseId;
  final TextEditingController sets;
  final TextEditingController reps;
  final TextEditingController note;

  /// A blank or nonsense number falls back to the library default rather
  /// than saving a zero-set exercise.
  PlanItem toItem(Exercise? library) {
    int parse(String text, int fallback) {
      final value = int.tryParse(text.trim());
      return value == null || value < 1 ? fallback : value.clamp(1, 999);
    }

    return PlanItem(
      exerciseId: exerciseId,
      sets: parse(sets.text, library?.defaultSets ?? 3),
      reps: parse(reps.text, library?.defaultReps ?? 10),
      note: note.text.trim(),
    );
  }

  void dispose() {
    sets.dispose();
    reps.dispose();
    note.dispose();
  }
}

class _PlanBuilderDialogState extends State<_PlanBuilderDialog> {
  late final _title = TextEditingController(text: widget.existing?.title ?? '');
  final _search = TextEditingController();
  String? _group;
  late final Map<String, Exercise> _byId = {
    for (final exercise in widget.library) exercise.id: exercise,
  };

  /// Seeded from the saved items. A plan saved before items existed has no
  /// overrides, so its rows start at the library defaults.
  late final List<_ItemDraft> _drafts = [
    for (final item in widget.existing?.items ?? const <PlanItem>[])
      _ItemDraft(
        exerciseId: item.exerciseId,
        sets: item.sets ?? _byId[item.exerciseId]?.defaultSets ?? 3,
        reps: item.reps ?? _byId[item.exerciseId]?.defaultReps ?? 10,
        note: item.note,
      ),
  ];

  bool _isPicked(String id) => _drafts.any((draft) => draft.exerciseId == id);

  void _toggle(Exercise exercise, bool picked) {
    setState(() {
      if (picked) {
        _drafts.add(
          _ItemDraft(
            exerciseId: exercise.id,
            sets: exercise.defaultSets,
            reps: exercise.defaultReps,
          ),
        );
      } else {
        final index = _drafts.indexWhere(
          (draft) => draft.exerciseId == exercise.id,
        );
        if (index >= 0) _drafts.removeAt(index).dispose();
      }
    });
  }

  @override
  void dispose() {
    _title.dispose();
    _search.dispose();
    for (final draft in _drafts) {
      draft.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.existing == null ? 'New plan' : 'Edit plan'),
      content: SizedBox(
        width: 820,
        height: 520,
        child: Column(
          children: [
            TextField(
              controller: _title,
              decoration: const InputDecoration(labelText: 'Plan title'),
            ),
            const SizedBox(height: 16),
            Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'Order matters: a member unlocks these one at a time. Sets, '
                'reps and the note are copied onto each member when you '
                'assign; later edits do not change plans already assigned.',
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Left: the library. Right: the plan, in order.
                  SizedBox(
                    width: 300,
                    child: Column(
                      children: [
                        TextField(
                          controller: _search,
                          onChanged: (_) => setState(() {}),
                          decoration: const InputDecoration(
                            prefixIcon: Icon(Icons.search),
                            hintText: 'Search exercises',
                            isDense: true,
                          ),
                        ),
                        DropdownButtonFormField<String?>(
                          initialValue: _group,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'Muscle group',
                            isDense: true,
                          ),
                          items: [
                            const DropdownMenuItem(
                              value: null,
                              child: Text('All'),
                            ),
                            for (final name in usedMuscleGroups(widget.library))
                              DropdownMenuItem(value: name, child: Text(name)),
                          ],
                          onChanged: (value) => setState(() => _group = value),
                        ),
                        const SizedBox(height: 8),
                        Expanded(
                          child: Builder(
                            builder: (context) {
                              final shown = searchExercises(
                                widget.library,
                                query: _search.text,
                                group: _group,
                              );
                              if (shown.isEmpty) {
                                return const Center(
                                  child: Text('No exercise matches.'),
                                );
                              }
                              // Built lazily: the library can be hundreds
                              // of rows long.
                              return ListView.builder(
                                itemCount: shown.length,
                                itemBuilder: (context, index) {
                                  final exercise = shown[index];
                                  return CheckboxListTile(
                                    dense: true,
                                    value: _isPicked(exercise.id),
                                    title: Text(exercise.name),
                                    subtitle: exercise.muscleGroup.isEmpty
                                        ? null
                                        : Text(exercise.muscleGroup),
                                    onChanged: (checked) =>
                                        _toggle(exercise, checked ?? false),
                                  );
                                },
                              );
                            },
                          ),
                        ),
                      ],
                    ),
                  ),
                  const VerticalDivider(),
                  Expanded(
                    child: _drafts.isEmpty
                        ? const Center(child: Text('Nothing picked yet.'))
                        : ReorderableListView(
                            buildDefaultDragHandles: false,
                            onReorderItem: (oldIndex, newIndex) => setState(() {
                              // onReorderItem already accounts for the
                              // moved row leaving the list, so newIndex
                              // needs no adjusting.
                              _drafts.insert(
                                newIndex,
                                _drafts.removeAt(oldIndex),
                              );
                            }),
                            children: [
                              for (var i = 0; i < _drafts.length; i++)
                                _ItemRow(
                                  key: ObjectKey(_drafts[i]),
                                  index: i,
                                  draft: _drafts[i],
                                  name:
                                      _byId[_drafts[i].exerciseId]?.name ??
                                      'Removed from library',
                                ),
                            ],
                          ),
                  ),
                ],
              ),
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
            if (_title.text.trim().isEmpty || _drafts.isEmpty) return;
            Navigator.of(context).pop(
              WorkoutPlan(
                base: BaseFields(id: widget.existing?.id ?? ''),
                title: _title.text.trim(),
                description: widget.existing?.description ?? '',
                items: [
                  for (final draft in _drafts)
                    draft.toItem(_byId[draft.exerciseId]),
                ],
              ),
            );
          },
          child: const Text('Save'),
        ),
      ],
    );
  }
}

/// One exercise in the plan: its position, name, sets, reps and note.
class _ItemRow extends StatelessWidget {
  const _ItemRow({
    super.key,
    required this.index,
    required this.draft,
    required this.name,
  });

  final int index;
  final _ItemDraft draft;
  final String name;

  @override
  Widget build(BuildContext context) {
    Widget number(TextEditingController controller, String label) => SizedBox(
      width: 64,
      child: TextField(
        controller: controller,
        keyboardType: TextInputType.number,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        decoration: InputDecoration(labelText: label, isDense: true),
      ),
    );

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 28,
            child: Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text('${index + 1}'),
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(child: Text(name)),
                    number(draft.sets, 'Sets'),
                    const SizedBox(width: 8),
                    number(draft.reps, 'Reps'),
                  ],
                ),
                TextField(
                  controller: draft.note,
                  decoration: const InputDecoration(
                    labelText: 'Note for the member (optional)',
                    isDense: true,
                  ),
                ),
              ],
            ),
          ),
          ReorderableDragStartListener(
            index: index,
            child: const Padding(
              padding: EdgeInsets.only(left: 8, top: 12),
              child: Icon(Icons.drag_handle),
            ),
          ),
        ],
      ),
    );
  }
}

/// Picks the members a plan is assigned to: any number up to
/// [kMaxAssignMembers], from the member list with load-more.
class _PickMembersDialog extends ConsumerStatefulWidget {
  const _PickMembersDialog();

  @override
  ConsumerState<_PickMembersDialog> createState() => _PickMembersDialogState();
}

class _PickMembersDialogState extends ConsumerState<_PickMembersDialog> {
  final Set<String> _picked = {};

  void _toggle(String id, bool? on) {
    setState(() {
      if (on == true) {
        _picked.add(id);
      } else {
        _picked.remove(id);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final members = ref.watch(adminMembersProvider);
    final list = ref.read(adminMembersProvider.notifier);
    final full = _picked.length >= kMaxAssignMembers;

    return AlertDialog(
      title: const Text('Assign to'),
      content: SizedBox(
        width: 420,
        height: 460,
        child: members.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (_, _) => const Center(child: Text('Could not load members.')),
          data: (rows) => rows.isEmpty
              ? const Center(child: Text('No members yet.'))
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${_picked.length} of at most $kMaxAssignMembers picked',
                      style: TextStyle(
                        color: full
                            ? AdminPalette.of(context).accentText
                            : AdminPalette.of(context).muted,
                      ),
                    ),
                    Expanded(
                      child: ListView(
                        children: [
                          for (final member in rows)
                            CheckboxListTile(
                              value: _picked.contains(member.id),
                              title: Text(
                                member.name.isEmpty
                                    ? 'Unnamed member'
                                    : member.name,
                              ),
                              subtitle: Text(
                                member.phone ?? member.email ?? '',
                              ),
                              // At the cap, only unticking is allowed.
                              onChanged: full && !_picked.contains(member.id)
                                  ? null
                                  : (on) => _toggle(member.id, on),
                            ),
                          if (list.hasMore)
                            Center(
                              child: TextButton(
                                onPressed: list.loadMore,
                                child: const Text('Load more members'),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _picked.isEmpty
              ? null
              : () => Navigator.of(context).pop(_picked.toList()),
          child: Text(
            _picked.length <= 1 ? 'Assign' : 'Assign to ${_picked.length}',
          ),
        ),
      ],
    );
  }
}

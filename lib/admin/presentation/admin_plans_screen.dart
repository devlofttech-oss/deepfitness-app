import 'package:deepfitness/admin/application/admin_controllers.dart';
import 'package:deepfitness/admin/application/exercise_search.dart';
import 'package:deepfitness/admin/domain/plan_assignment.dart';
import 'package:deepfitness/admin/domain/plan_builder.dart';
import 'package:deepfitness/admin/presentation/admin_shell.dart';
import 'package:deepfitness/admin/presentation/admin_ui.dart';
import 'package:deepfitness/admin/presentation/deleted_items_dialog.dart';
import 'package:deepfitness/core/models/base_fields.dart';
import 'package:deepfitness/core/models/exercise.dart';
import 'package:deepfitness/core/models/member.dart';
import 'package:deepfitness/core/models/muscle_group.dart';
import 'package:deepfitness/core/models/workout_plan.dart';
import 'package:deepfitness/core/repositories/base_repository.dart';
import 'package:deepfitness/admin/presentation/changed_by.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Workout templates, organized by category, and assigning them to members.
class AdminPlansScreen extends ConsumerWidget {
  const AdminPlansScreen({super.key});

  Future<void> _build(
    BuildContext context,
    WidgetRef ref, {
    WorkoutPlan? existing,
  }) async {
    final libraryState = ref.read(adminExercisesProvider);
    final library = libraryState.value;
    if (library == null && libraryState.isLoading) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Exercise library is still loading.')),
        );
      }
      return;
    }
    final groups = ref.read(muscleGroupsProvider).value ?? const <MuscleGroup>[];
    final draft = await showDialog<WorkoutPlan>(
      context: context,
      builder: (context) => PlanBuilderDialog(
        existing: existing,
        library: library ?? const [],
        groups: groups,
      ),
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
    final libraryState = ref.read(adminExercisesProvider);
    final library = libraryState.value;
    if (library == null || library.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            libraryState.isLoading
                ? 'Exercise library is still loading.'
                : libraryState.hasError
                ? 'Could not load the exercise library: ${libraryState.error}'
                : 'The exercise library is empty, so this plan cannot be assigned.',
          ),
        ),
      );
      return;
    }
    final picked = await showDialog<AssignChoice>(
      context: context,
      builder: (context) => const PickMembersDialog(),
    );
    if (picked == null || picked.memberIds.isEmpty) return;
    final memberIds = picked.memberIds;

    final assigned = await ref
        .read(adminActionProvider.notifier)
        .run(
          (repository) => repository.assignPlan(
            plan: plan,
            library: library,
            memberIds: memberIds,
            authorId: ref.read(adminAuthorIdProvider),
            coachName: picked.coachName,
            coachId: picked.coachId,
          ),
        );

    if (!context.mounted) return;
    final actionError = ref.read(adminActionProvider).error;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          assigned
              ? (memberIds.length == 1
                    ? 'Assigned. The member sees it on their home screen.'
                    : 'Assigned to ${memberIds.length} members.')
              : (actionError != null
                    ? '$actionError'
                    : 'Could not assign that plan.'),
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
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _delete(
    BuildContext context,
    WidgetRef ref,
    WorkoutPlan plan,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete workout plan?'),
        content: Text(
          'Delete "${plan.title}"? You can restore it later from Deleted. '
          'Existing member assignments keep their own copy.',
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
    if (confirmed != true || !context.mounted) return;

    final ok = await ref
        .read(adminActionProvider.notifier)
        .run(
          (repository) => repository.deletePlan(plan.id),
          refresh: [adminPlansProvider],
        );
    if (!context.mounted) return;
    final deleteError = ref.read(adminActionProvider).error;
    final message = ok
        ? '"${plan.title}" deleted. Find it under Deleted to restore it.'
        : (deleteError != null ? '$deleteError' : 'Could not delete that plan.');
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final plans = ref.watch(adminPlansProvider);
    // Loaded here so the builder dialog has the library and categories to hand.
    ref.watch(adminExercisesProvider);
    ref.watch(adminMembersProvider);
    ref.watch(muscleGroupsProvider);

    final palette = AdminPalette.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AdminHeader(
          title: 'Workouts & plans',
          subtitle:
              'Organize workouts by category and assign templates or schedules to members.',
          action: Wrap(
            spacing: 10,
            runSpacing: 8,
            children: [
              DeletedButton(
                onPressed: () => showDeletedItems(
                  context,
                  collection: Collections.workoutPlans,
                  title: 'workouts & plans',
                  refresh: [adminPlansProvider],
                ),
              ),
              FilledButton.icon(
                onPressed: () => _build(context, ref),
                icon: const Icon(Icons.add, size: 18),
                label: const Text('New workout plan'),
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
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (error, _) => Center(child: Text('$error')),
                data: (list) => list.isEmpty
                    ? const Center(child: Text('No plans yet.'))
                    : ListView.separated(
                        itemCount: list.length + 1,
                        separatorBuilder: (_, _) =>
                            Container(height: 1, color: palette.border),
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
                                Text(
                                  [
                                    if (plan.category.isNotEmpty) plan.category,
                                    '${plan.exerciseRefs.length} exercises',
                                    '${plan.weeks} week${plan.weeks == 1 ? '' : 's'}',
                                  ].join(' · '),
                                ),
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
                                  onPressed: () => _delete(context, ref, plan),
                                ),
                                const SizedBox(width: 8),
                                AdminActionButton(
                                  label: 'Assign',
                                  icon: Icons.person_add_alt_1_outlined,
                                  tone: AdminButtonTone.accent,
                                  onPressed: () => _assign(context, ref, plan),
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

/// Builds a plan: a title, then exercises grouped into weeks and days, in
/// the order a member will work through them.
class PlanBuilderDialog extends StatefulWidget {
  const PlanBuilderDialog({
    super.key,
    this.existing,
    required this.library,
    this.groups = const [],
    this.dialogTitle,
  });

  final WorkoutPlan? existing;
  final List<Exercise> library;
  final List<MuscleGroup> groups;

  /// Replaces the default "New workout plan" / "Edit workout plan" title.
  final String? dialogTitle;

  @override
  State<PlanBuilderDialog> createState() => _PlanBuilderDialogState();
}

String _kgText(double value) => value == value.roundToDouble()
    ? value.toStringAsFixed(0)
    : value.toString();

/// One row of the plan being built, holding the editors for its overrides.
class _ItemDraft {
  _ItemDraft({
    required this.exerciseId,
    required int sets,
    required int reps,
    String note = '',
    this.week = 1,
    this.day = 1,
    double? targetWeightKg,
    int restSeconds = 60,
    List<SetTarget> setTargets = const [],
  }) : sets = TextEditingController(text: '$sets'),
       reps = TextEditingController(text: '$reps'),
       note = TextEditingController(text: note),
       targetKg = TextEditingController(
         text: targetWeightKg == null ? '' : _kgText(targetWeightKg),
       ),
       rest = TextEditingController(text: '$restSeconds'),
       setTargets = List.of(setTargets);

  /// A saved item, with its library defaults filling any gap.
  factory _ItemDraft.fromItem(PlanItem item, Exercise? library) => _ItemDraft(
    exerciseId: item.exerciseId,
    sets: item.sets ?? library?.defaultSets ?? 3,
    reps: item.reps ?? library?.defaultReps ?? 10,
    note: item.note,
    week: item.week,
    day: item.day,
    targetWeightKg: item.targetWeightKg,
    restSeconds: item.restSeconds,
    setTargets: item.setTargets,
  );

  final String exerciseId;
  int week;
  int day;
  final TextEditingController sets;
  final TextEditingController reps;
  final TextEditingController note;
  final TextEditingController targetKg;
  final TextEditingController rest;

  /// Per-set overrides. Empty means every set uses [sets] × [reps] at the
  /// target weight.
  List<SetTarget> setTargets;

  int _parse(String text, int fallback) {
    final value = int.tryParse(text.trim());
    return value == null || value < 1 ? fallback : value.clamp(1, 999);
  }

  /// The target weight typed, or null when blank, zero or not a number.
  double? get targetWeight {
    final value = double.tryParse(targetKg.text.trim().replaceAll(',', '.'));
    return value == null || value <= 0 ? null : value;
  }

  /// A blank or nonsense number falls back to the library default rather
  /// than saving a zero-set exercise. Per-set targets, when set, decide the
  /// number of sets.
  PlanItem toItem(Exercise? library, String dayTitle) {
    final restValue = int.tryParse(rest.text.trim());
    return PlanItem(
      exerciseId: exerciseId,
      sets: setTargets.isNotEmpty
          ? setTargets.length
          : _parse(sets.text, library?.defaultSets ?? 3),
      reps: _parse(reps.text, library?.defaultReps ?? 10),
      note: note.text.trim(),
      week: week,
      day: day,
      dayTitle: dayTitle,
      targetWeightKg: targetWeight,
      restSeconds: restValue == null ? 60 : restValue.clamp(0, 600),
      setTargets: setTargets,
    );
  }

  void dispose() {
    sets.dispose();
    reps.dispose();
    note.dispose();
    targetKg.dispose();
    rest.dispose();
  }
}

class _PlanBuilderDialogState extends State<PlanBuilderDialog> {
  late final _title = TextEditingController(text: widget.existing?.title ?? '');
  final _search = TextEditingController();
  late String _category = widget.existing?.category.trim() ?? '';
  String? _group;
  late final Map<String, Exercise> _byId = {
    for (final exercise in widget.library) exercise.id: exercise,
  };

  /// Day titles, edited once per day and written onto each of its items.
  final Map<(int, int), TextEditingController> _dayTitles = {};

  /// Seeded from the saved items, in saved order. A plan saved before items
  /// existed has no overrides, so its rows start at the library defaults.
  late final List<_ItemDraft> _drafts = [
    for (final item in widget.existing?.items ?? const <PlanItem>[])
      _ItemDraft.fromItem(item, _byId[item.exerciseId]),
  ];

  /// Where the library's Add button puts an exercise.
  int _addWeek = 1;
  int _addDay = 1;

  @override
  void initState() {
    super.initState();
    for (final item in widget.existing?.items ?? const <PlanItem>[]) {
      final title = item.dayTitle.trim();
      final key = (item.week, item.day);
      if (title.isNotEmpty && !_dayTitles.containsKey(key)) {
        _dayTitles[key] = TextEditingController(text: title);
      }
    }
    if (_drafts.isNotEmpty) {
      _addWeek = _drafts.last.week;
      _addDay = _drafts.last.day;
    }
  }

  int get _lastWeek => _drafts.fold(1, (max, d) => d.week > max ? d.week : max);

  TextEditingController _titleFor(int week, int day) =>
      _dayTitles.putIfAbsent((week, day), TextEditingController.new);

  int _countOf(String id) => _drafts.where((d) => d.exerciseId == id).length;

  /// Keeps every day's rows together, in week and day order.
  void _resort() {
    final sorted = sortByWeekAndDay(
      _drafts,
      week: (d) => d.week,
      day: (d) => d.day,
    );
    _drafts
      ..clear()
      ..addAll(sorted);
  }

  void _add(Exercise exercise) {
    setState(() {
      _drafts.add(
        _ItemDraft(
          exerciseId: exercise.id,
          sets: exercise.defaultSets,
          reps: exercise.defaultReps,
          week: _addWeek,
          day: _addDay,
        ),
      );
      _resort();
    });
  }

  void _remove(int index) {
    setState(() {
      _drafts.removeAt(index).dispose();
      _addWeek = _addWeek.clamp(1, _lastWeek);
    });
  }

  void _move(_ItemDraft draft, {int? week, int? day}) {
    setState(() {
      draft.week = week ?? draft.week;
      draft.day = day ?? draft.day;
      _resort();
      _addWeek = _addWeek.clamp(1, _lastWeek);
    });
  }

  /// Duplicates the last week into a new one, day titles included.
  void _copyLastWeek() {
    final from = _lastWeek;
    final items = [
      for (final d in _drafts)
        d.toItem(_byId[d.exerciseId], _titleFor(d.week, d.day).text.trim()),
    ];
    final copies = copyWeek(items, from);
    if (copies.isEmpty) return;
    setState(() {
      for (final item in copies) {
        _drafts.add(_ItemDraft.fromItem(item, _byId[item.exerciseId]));
        final title = item.dayTitle.trim();
        if (title.isNotEmpty) _titleFor(item.week, item.day).text = title;
      }
      _resort();
      _addWeek = from + 1;
    });
  }

  Future<void> _editTargets(_ItemDraft draft) async {
    final result = await showDialog<List<SetTarget>>(
      context: context,
      builder: (context) => _SetTargetsDialog(
        name: _byId[draft.exerciseId]?.name ?? 'Exercise',
        initial: draft.setTargets.isNotEmpty
            ? draft.setTargets
            : List.generate(
                draft._parse(draft.sets.text, 3),
                (_) => SetTarget(
                  reps: draft._parse(draft.reps.text, 10),
                  weightKg: draft.targetWeight,
                ),
              ),
      ),
    );
    if (result == null) return;
    setState(() {
      draft.setTargets = result;
      if (result.isNotEmpty) draft.sets.text = '${result.length}';
    });
  }

  @override
  void dispose() {
    _title.dispose();
    _search.dispose();
    for (final draft in _drafts) {
      draft.dispose();
    }
    for (final controller in _dayTitles.values) {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    final lastWeek = _lastWeek;
    final safeAddWeek = _addWeek.clamp(1, lastWeek);
    final dayCount = {for (final d in _drafts) (d.week, d.day)}.length;

    return AlertDialog(
      title: Text(
        widget.dialogTitle ??
            (widget.existing == null
                ? 'New workout plan'
                : 'Edit workout plan'),
      ),
      content: SizedBox(
        width: 1040,
        height: 600,
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  flex: 2,
                  child: TextField(
                    controller: _title,
                    decoration: const InputDecoration(
                      labelText: 'Workout / plan title',
                      hintText: 'Hypertrophy block',
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: DropdownButtonFormField<String>(
                    initialValue: _category,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Category',
                    ),
                    items: [
                      const DropdownMenuItem(
                        value: '',
                        child: Text('General / Uncategorized'),
                      ),
                      for (final name in muscleGroupChoices(
                        widget.groups,
                        widget.existing?.category ?? '',
                      ))
                        DropdownMenuItem(value: name, child: Text(name)),
                    ],
                    onChanged: (value) =>
                        setState(() => _category = value ?? ''),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'A member trains one day at a time and unlocks the next day '
                'when every exercise in it is done or skipped. Everything here '
                'is copied onto each member when you assign; later edits do '
                'not change plans already assigned.',
                style: TextStyle(color: muted),
              ),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Left: the library. Right: the plan, by week and day.
                  SizedBox(
                    width: 300,
                    child: Column(
                      children: [
                        Row(
                          children: [
                            const Text('Add to'),
                            const SizedBox(width: 8),
                            Expanded(
                              child: DropdownButton<int>(
                                isExpanded: true,
                                value: safeAddWeek,
                                items: [
                                  for (var w = 1; w <= lastWeek; w++)
                                    DropdownMenuItem(
                                      value: w,
                                      child: Text('Week $w'),
                                    ),
                                ],
                                onChanged: (v) =>
                                    setState(() => _addWeek = v ?? _addWeek),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: DropdownButton<int>(
                                isExpanded: true,
                                value: _addDay,
                                items: [
                                  for (var d = 1; d <= 7; d++)
                                    DropdownMenuItem(
                                      value: d,
                                      child: Text('Day $d'),
                                    ),
                                ],
                                onChanged: (v) =>
                                    setState(() => _addDay = v ?? _addDay),
                              ),
                            ),
                          ],
                        ),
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
                                  final count = _countOf(exercise.id);
                                  return ListTile(
                                    dense: true,
                                    title: Text(exercise.name),
                                    subtitle: Text(
                                      [
                                        if (exercise.muscleGroup.isNotEmpty)
                                          exercise.muscleGroup,
                                        if (count > 0) 'in plan ×$count',
                                      ].join(' · '),
                                    ),
                                    trailing: IconButton(
                                      tooltip:
                                          'Add to week $_addWeek, day $_addDay',
                                      icon: const Icon(
                                        Icons.add_circle_outline,
                                      ),
                                      onPressed: () => _add(exercise),
                                    ),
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
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                _drafts.isEmpty
                                    ? 'Nothing added yet.'
                                    : '$lastWeek week${lastWeek == 1 ? '' : 's'}'
                                          ' · $dayCount day${dayCount == 1 ? '' : 's'}'
                                          ' · ${_drafts.length} exercises',
                                style: TextStyle(color: muted),
                              ),
                            ),
                            TextButton.icon(
                              onPressed: _drafts.isEmpty ? null : _copyLastWeek,
                              icon: const Icon(Icons.copy_all_outlined),
                              label: Text(
                                'Copy week $lastWeek to week ${lastWeek + 1}',
                              ),
                            ),
                          ],
                        ),
                        Expanded(
                          child: _drafts.isEmpty
                              ? Center(
                                  child: Text(
                                    'Pick a week and day, then add exercises '
                                    'from the library.',
                                    style: TextStyle(color: muted),
                                  ),
                                )
                              : ReorderableListView(
                                  buildDefaultDragHandles: false,
                                  onReorderItem: (oldIndex, newIndex) =>
                                      setState(() {
                                        // onReorderItem already accounts for
                                        // the moved row leaving the list.
                                        final moved = _drafts.removeAt(
                                          oldIndex,
                                        );
                                        _drafts.insert(newIndex, moved);
                                        // Dropped among another day's rows,
                                        // it joins that day.
                                        final (week, day) = dayForDropAt(
                                          _drafts,
                                          newIndex,
                                          week: (d) => d.week,
                                          day: (d) => d.day,
                                          fallback: (moved.week, moved.day),
                                        );
                                        moved
                                          ..week = week
                                          ..day = day;
                                        _resort();
                                      }),
                                  children: [
                                    for (var i = 0; i < _drafts.length; i++)
                                      _ItemRow(
                                        key: ObjectKey(_drafts[i]),
                                        index: i,
                                        draft: _drafts[i],
                                        name:
                                            _byId[_drafts[i].exerciseId]
                                                ?.name ??
                                            'Removed from library',
                                        startsDay:
                                            i == 0 ||
                                            _drafts[i - 1].week !=
                                                _drafts[i].week ||
                                            _drafts[i - 1].day !=
                                                _drafts[i].day,
                                        dayTitle: _titleFor(
                                          _drafts[i].week,
                                          _drafts[i].day,
                                        ),
                                        weeks: lastWeek + 1,
                                        onMove: ({week, day}) => _move(
                                          _drafts[i],
                                          week: week,
                                          day: day,
                                        ),
                                        onRemove: () => _remove(i),
                                        onEditTargets: () =>
                                            _editTargets(_drafts[i]),
                                        onClearTargets: () => setState(
                                          () => _drafts[i].setTargets = [],
                                        ),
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
            _resort();
            final items = [
              for (final draft in _drafts)
                draft.toItem(
                  _byId[draft.exerciseId],
                  _titleFor(draft.week, draft.day).text.trim(),
                ),
            ];
            Navigator.of(context).pop(
              WorkoutPlan(
                base: BaseFields(id: widget.existing?.id ?? ''),
                title: _title.text.trim(),
                description: widget.existing?.description ?? '',
                category: _category,
                // The block is as long as its last week with exercises, so
                // "Week 4 of 8" can never promise a week that is empty.
                weeks: lastWeekOf(items),
                items: items,
              ),
            );
          },
          child: const Text('Save'),
        ),
      ],
    );
  }
}

/// One exercise in the plan, with its day header when it starts a day.
class _ItemRow extends StatelessWidget {
  const _ItemRow({
    super.key,
    required this.index,
    required this.draft,
    required this.name,
    required this.startsDay,
    required this.dayTitle,
    required this.weeks,
    required this.onMove,
    required this.onRemove,
    required this.onEditTargets,
    required this.onClearTargets,
  });

  final int index;
  final _ItemDraft draft;
  final String name;
  final bool startsDay;
  final TextEditingController dayTitle;

  /// How many weeks the week picker offers (the last used, plus one).
  final int weeks;
  final void Function({int? week, int? day}) onMove;
  final VoidCallback onRemove;
  final VoidCallback onEditTargets;
  final VoidCallback onClearTargets;

  @override
  Widget build(BuildContext context) {
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;

    Widget number(
      TextEditingController controller,
      String label, {
      bool decimal = false,
      bool enabled = true,
      double width = 64,
    }) => SizedBox(
      width: width,
      child: TextField(
        controller: controller,
        enabled: enabled,
        keyboardType: TextInputType.numberWithOptions(decimal: decimal),
        inputFormatters: [
          decimal
              ? FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))
              : FilteringTextInputFormatter.digitsOnly,
        ],
        decoration: InputDecoration(labelText: label, isDense: true),
      ),
    );

    final hasTargets = draft.setTargets.isNotEmpty;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (startsDay)
            Padding(
              padding: EdgeInsets.only(top: index == 0 ? 0 : 14, bottom: 4),
              child: Row(
                children: [
                  Text(
                    'WEEK ${draft.week} · DAY ${draft.day}',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextField(
                      controller: dayTitle,
                      decoration: const InputDecoration(
                        hintText: 'Day title, e.g. Legs & core',
                        isDense: true,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          Row(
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
                        DropdownButton<int>(
                          value: draft.week,
                          isDense: true,
                          items: [
                            for (var w = 1; w <= weeks || w <= draft.week; w++)
                              DropdownMenuItem(value: w, child: Text('Wk $w')),
                          ],
                          onChanged: (v) => onMove(week: v),
                        ),
                        const SizedBox(width: 6),
                        DropdownButton<int>(
                          value: draft.day,
                          isDense: true,
                          items: [
                            for (var d = 1; d <= 7 || d <= draft.day; d++)
                              DropdownMenuItem(value: d, child: Text('Day $d')),
                          ],
                          onChanged: (v) => onMove(day: v),
                        ),
                        const SizedBox(width: 8),
                        number(draft.sets, 'Sets', enabled: !hasTargets),
                        const SizedBox(width: 6),
                        number(draft.reps, 'Reps', enabled: !hasTargets),
                        const SizedBox(width: 6),
                        number(
                          draft.targetKg,
                          'Kg',
                          decimal: true,
                          enabled: !hasTargets,
                        ),
                        const SizedBox(width: 6),
                        number(draft.rest, 'Rest s', width: 70),
                      ],
                    ),
                    TextField(
                      controller: draft.note,
                      decoration: const InputDecoration(
                        labelText: 'Note for the member (optional)',
                        isDense: true,
                      ),
                    ),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            hasTargets
                                ? 'Per set: ${describeSetTargets(draft.setTargets)}'
                                : 'Same target every set',
                            style: TextStyle(color: muted, fontSize: 12),
                          ),
                        ),
                        TextButton(
                          onPressed: onEditTargets,
                          child: Text(
                            hasTargets ? 'Edit sets' : 'Set each set',
                          ),
                        ),
                        if (hasTargets)
                          TextButton(
                            onPressed: onClearTargets,
                            child: const Text('Clear'),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Remove from the plan',
                icon: const Icon(Icons.delete_outline),
                onPressed: onRemove,
              ),
              ReorderableDragStartListener(
                index: index,
                child: const Padding(
                  padding: EdgeInsets.only(left: 4, top: 12),
                  child: Icon(Icons.drag_handle),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Edits the target for each set of one exercise: reps (or to failure) and
/// weight. Returns the list, or null when cancelled.
class _SetTargetsDialog extends StatefulWidget {
  const _SetTargetsDialog({required this.name, required this.initial});

  final String name;
  final List<SetTarget> initial;

  @override
  State<_SetTargetsDialog> createState() => _SetTargetsDialogState();
}

class _SetRowDraft {
  _SetRowDraft(SetTarget target)
    : reps = TextEditingController(text: '${target.reps}'),
      kg = TextEditingController(
        text: target.weightKg == null ? '' : _kgText(target.weightKg!),
      ),
      toFailure = target.toFailure,
      restSeconds = target.restSeconds;

  final TextEditingController reps;
  final TextEditingController kg;
  bool toFailure;

  /// Kept as it was: a per-set rest is not edited here.
  final int? restSeconds;

  SetTarget toTarget() {
    final repsValue = int.tryParse(reps.text.trim());
    final kgValue = double.tryParse(kg.text.trim().replaceAll(',', '.'));
    return SetTarget(
      reps: repsValue == null || repsValue < 1 ? 1 : repsValue.clamp(1, 999),
      weightKg: kgValue == null || kgValue <= 0 ? null : kgValue,
      toFailure: toFailure,
      restSeconds: restSeconds,
    );
  }

  void dispose() {
    reps.dispose();
    kg.dispose();
  }
}

class _SetTargetsDialogState extends State<_SetTargetsDialog> {
  late final List<_SetRowDraft> _rows = [
    for (final target in widget.initial) _SetRowDraft(target),
  ];

  @override
  void dispose() {
    for (final row in _rows) {
      row.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('Sets · ${widget.name}'),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 0; i < _rows.length; i++)
                Row(
                  children: [
                    SizedBox(width: 52, child: Text('Set ${i + 1}')),
                    SizedBox(
                      width: 70,
                      child: TextField(
                        controller: _rows[i].reps,
                        enabled: !_rows[i].toFailure,
                        keyboardType: TextInputType.number,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                        ],
                        decoration: const InputDecoration(
                          labelText: 'Reps',
                          isDense: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    SizedBox(
                      width: 80,
                      child: TextField(
                        controller: _rows[i].kg,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        inputFormatters: [
                          FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
                        ],
                        decoration: const InputDecoration(
                          labelText: 'Kg',
                          isDense: true,
                        ),
                      ),
                    ),
                    Checkbox(
                      value: _rows[i].toFailure,
                      onChanged: (v) =>
                          setState(() => _rows[i].toFailure = v ?? false),
                    ),
                    const Text('To failure'),
                    const Spacer(),
                    IconButton(
                      tooltip: 'Remove this set',
                      icon: const Icon(Icons.close),
                      onPressed: _rows.length <= 1
                          ? null
                          : () => setState(() => _rows.removeAt(i).dispose()),
                    ),
                  ],
                ),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: _rows.length >= 20
                      ? null
                      : () => setState(
                          () => _rows.add(
                            _SetRowDraft(
                              _rows.isEmpty
                                  ? const SetTarget(reps: 10)
                                  : _rows.last.toTarget(),
                            ),
                          ),
                        ),
                  icon: const Icon(Icons.add),
                  label: const Text('Add a set'),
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
          onPressed: () =>
              Navigator.of(context)
                  .pop([for (final row in _rows) row.toTarget()]),
          child: const Text('Done'),
        ),
      ],
    );
  }
}

/// Who a plan goes to, and the coach the members see it as coming from.
/// The coach also becomes each member's trainer.
typedef AssignChoice = ({
  List<String> memberIds,
  String? coachName,
  String? coachId,
});

/// Picks the members a plan is assigned to: any number up to
/// [kMaxAssignMembers], from the member list with load-more, and the coach
/// shown to them ("Assigned by Coach Vinay").
class PickMembersDialog extends ConsumerStatefulWidget {
  const PickMembersDialog({super.key});

  @override
  ConsumerState<PickMembersDialog> createState() => _PickMembersDialogState();
}

class _PickMembersDialogState extends ConsumerState<PickMembersDialog> {
  final Set<String> _picked = {};

  /// The chosen coach's uid. Null until picked: the signed-in admin.
  String? _coachId;

  String _nameOf(Member staff) {
    final name = staff.name.trim();
    return name.isNotEmpty ? name : (staff.email ?? 'Unnamed staff');
  }

  /// The coach in effect: the one picked, else the signed-in admin, else
  /// the first on the list.
  Member? _coach(List<Member> staff) {
    if (staff.isEmpty) return null;
    final wanted = _coachId ?? ref.read(adminAuthorIdProvider);
    return staff.firstWhere((s) => s.id == wanted, orElse: () => staff.first);
  }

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
    final staff = ref.watch(adminStaffProvider).value ?? const <Member>[];
    final coach = _coach(staff);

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
                    if (coach != null) ...[
                      DropdownButtonFormField<String>(
                        initialValue: coach.id,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'Coach',
                          helperText: 'Members see "Assigned by" this coach, who becomes their trainer.',
                        ),
                        items: [
                          for (final s in staff)
                            DropdownMenuItem(
                              value: s.id,
                              child: Text(_nameOf(s)),
                            ),
                        ],
                        onChanged: (id) => setState(() => _coachId = id),
                      ),
                      const SizedBox(height: 12),
                    ],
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
              : () => Navigator.of(context).pop<AssignChoice>((
                  memberIds: _picked.toList(),
                  coachName: coach == null ? null : _nameOf(coach),
                  coachId: coach?.id,
                )),
          child: Text(
            _picked.length <= 1 ? 'Assign' : 'Assign to ${_picked.length}',
          ),
        ),
      ],
    );
  }
}

import 'package:deepfitness/admin/application/admin_controllers.dart';
import 'package:deepfitness/admin/application/exercise_search.dart';
import 'package:deepfitness/admin/data/admin_repository.dart';
import 'package:deepfitness/admin/presentation/admin_shell.dart';
import 'package:deepfitness/admin/presentation/admin_ui.dart';
import 'package:deepfitness/admin/presentation/deleted_items_dialog.dart';
import 'package:deepfitness/admin/presentation/exercise_cloud_field.dart';
import 'package:deepfitness/core/models/base_fields.dart';
import 'package:deepfitness/core/models/exercise.dart';
import 'package:deepfitness/core/models/muscle_group.dart';
import 'package:deepfitness/core/repositories/base_repository.dart';
import 'package:deepfitness/core/widgets/df_network_image.dart';
import 'package:deepfitness/admin/presentation/changed_by.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The exercise library. Plans are built from this.
class AdminExercisesScreen extends ConsumerStatefulWidget {
  const AdminExercisesScreen({super.key});

  @override
  ConsumerState<AdminExercisesScreen> createState() =>
      _AdminExercisesScreenState();
}

class _AdminExercisesScreenState extends ConsumerState<AdminExercisesScreen> {
  final _search = TextEditingController();
  String? _group;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _AdminExercisesView(
    search: _search,
    group: _group,
    onSearch: () => setState(() {}),
    onGroup: (value) => setState(() => _group = value),
  );
}

class _AdminExercisesView extends ConsumerWidget {
  const _AdminExercisesView({
    required this.search,
    required this.group,
    required this.onSearch,
    required this.onGroup,
  });

  final TextEditingController search;
  final String? group;
  final VoidCallback onSearch;
  final ValueChanged<String?> onGroup;

  Future<void> _edit(
    BuildContext context,
    WidgetRef ref, {
    Exercise? existing,
  }) async {
    final groups = ref.read(muscleGroupsProvider).value ?? const [];
    final draft = await showDialog<Exercise>(
      context: context,
      builder: (context) => _ExerciseDialog(existing: existing, groups: groups),
    );
    if (draft == null) return;

    final saved = await ref
        .read(adminActionProvider.notifier)
        .run(
          (repository) => repository.saveExercise(
            draft,
            authorId: ref.read(adminAuthorIdProvider),
          ),
          refresh: [adminExercisesProvider],
        );

    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(saved ? 'Saved.' : 'Could not save that.')),
    );
  }

  Future<void> _delete(
    BuildContext context,
    WidgetRef ref,
    Exercise exercise,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Remove ${exercise.name}?'),
        // Soft delete, so this is reversible and nobody's finished
        // history changes. Worth saying plainly.
        content: const Text(
          'It stops appearing in the library. Plans already assigned keep '
          'their own copy and are not affected.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    await ref
        .read(adminActionProvider.notifier)
        .run(
          (repository) => repository.deleteExercise(exercise.id),
          refresh: [adminExercisesProvider],
        );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final exercises = ref.watch(adminExercisesProvider);
    // Kept live so the exercise dialog has the list to hand.
    ref.watch(muscleGroupsProvider);
    final groups = usedMuscleGroups(exercises.value ?? const []);
    // A group the library no longer uses (its last exercise was deleted or
    // moved) counts as no filter, rather than a value the dropdown lacks.
    final selected = groups.contains(group) ? group : null;

    final palette = AdminPalette.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AdminHeader(
          title: 'Exercise & workout library',
          subtitle:
              'Manage exercises, workout categories, and demonstration media.',
          action: Wrap(
            spacing: 10,
            runSpacing: 8,
            children: [
              AdminActionButton(
                label: 'Workout categories',
                icon: Icons.category_outlined,
                compact: false,
                onPressed: () => showDialog<void>(
                  context: context,
                  builder: (context) => const _MuscleGroupsDialog(),
                ),
              ),
              DeletedButton(
                onPressed: () => showDeletedItems(
                  context,
                  collection: Collections.exercises,
                  title: 'exercises',
                  refresh: [adminExercisesProvider],
                ),
              ),
              FilledButton.icon(
                onPressed: () => _edit(context, ref),
                icon: const Icon(Icons.add, size: 18),
                label: const Text('New exercise'),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(28, 0, 28, 14),
          child: RepaintBoundary(
            child: AdminSurfaceCard(
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: search,
                      onChanged: (_) => onSearch(),
                      decoration: const InputDecoration(
                        prefixIcon: Icon(Icons.search),
                        hintText: 'Search by name, muscle or equipment',
                        isDense: true,
                      ),
                    ),
                  ),
                  const SizedBox(width: 16),
                  SizedBox(
                    width: 240,
                    child: DropdownButtonFormField<String?>(
                      // Re-seeded when the chosen group leaves the library.
                      key: ValueKey(selected),
                      initialValue: selected,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Category',
                        isDense: true,
                      ),
                      items: [
                        const DropdownMenuItem(value: null, child: Text('All')),
                        for (final name in groups)
                          DropdownMenuItem(value: name, child: Text(name)),
                      ],
                      onChanged: onGroup,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(28, 0, 28, 24),
            child: AdminSurfaceCard(
              padding: EdgeInsets.zero,
              child: exercises.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (error, _) => Center(child: Text('$error')),
                data: (all) {
                  final list = searchExercises(
                    all,
                    query: search.text,
                    group: selected,
                  );
                  return all.isEmpty
                      ? const Center(child: Text('The library is empty.'))
                      : list.isEmpty
                      ? const Center(
                          child: Text('Nothing matches that search.'),
                        )
                      : ListView.separated(
                          scrollCacheExtent: const ScrollCacheExtent.pixels(
                            360,
                          ),
                          itemCount: list.length + 1,
                          separatorBuilder: (_, _) =>
                              Container(height: 1, color: palette.border),
                          itemBuilder: (context, index) {
                            if (index == list.length) {
                              return LoadMoreRow(
                                hasMore: ref
                                    .read(adminExercisesProvider.notifier)
                                    .hasMore,
                                onTap: () => ref
                                    .read(adminExercisesProvider.notifier)
                                    .loadMore(),
                              );
                            }
                            final exercise = list[index];
                            return ListTile(
                              key: ValueKey(exercise.id),
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 20,
                                vertical: 6,
                              ),
                              leading: SizedBox.square(
                                dimension: 48,
                                child: DfNetworkImage(
                                  url: exercise.stillUrl,
                                  width: 48,
                                  height: 48,
                                  borderRadius: BorderRadius.circular(6),
                                ),
                              ),
                              title: Text(exercise.name),
                              subtitle: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    [
                                      if (exercise.muscleGroup.isNotEmpty)
                                        exercise.muscleGroup,
                                      if (exercise.equipment.isNotEmpty)
                                        exercise.equipment,
                                      if (exercise.difficulty.isNotEmpty)
                                        exercise.difficulty,
                                      if (exercise.videoUrl != null) 'video',
                                      '${exercise.defaultSets} × ${exercise.defaultReps}',
                                    ].join(' · '),
                                  ),
                                  ChangedByLine(base: exercise.base),
                                ],
                              ),
                              onTap: () =>
                                  _edit(context, ref, existing: exercise),
                              trailing: IconButton(
                                tooltip: 'Delete',
                                icon: const Icon(Icons.delete_outline),
                                onPressed: () =>
                                    _delete(context, ref, exercise),
                              ),
                            );
                          },
                        );
                },
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _ExerciseDialog extends StatefulWidget {
  const _ExerciseDialog({this.existing, this.groups = const []});

  final Exercise? existing;

  /// The managed groups the picker offers.
  final List<MuscleGroup> groups;

  @override
  State<_ExerciseDialog> createState() => _ExerciseDialogState();
}

class _ExerciseDialogState extends State<_ExerciseDialog> {
  late final _name = TextEditingController(text: widget.existing?.name ?? '');
  late final _description = TextEditingController(
    text: widget.existing?.description ?? '',
  );
  late String _muscleGroup = widget.existing?.muscleGroup.trim() ?? '';
  late final _sets = TextEditingController(
    text: '${widget.existing?.defaultSets ?? 3}',
  );
  late final _reps = TextEditingController(
    text: '${widget.existing?.defaultReps ?? 10}',
  );
  late List<String> _photoUrls = [...?widget.existing?.photoUrls];
  late String? _posterUrl = widget.existing?.posterUrl;
  late String? _videoUrl = widget.existing?.videoUrl;

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    _sets.dispose();
    _reps.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.existing == null ? 'New exercise' : 'Edit exercise'),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ExerciseCloudField(
                imageUrl: _photoUrls.isEmpty ? _posterUrl : _photoUrls.first,
                hasVideo: _videoUrl != null && _videoUrl!.isNotEmpty,
                onPoster: (url) => setState(() {
                  _posterUrl = url;
                  _photoUrls = [url];
                }),
                onVideo: (url) => setState(() => _videoUrl = url),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _name,
                decoration: const InputDecoration(labelText: 'Name'),
              ),
              DropdownButtonFormField<String>(
                initialValue: _muscleGroup,
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: 'Category / Muscle group',
                  helperText: widget.groups.isEmpty
                      ? 'Add categories with the Workout categories button.'
                      : null,
                ),
                items: [
                  const DropdownMenuItem(value: '', child: Text('None')),
                  // The exercise's own value stays offered even when the
                  // list no longer has it, so saving never changes it.
                  for (final name in muscleGroupChoices(
                    widget.groups,
                    widget.existing?.muscleGroup ?? '',
                  ))
                    DropdownMenuItem(value: name, child: Text(name)),
                ],
                onChanged: (value) =>
                    setState(() => _muscleGroup = value ?? ''),
              ),
              TextField(
                controller: _description,
                maxLines: 3,
                decoration: const InputDecoration(labelText: 'Description'),
              ),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _sets,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Default sets',
                      ),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: TextField(
                      controller: _reps,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Default reps',
                      ),
                    ),
                  ),
                ],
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
          onPressed: () {
            if (_name.text.trim().isEmpty) return;
            Navigator.of(context).pop(
              Exercise(
                base: BaseFields(id: widget.existing?.id ?? ''),
                name: _name.text.trim(),
                description: _description.text.trim(),
                muscleGroup: _muscleGroup,
                photoUrls: _photoUrls,
                videoUrl: _videoUrl,
                posterUrl: _posterUrl,
                defaultSets: int.tryParse(_sets.text) ?? 3,
                defaultReps: int.tryParse(_reps.text) ?? 10,
              ),
            );
          },
          child: const Text('Save'),
        ),
      ],
    );
  }
}

/// Creates, renames and deletes the muscle groups the exercise picker
/// offers. Neither a rename nor a delete touches an exercise: each keeps
/// the string it was saved with.
class _MuscleGroupsDialog extends ConsumerStatefulWidget {
  const _MuscleGroupsDialog();

  @override
  ConsumerState<_MuscleGroupsDialog> createState() =>
      _MuscleGroupsDialogState();
}

class _MuscleGroupsDialogState extends ConsumerState<_MuscleGroupsDialog> {
  final _name = TextEditingController();
  final _description = TextEditingController();

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    super.dispose();
  }

  Future<void> _run(
    Future<void> Function(AdminRepository repository) action,
  ) async {
    final ok = await ref
        .read(adminActionProvider.notifier)
        .run((repository) => action(repository));
    if (!ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('That did not save. Try again.')),
      );
    }
  }

  Future<void> _add(List<MuscleGroup> groups) async {
    final name = _name.text.trim();
    final description = _description.text.trim();
    if (name.isEmpty) return;
    if (groups.any((g) => g.name.toLowerCase() == name.toLowerCase())) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('"$name" is already in the list.')),
      );
      return;
    }
    final next = groups.isEmpty
        ? 0
        : groups.map((g) => g.sortOrder).reduce((a, b) => a > b ? a : b) + 1;
    _name.clear();
    _description.clear();
    await _run(
      (repository) => repository.saveMuscleGroup(
        name: name,
        description: description,
        sortOrder: next,
      ),
    );
  }

  Future<void> _seedDefaults(List<MuscleGroup> groups) async {
    var added = 0;
    final ok = await ref.read(adminActionProvider.notifier).run((repo) async {
      added = await repo.seedDefaultCategories(groups);
    });
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          ok
              ? 'Added $added default workout categor${added == 1 ? 'y' : 'ies'}.'
              : 'Could not add default categories.',
        ),
      ),
    );
  }

  Future<void> _rename(MuscleGroup group) async {
    final controller = TextEditingController(text: group.name);
    final descController = TextEditingController(text: group.description);
    final result = await showDialog<({String name, String description})>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Edit category'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: controller,
              autofocus: true,
              decoration: const InputDecoration(
                labelText: 'Category name',
                helperText: 'Exercises and plans saved earlier keep the old name.',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: descController,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'Description (optional)',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop((
              name: controller.text.trim(),
              description: descController.text.trim(),
            )),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    controller.dispose();
    descController.dispose();
    if (result == null || result.name.isEmpty) return;
    if (result.name == group.name && result.description == group.description) {
      return;
    }
    await _run(
      (repository) => repository.saveMuscleGroup(
        id: group.id,
        name: result.name,
        description: result.description,
        sortOrder: group.sortOrder,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final groups = ref.watch(muscleGroupsProvider);
    final existing = groups.value ?? const <MuscleGroup>[];
    final existingLower = {
      for (final g in existing) g.name.trim().toLowerCase(),
    };
    final missingCount = kDefaultWorkoutCategories
        .where((c) => !existingLower.contains(c.toLowerCase()))
        .length;

    return AlertDialog(
      title: const Text('Workout categories'),
      content: SizedBox(
        width: 500,
        height: 460,
        child: groups.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (_, _) =>
              const Center(child: Text('Could not load categories.')),
          data: (list) => Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _name,
                      decoration: const InputDecoration(
                        labelText: 'Category name',
                        hintText: 'e.g. Chest, Cardio',
                        isDense: true,
                      ),
                      onSubmitted: (_) => _add(list),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _description,
                      decoration: const InputDecoration(
                        labelText: 'Description (optional)',
                        isDense: true,
                      ),
                      onSubmitted: (_) => _add(list),
                    ),
                  ),
                  const SizedBox(width: 12),
                  FilledButton(
                    onPressed: () => _add(list),
                    child: const Text('Add'),
                  ),
                ],
              ),
              if (missingCount > 0) ...[
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerLeft,
                  child: OutlinedButton.icon(
                    onPressed: () => _seedDefaults(list),
                    icon: const Icon(Icons.auto_fix_high_outlined, size: 18),
                    label: Text(
                      'Add $missingCount default categories',
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 12),
              Expanded(
                child: list.isEmpty
                    ? Center(
                        child: Text(
                          'No categories yet.',
                          style: TextStyle(
                            color: Theme.of(context)
                                .colorScheme
                                .onSurfaceVariant,
                          ),
                        ),
                      )
                    : ListView(
                        children: [
                          for (final group in list)
                            ListTile(
                              title: Text(group.name),
                              subtitle: group.description.isNotEmpty
                                  ? Text(group.description)
                                  : null,
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  IconButton(
                                    tooltip: 'Edit',
                                    icon: const Icon(Icons.edit_outlined),
                                    onPressed: () => _rename(group),
                                  ),
                                  IconButton(
                                    tooltip: 'Delete',
                                    icon: const Icon(Icons.delete_outline),
                                    onPressed: () => _run(
                                      (repository) => repository.softDelete(
                                        Collections.muscleGroups,
                                        group.id,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
              ),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () => showDeletedItems(
                    context,
                    collection: Collections.muscleGroups,
                    title: 'workout categories',
                  ),
                  icon: const Icon(Icons.restore_from_trash_outlined),
                  label: const Text('Deleted categories'),
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Done'),
        ),
      ],
    );
  }
}

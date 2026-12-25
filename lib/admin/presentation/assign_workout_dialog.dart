import 'package:deepfitness/admin/application/admin_controllers.dart';
import 'package:deepfitness/admin/presentation/admin_ui.dart';
import 'package:deepfitness/core/models/assigned_plan.dart';
import 'package:deepfitness/core/models/base_fields.dart';
import 'package:deepfitness/core/models/exercise.dart';
import 'package:deepfitness/core/models/member.dart';
import 'package:deepfitness/core/models/muscle_group.dart';
import 'package:deepfitness/core/models/workout_plan.dart';
import 'package:deepfitness/core/models/workout_schedule.dart';
import 'package:deepfitness/core/utils/ist_time.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

typedef WorkoutAssignmentDraft = ({
  WorkoutPlan plan,
  WorkoutSchedule? schedule,
  String? category,
  String? coachId,
  String? coachName,
});

typedef ScheduleEditResult = ({
  WorkoutSchedule? schedule,
  bool clearSchedule,
});

/// Assigns workouts to a member from either a category's exercises or an
/// existing template, with flexible repeat intervals and a live 4-5 date preview.
class AssignWorkoutDialog extends ConsumerStatefulWidget {
  const AssignWorkoutDialog({super.key});

  @override
  ConsumerState<AssignWorkoutDialog> createState() =>
      _AssignWorkoutDialogState();
}

enum _AssignSourceMode { byCategory, byTemplate }

class _AssignWorkoutDialogState extends ConsumerState<AssignWorkoutDialog> {
  _AssignSourceMode _mode = _AssignSourceMode.byCategory;
  String? _selectedCategory;
  final Set<String> _pickedExerciseIds = {};
  final Map<String, ({int sets, int reps})> _exerciseTargets = {};
  final _titleController = TextEditingController();
  final _searchController = TextEditingController();
  String? _selectedPlanId;
  String? _coachId;

  bool _useSchedule = true;
  ScheduleFrequency _frequency = ScheduleFrequency.daily;
  final _customIntervalController = TextEditingController(text: '2');
  final _durationController = TextEditingController(text: '30');
  late DateTime _startDate = istDayStart(DateTime.now());

  @override
  void dispose() {
    _titleController.dispose();
    _searchController.dispose();
    _customIntervalController.dispose();
    _durationController.dispose();
    super.dispose();
  }

  int get _intervalDays {
    if (_frequency != ScheduleFrequency.custom) {
      return _frequency.defaultInterval;
    }
    final parsed = int.tryParse(_customIntervalController.text.trim()) ?? 2;
    return parsed.clamp(1, 90);
  }

  int get _durationDays {
    final parsed = int.tryParse(_durationController.text.trim()) ?? 30;
    return parsed.clamp(1, 365);
  }

  WorkoutSchedule? get _currentSchedule {
    if (!_useSchedule) return null;
    return WorkoutSchedule(
      frequency: _frequency,
      intervalDays: _intervalDays,
      durationDays: _durationDays,
      startDate: _startDate,
    );
  }

  String _staffLabel(Member staff) {
    final name = staff.name.trim();
    return name.isNotEmpty ? name : (staff.email ?? 'Trainer');
  }

  void _toggleExercise(Exercise ex, bool? checked) {
    setState(() {
      if (checked == true) {
        _pickedExerciseIds.add(ex.id);
        _exerciseTargets.putIfAbsent(
          ex.id,
          () => (sets: ex.defaultSets, reps: ex.defaultReps),
        );
      } else {
        _pickedExerciseIds.remove(ex.id);
      }
      if (_titleController.text.trim().isEmpty && _pickedExerciseIds.isNotEmpty) {
        final cat = (_selectedCategory ?? '').trim();
        _titleController.text = cat.isNotEmpty
            ? '$cat Workout'
            : '${ex.name} Workout';
      }
    });
  }

  Future<void> _pickStartDate() async {
    final initialIst = toIst(_startDate);
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime(initialIst.year, initialIst.month, initialIst.day),
      firstDate: DateTime(2024),
      lastDate: DateTime(2032),
    );
    if (picked == null) return;
    setState(() {
      _startDate = fromIstWallClock(picked.year, picked.month, picked.day);
    });
  }

  @override
  Widget build(BuildContext context) {
    final groupsAsync = ref.watch(muscleGroupsProvider);
    final exercisesAsync = ref.watch(adminExercisesProvider);
    final plansAsync = ref.watch(adminPlansProvider);
    final staffList = ref.watch(adminStaffProvider).value ?? const <Member>[];
    final authorId = ref.read(adminAuthorIdProvider);
    final palette = AdminPalette.of(context);

    final categories = <String>{
      for (final g in groupsAsync.value ?? const <MuscleGroup>[])
        if (g.name.trim().isNotEmpty) g.name.trim(),
      ...kDefaultWorkoutCategories,
    }.toList(growable: false);

    final exercises = exercisesAsync.value ?? const <Exercise>[];
    final plans = plansAsync.value ?? const <WorkoutPlan>[];

    final filteredExercises = exercises.where((ex) {
      if (_selectedCategory != null &&
          _selectedCategory!.isNotEmpty &&
          ex.muscleGroup.trim().toLowerCase() !=
              _selectedCategory!.trim().toLowerCase()) {
        return false;
      }
      final q = _searchController.text.trim().toLowerCase();
      if (q.isNotEmpty && !ex.name.toLowerCase().contains(q)) {
        return false;
      }
      return true;
    }).toList(growable: false);

    final filteredPlans = plans.where((p) {
      if (_selectedCategory == null || _selectedCategory!.isEmpty) return true;
      return p.category.trim().toLowerCase() ==
          _selectedCategory!.trim().toLowerCase();
    }).toList(growable: false);

    final selectedCoach = staffList.isEmpty
        ? null
        : staffList.firstWhere(
            (s) => s.id == (_coachId ?? authorId),
            orElse: () => staffList.first,
          );

    final selectedTemplate = _selectedPlanId == null
        ? null
        : plans.where((p) => p.id == _selectedPlanId).firstOrNull;

    final canSave = _mode == _AssignSourceMode.byCategory
        ? _pickedExerciseIds.isNotEmpty
        : selectedTemplate != null;

    return AlertDialog(
      title: const Text('Assign workout & schedule'),
      content: SizedBox(
        width: 780,
        height: 580,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SegmentedButton<_AssignSourceMode>(
                segments: const [
                  ButtonSegment(
                    value: _AssignSourceMode.byCategory,
                    icon: Icon(Icons.category_outlined, size: 18),
                    label: Text('Pick by Category & Exercises'),
                  ),
                  ButtonSegment(
                    value: _AssignSourceMode.byTemplate,
                    icon: Icon(Icons.list_alt_outlined, size: 18),
                    label: Text('Use Workout Plan Template'),
                  ),
                ],
                selected: {_mode},
                onSelectionChanged: (sel) => setState(() {
                  _mode = sel.first;
                }),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<String?>(
                      initialValue: _selectedCategory,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Workout category',
                        isDense: true,
                      ),
                      items: [
                        const DropdownMenuItem(
                          value: null,
                          child: Text('All categories'),
                        ),
                        for (final cat in categories)
                          DropdownMenuItem(value: cat, child: Text(cat)),
                      ],
                      onChanged: (value) => setState(() {
                        _selectedCategory = value;
                      }),
                    ),
                  ),
                  const SizedBox(width: 12),
                  if (selectedCoach != null)
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: selectedCoach.id,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'Assigned coach',
                          isDense: true,
                        ),
                        items: [
                          for (final s in staffList)
                            DropdownMenuItem(
                              value: s.id,
                              child: Text(_staffLabel(s)),
                            ),
                        ],
                        onChanged: (v) => setState(() => _coachId = v),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              if (_mode == _AssignSourceMode.byCategory) ...[
                Row(
                  children: [
                    Expanded(
                      flex: 2,
                      child: TextField(
                        controller: _titleController,
                        decoration: const InputDecoration(
                          labelText: 'Assigned workout title',
                          hintText: 'e.g. Chest & Triceps Day',
                          isDense: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextField(
                        controller: _searchController,
                        onChanged: (_) => setState(() {}),
                        decoration: const InputDecoration(
                          prefixIcon: Icon(Icons.search, size: 18),
                          labelText: 'Filter exercises',
                          isDense: true,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Container(
                  height: 185,
                  decoration: BoxDecoration(
                    border: Border.all(color: palette.border),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: exercisesAsync.isLoading && exercises.isEmpty
                      ? const Center(child: CircularProgressIndicator())
                      : filteredExercises.isEmpty
                      ? const Center(
                          child: Text('No exercises match this category.'),
                        )
                      : ListView.builder(
                          itemCount: filteredExercises.length,
                          itemBuilder: (context, index) {
                            final ex = filteredExercises[index];
                            final picked = _pickedExerciseIds.contains(ex.id);
                            final targets =
                                _exerciseTargets[ex.id] ??
                                (sets: ex.defaultSets, reps: ex.defaultReps);
                            return CheckboxListTile(
                              dense: true,
                              value: picked,
                              onChanged: (v) => _toggleExercise(ex, v),
                              title: Text(ex.name),
                              subtitle: Text(
                                [
                                  if (ex.muscleGroup.isNotEmpty) ex.muscleGroup,
                                  '${targets.sets} × ${targets.reps}',
                                ].join(' · '),
                              ),
                            );
                          },
                        ),
                ),
              ] else ...[
                Container(
                  height: 210,
                  decoration: BoxDecoration(
                    border: Border.all(color: palette.border),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: plansAsync.isLoading && plans.isEmpty
                      ? const Center(child: CircularProgressIndicator())
                      : filteredPlans.isEmpty
                      ? const Center(
                          child: Text('No saved workout plans in this category.'),
                        )
                      : RadioGroup<String>(
                          groupValue: _selectedPlanId,
                          onChanged: (v) => setState(() => _selectedPlanId = v),
                          child: ListView(
                            children: [
                              for (final p in filteredPlans)
                                RadioListTile<String>(
                                  dense: true,
                                  value: p.id,
                                  title: Text(p.title),
                                  subtitle: Text(
                                    [
                                      if (p.category.isNotEmpty) p.category,
                                      '${p.exerciseRefs.length} exercises',
                                      '${p.weeks} week${p.weeks == 1 ? '' : 's'}',
                                    ].join(' · '),
                                  ),
                                ),
                              if (ref.read(adminPlansProvider.notifier).hasMore)
                                Center(
                                  child: TextButton(
                                    onPressed: () => ref
                                        .read(adminPlansProvider.notifier)
                                        .loadMore(),
                                    child: const Text('Load more plans'),
                                  ),
                                ),
                            ],
                          ),
                        ),
                ),
              ],
              const SizedBox(height: 14),
              _ScheduleConfigSection(
                enabled: _useSchedule,
                allowDisable: _mode == _AssignSourceMode.byTemplate,
                frequency: _frequency,
                customIntervalController: _customIntervalController,
                durationController: _durationController,
                startDate: _startDate,
                schedule: _currentSchedule,
                onEnabledChanged: (v) => setState(() => _useSchedule = v),
                onFrequencyChanged: (f) => setState(() {
                  _frequency = f;
                  if (f != ScheduleFrequency.custom) {
                    _customIntervalController.text = '${f.defaultInterval}';
                  }
                }),
                onPickStartDate: _pickStartDate,
                onChanged: () => setState(() {}),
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
          onPressed: !canSave
              ? null
              : () {
                  final WorkoutPlan planToAssign;
                  String category = (_selectedCategory ?? '').trim();
                  if (_mode == _AssignSourceMode.byCategory) {
                    final selectedExercises = exercises
                        .where((e) => _pickedExerciseIds.contains(e.id))
                        .toList(growable: false);
                    final title = _titleController.text.trim().isNotEmpty
                        ? _titleController.text.trim()
                        : (category.isNotEmpty
                              ? '$category Workout'
                              : selectedExercises.first.name);
                    if (category.isEmpty &&
                        selectedExercises.isNotEmpty &&
                        selectedExercises.first.muscleGroup.isNotEmpty) {
                      category = selectedExercises.first.muscleGroup;
                    }
                    planToAssign = WorkoutPlan(
                      base: const BaseFields(id: ''),
                      title: title,
                      category: category,
                      weeks: ((_durationDays - 1) ~/ 7) + 1,
                      items: [
                        for (final ex in selectedExercises)
                          PlanItem(
                            exerciseId: ex.id,
                            sets: _exerciseTargets[ex.id]?.sets ?? ex.defaultSets,
                            reps: _exerciseTargets[ex.id]?.reps ?? ex.defaultReps,
                            week: 1,
                            day: 1,
                            dayTitle: category.isNotEmpty ? category : title,
                          ),
                      ],
                    );
                  } else {
                    planToAssign = selectedTemplate!;
                    if (category.isEmpty) category = planToAssign.category;
                  }

                  Navigator.of(context).pop((
                    plan: planToAssign,
                    schedule: _currentSchedule,
                    category: category.isEmpty ? null : category,
                    coachId: selectedCoach?.id,
                    coachName: selectedCoach != null
                        ? _staffLabel(selectedCoach)
                        : null,
                  ));
                },
          child: Text(
            _mode == _AssignSourceMode.byCategory
                ? 'Assign (${_pickedExerciseIds.length})'
                : 'Assign workout',
          ),
        ),
      ],
    );
  }
}

/// Edits repetition frequency and duration on an already-assigned workout.
class EditWorkoutScheduleDialog extends StatefulWidget {
  const EditWorkoutScheduleDialog({super.key, required this.plan});

  final AssignedPlan plan;

  @override
  State<EditWorkoutScheduleDialog> createState() =>
      _EditWorkoutScheduleDialogState();
}

class _EditWorkoutScheduleDialogState extends State<EditWorkoutScheduleDialog> {
  late bool _enabled = widget.plan.schedule != null;
  late ScheduleFrequency _frequency =
      widget.plan.schedule?.frequency ?? ScheduleFrequency.daily;
  late final _customIntervalController = TextEditingController(
    text: '${widget.plan.schedule?.intervalDays ?? 3}',
  );
  late final _durationController = TextEditingController(
    text: '${widget.plan.schedule?.durationDays ?? 30}',
  );
  late DateTime _startDate = istDayStart(
    widget.plan.schedule?.startDate ?? widget.plan.startedAt ?? DateTime.now(),
  );

  @override
  void dispose() {
    _customIntervalController.dispose();
    _durationController.dispose();
    super.dispose();
  }

  WorkoutSchedule? get _currentSchedule {
    if (!_enabled) return null;
    final interval = _frequency != ScheduleFrequency.custom
        ? _frequency.defaultInterval
        : (int.tryParse(_customIntervalController.text.trim()) ?? 2).clamp(1, 90);
    final duration =
        (int.tryParse(_durationController.text.trim()) ?? 30).clamp(1, 365);
    return WorkoutSchedule(
      frequency: _frequency,
      intervalDays: interval,
      durationDays: duration,
      startDate: _startDate,
    );
  }

  Future<void> _pickStartDate() async {
    final initialIst = toIst(_startDate);
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime(initialIst.year, initialIst.month, initialIst.day),
      firstDate: DateTime(2024),
      lastDate: DateTime(2032),
    );
    if (picked == null) return;
    setState(() {
      _startDate = fromIstWallClock(picked.year, picked.month, picked.day);
    });
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('Schedule · ${widget.plan.title}'),
      content: SizedBox(
        width: 560,
        child: _ScheduleConfigSection(
          enabled: _enabled,
          allowDisable: true,
          frequency: _frequency,
          customIntervalController: _customIntervalController,
          durationController: _durationController,
          startDate: _startDate,
          schedule: _currentSchedule,
          onEnabledChanged: (v) => setState(() => _enabled = v),
          onFrequencyChanged: (f) => setState(() {
            _frequency = f;
            if (f != ScheduleFrequency.custom) {
              _customIntervalController.text = '${f.defaultInterval}';
            }
          }),
          onPickStartDate: _pickStartDate,
          onChanged: () => setState(() {}),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop((
            schedule: _currentSchedule,
            clearSchedule: !_enabled,
          )),
          child: const Text('Save schedule'),
        ),
      ],
    );
  }
}

/// Shared repetition picker and live preview of the next 4-5 scheduled dates.
class _ScheduleConfigSection extends StatelessWidget {
  const _ScheduleConfigSection({
    required this.enabled,
    required this.allowDisable,
    required this.frequency,
    required this.customIntervalController,
    required this.durationController,
    required this.startDate,
    required this.schedule,
    required this.onEnabledChanged,
    required this.onFrequencyChanged,
    required this.onPickStartDate,
    required this.onChanged,
  });

  final bool enabled;
  final bool allowDisable;
  final ScheduleFrequency frequency;
  final TextEditingController customIntervalController;
  final TextEditingController durationController;
  final DateTime startDate;
  final WorkoutSchedule? schedule;
  final ValueChanged<bool> onEnabledChanged;
  final ValueChanged<ScheduleFrequency> onFrequencyChanged;
  final VoidCallback onPickStartDate;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final palette = AdminPalette.of(context);
    final previewDates =
        schedule?.nextScheduledDates(from: startDate, limit: 5) ?? const [];

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerLowest,
        border: Border.all(color: palette.border),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              const Icon(Icons.event_repeat_outlined, size: 18),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Repetition & duration schedule',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
              ),
              if (allowDisable)
                Switch(
                  value: enabled,
                  onChanged: onEnabledChanged,
                ),
            ],
          ),
          if (enabled) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final option in ScheduleFrequency.values)
                  ChoiceChip(
                    label: Text(option.shortLabel),
                    selected: frequency == option,
                    onSelected: (_) => onFrequencyChanged(option),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                if (frequency == ScheduleFrequency.custom) ...[
                  Expanded(
                    child: TextField(
                      controller: customIntervalController,
                      onChanged: (_) => onChanged(),
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      decoration: const InputDecoration(
                        labelText: 'Repeat every (days)',
                        isDense: true,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                ],
                Expanded(
                  child: TextField(
                    controller: durationController,
                    onChanged: (_) => onChanged(),
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: const InputDecoration(
                      labelText: 'Duration (days)',
                      hintText: '30 or 60',
                      isDense: true,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                OutlinedButton.icon(
                  onPressed: onPickStartDate,
                  icon: const Icon(Icons.calendar_today_outlined, size: 16),
                  label: Text('Starts ${formatIstDateLong(startDate)}'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              children: [
                for (final days in const [14, 30, 60, 90])
                  ActionChip(
                    label: Text('$days days'),
                    onPressed: () {
                      durationController.text = '$days';
                      onChanged();
                    },
                  ),
              ],
            ),
            if (schedule != null) ...[
              const SizedBox(height: 10),
              Text(
                'Next ${previewDates.length} scheduled dates '
                '(${schedule!.summaryLabel} · ${schedule!.totalSessions} total · '
                'ends ${formatIstDateLong(schedule!.endDate)}):',
                style: Theme.of(context)
                    .textTheme
                    .bodySmall
                    ?.copyWith(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  for (var i = 0; i < previewDates.length; i++)
                    Chip(
                      visualDensity: VisualDensity.compact,
                      label: Text(
                        '${i + 1}. ${formatIstWeekday(previewDates[i]).substring(0, 3)}, '
                        '${formatIstDate(previewDates[i])}',
                      ),
                    ),
                ],
              ),
            ],
          ] else
            Text(
              'Sequential multi-day mode: member unlocks one day at a time in order.',
              style: Theme.of(context)
                  .textTheme
                  .bodySmall
                  ?.copyWith(color: palette.muted),
            ),
        ],
      ),
    );
  }
}

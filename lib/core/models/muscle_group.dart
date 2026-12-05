import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:deepfitness/core/models/base_fields.dart';

/// A muscle group the exercise picker offers.
///
/// Exercises keep `muscleGroup` as their own string, so renaming or
/// deleting a group here never rewrites the library.
class MuscleGroup {
  const MuscleGroup({
    required this.base,
    required this.name,
    this.sortOrder = 0,
  });

  factory MuscleGroup.fromFirestore(
    DocumentSnapshot<Map<String, dynamic>> snapshot,
    SnapshotOptions? _,
  ) {
    final data = snapshot.data() ?? const <String, dynamic>{};
    return MuscleGroup(
      base: BaseFields.fromMap(snapshot.id, data),
      name: (data['name'] as String?) ?? '',
      sortOrder: readInt(data['sortOrder'], 0),
    );
  }

  final BaseFields base;
  final String name;
  final int sortOrder;

  String get id => base.id;
}

/// Groups in picker order: by sort order, then by name.
List<MuscleGroup> sortMuscleGroups(Iterable<MuscleGroup> groups) =>
    [...groups]..sort((a, b) {
      final byOrder = a.sortOrder.compareTo(b.sortOrder);
      return byOrder != 0
          ? byOrder
          : a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });

/// The choices for an exercise's muscle group: the managed list, plus the
/// exercise's current value when the list no longer has it, so opening an
/// old exercise never silently changes what it says.
List<String> muscleGroupChoices(Iterable<MuscleGroup> groups, String current) {
  final names = [for (final group in sortMuscleGroups(groups)) group.name];
  final trimmed = current.trim();
  if (trimmed.isNotEmpty && !names.contains(trimmed)) names.insert(0, trimmed);
  return names;
}

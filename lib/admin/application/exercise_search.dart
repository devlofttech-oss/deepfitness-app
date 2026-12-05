import 'package:deepfitness/core/models/exercise.dart';

/// How many exercises the dashboard loads at once. The library is read
/// whole so search and the muscle filter see every exercise, not one page;
/// the animation pack alone is 832.
const kExerciseLibraryLimit = 3000;

/// The exercises whose name, muscle group or equipment contains every word
/// of [query], in the muscle [group] when one is given. Case is ignored.
List<Exercise> searchExercises(
  Iterable<Exercise> library, {
  String query = '',
  String? group,
}) {
  final words = query
      .toLowerCase()
      .split(RegExp(r'\s+'))
      .where((word) => word.isNotEmpty)
      .toList();
  final wanted = group?.trim().toLowerCase() ?? '';
  return [
    for (final exercise in library)
      if ((wanted.isEmpty ||
              exercise.muscleGroup.trim().toLowerCase() == wanted) &&
          words.every(
            [
              exercise.name,
              exercise.muscleGroup,
              exercise.equipment,
            ].join(' ').toLowerCase().contains,
          ))
        exercise,
  ];
}

/// The muscle groups the library actually uses, sorted, for the filter.
List<String> usedMuscleGroups(Iterable<Exercise> library) {
  final seen = <String, String>{};
  for (final exercise in library) {
    final name = exercise.muscleGroup.trim();
    if (name.isNotEmpty) seen.putIfAbsent(name.toLowerCase(), () => name);
  }
  return seen.values.toList()
    ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
}

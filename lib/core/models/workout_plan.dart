import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:deepfitness/core/models/base_fields.dart';

/// One exercise in a plan template, with the trainer's overrides.
///
/// [sets] and [reps] are null when the plan does not override the library
/// default: plans saved before items existed carry only exercise ids, and
/// the default is resolved against the library at assignment time.
class PlanItem {
  const PlanItem({
    required this.exerciseId,
    this.sets,
    this.reps,
    this.note = '',
  });

  factory PlanItem.fromMap(Map<String, dynamic> data) {
    final sets = data['sets'];
    final reps = data['reps'];
    return PlanItem(
      exerciseId: (data['exerciseId'] as String?) ?? '',
      sets: sets == null ? null : readInt(sets, 0),
      reps: reps == null ? null : readInt(reps, 0),
      note: (data['note'] as String?) ?? '',
    );
  }

  final String exerciseId;
  final int? sets;
  final int? reps;
  final String note;

  Map<String, Object?> toMap(int order) => {
    'exerciseId': exerciseId,
    'order': order,
    'sets': ?sets,
    'reps': ?reps,
    'note': note,
  };
}

/// A reusable plan template, built in the dashboard.
///
/// It holds ordered items pointing into the exercise library. The snapshot
/// onto a member happens at assignment time, not here.
class WorkoutPlan {
  /// Pass [items] for a plan with per-item overrides. A plan given only
  /// [exerciseRefs] gets one item per id with the library defaults.
  WorkoutPlan({
    required this.base,
    required this.title,
    this.description = '',
    List<String> exerciseRefs = const [],
    List<PlanItem>? items,
  }) : items = List.unmodifiable(
         items ?? [for (final id in exerciseRefs) PlanItem(exerciseId: id)],
       );

  /// Reads `items` when present. Plans written before items existed hold
  /// only `exerciseRefs`, and read as items with no overrides.
  factory WorkoutPlan.fromFirestore(
    DocumentSnapshot<Map<String, dynamic>> snapshot,
    SnapshotOptions? _,
  ) {
    return WorkoutPlan.fromMap(
      snapshot.data() ?? const <String, dynamic>{},
      snapshot.id,
    );
  }

  /// Builds a plan from a plain document map, so parsing is testable
  /// without a snapshot.
  factory WorkoutPlan.fromMap(Map<String, dynamic> data, String id) {
    final rawItems = data['items'];
    List<PlanItem>? items;
    if (rawItems is Iterable) {
      final maps = rawItems.whereType<Map<String, dynamic>>().toList();
      // Sorted by `order`, with the stored position breaking ties, so a
      // document missing `order` keeps the array order.
      final positions = List.generate(maps.length, (i) => i)
        ..sort((a, b) {
          final byOrder = readInt(
            maps[a]['order'],
            a,
          ).compareTo(readInt(maps[b]['order'], b));
          return byOrder != 0 ? byOrder : a.compareTo(b);
        });
      items = [
        for (final i in positions)
          if (PlanItem.fromMap(maps[i]) case final item
              when item.exerciseId.isNotEmpty)
            item,
      ];
    }

    return WorkoutPlan(
      base: BaseFields.fromMap(id, data),
      title: (data['title'] as String?) ?? '',
      description: (data['description'] as String?) ?? '',
      exerciseRefs: readStringList(data['exerciseRefs']),
      items: items,
    );
  }

  final BaseFields base;
  final String title;
  final String description;

  /// The exercises, in the order the member works through them.
  final List<PlanItem> items;

  /// Exercise ids in order. Still written, so older builds keep reading
  /// plans saved by this one.
  List<String> get exerciseRefs => [for (final item in items) item.exerciseId];

  String get id => base.id;

  /// `order` is rewritten contiguously from 0 on every save.
  Map<String, Object?> toFirestore() => {
    'title': title,
    'description': description,
    'items': [for (var i = 0; i < items.length; i++) items[i].toMap(i)],
    'exerciseRefs': exerciseRefs,
  };
}

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:deepfitness/core/models/base_fields.dart';

/// A member body-weight entry from the `measurements` collection. Weights are
/// always stored in kg; UI layers convert to lb using the member's unit setting.
class Measurement {
  const Measurement({
    required this.id,
    required this.memberId,
    required this.weightKg,
    required this.measuredAt,
    this.notes,
    required this.base,
  });

  factory Measurement.fromFirestore(
    DocumentSnapshot<Map<String, dynamic>> doc,
    SnapshotOptions? _,
  ) {
    return Measurement.fromMap(doc.id, doc.data() ?? const {});
  }

  factory Measurement.fromMap(String id, Map<String, dynamic> data) {
    final base = BaseFields.fromMap(id, data);
    final weight = readDouble(data['weight'] ?? data['weightKg'], 0);
    return Measurement(
      id: id,
      memberId: data['memberId'] as String? ?? '',
      weightKg: weight,
      measuredAt:
          readTimestamp(data['measuredAt']) ??
          base.createdAt ??
          DateTime.fromMillisecondsSinceEpoch(0),
      notes: data['notes'] as String?,
      base: base,
    );
  }

  final String id;
  final String memberId;
  final double weightKg;
  final DateTime measuredAt;
  final String? notes;
  final BaseFields base;

  /// Change in kg compared to an earlier [previous] measurement.
  double? deltaFrom(Measurement? previous) =>
      previous == null ? null : weightKg - previous.weightKg;
}

/// Private progress photo record from `progress_photos`. Only the Storage object
/// path is stored here; download URLs are resolved on demand for the owner.
class ProgressPhoto {
  const ProgressPhoto({
    required this.id,
    required this.memberId,
    required this.storagePath,
    required this.takenAt,
    this.weightKg,
    this.angle,
    this.note,
    required this.base,
  });

  factory ProgressPhoto.fromFirestore(
    DocumentSnapshot<Map<String, dynamic>> doc,
    SnapshotOptions? _,
  ) {
    return ProgressPhoto.fromMap(doc.id, doc.data() ?? const {});
  }

  factory ProgressPhoto.fromMap(String id, Map<String, dynamic> data) {
    final base = BaseFields.fromMap(id, data);
    final rawWeight = data['weightKg'];
    final parsedWeight = rawWeight == null
        ? null
        : readDouble(rawWeight, double.nan);
    return ProgressPhoto(
      id: id,
      memberId: data['memberId'] as String? ?? '',
      storagePath: data['storagePath'] as String? ?? '',
      takenAt:
          readTimestamp(data['takenAt']) ??
          base.createdAt ??
          DateTime.fromMillisecondsSinceEpoch(0),
      weightKg: parsedWeight != null && !parsedWeight.isNaN
          ? parsedWeight
          : null,
      angle: data['angle'] as String?,
      note: data['note'] as String?,
      base: base,
    );
  }

  final String id;
  final String memberId;
  final String storagePath;
  final DateTime takenAt;
  final double? weightKg;
  final String? angle;
  final String? note;
  final BaseFields base;
}

/// Personal cue or form note saved against an exercise by a member in
/// `exercise_notes/{uid}_{exerciseId}`.
class ExerciseNote {
  const ExerciseNote({
    required this.id,
    required this.memberId,
    required this.exerciseId,
    required this.text,
    this.updatedAt,
  });

  static const int maxLength = 500;

  static String docId(String memberId, String exerciseId) =>
      '${memberId}_$exerciseId';

  factory ExerciseNote.fromFirestore(
    DocumentSnapshot<Map<String, dynamic>> doc,
    SnapshotOptions? _,
  ) {
    return ExerciseNote.fromMap(doc.id, doc.data() ?? const {});
  }

  factory ExerciseNote.fromMap(String id, Map<String, dynamic> data) {
    return ExerciseNote(
      id: id,
      memberId: data['memberId'] as String? ?? '',
      exerciseId: data['exerciseId'] as String? ?? '',
      text: data['text'] as String? ?? '',
      updatedAt: readTimestamp(data['updatedAt']),
    );
  }

  final String id;
  final String memberId;
  final String exerciseId;
  final String text;
  final DateTime? updatedAt;
}

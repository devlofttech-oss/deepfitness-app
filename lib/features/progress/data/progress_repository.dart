import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:deepfitness/core/models/base_fields.dart';
import 'package:deepfitness/core/models/progress_items.dart';
import 'package:deepfitness/core/repositories/base_repository.dart';
import 'package:deepfitness/core/repositories/repository_failure.dart';
import 'package:deepfitness/core/services/storage_service.dart';
import 'package:deepfitness/features/auth/data/member_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final progressRepositoryProvider = Provider<ProgressRepository>(
  (ref) => ProgressRepository(
    ref.watch(firestoreProvider),
    ref.watch(storageServiceProvider),
  ),
);

/// Member-owned weight log (`measurements`), private progress photos
/// (`progress_photos`), and personal exercise notes (`exercise_notes`).
class ProgressRepository extends BaseRepository {
  const ProgressRepository(super.firestore, this._storage);

  final StorageService _storage;

  // ── Weight log (`measurements`) ─────────────────────────────────────────────

  Stream<List<Measurement>> watchMeasurements(String uid, {int limit = 100}) {
    return firestore
        .collection(Collections.measurements)
        .where('memberId', isEqualTo: uid)
        .orderBy('measuredAt', descending: true)
        .limit(limit)
        .snapshots()
        .map(
          (snapshot) => snapshot.docs
              .map((doc) => Measurement.fromFirestore(doc, null))
              .where((entry) => !entry.base.isDeleted)
              .toList(growable: false),
        );
  }

  Future<String> addMeasurement({
    required String uid,
    required double weightKg,
    DateTime? measuredAt,
    String? notes,
  }) {
    return guard(() async {
      final trimmedNotes = notes?.trim();
      final ref = await firestore.collection(Collections.measurements).add({
        'memberId': uid,
        'weight': weightKg,
        'measuredAt': measuredAt != null
            ? Timestamp.fromDate(measuredAt)
            : FieldValue.serverTimestamp(),
        if (trimmedNotes != null && trimmedNotes.isNotEmpty)
          'notes': trimmedNotes,
        ...BaseFields.onCreate(createdBy: uid),
      });
      return ref.id;
    }, operation: 'add_measurement');
  }

  Future<void> deleteMeasurement(String measurementId) {
    return guard(
      () => firestore
          .collection(Collections.measurements)
          .doc(measurementId)
          .delete(),
      operation: 'delete_measurement',
    );
  }

  // ── Progress photos (`progress_photos`) ─────────────────────────────────────

  Stream<List<ProgressPhoto>> watchProgressPhotos(
    String uid, {
    int limit = 60,
  }) {
    return firestore
        .collection(Collections.progressPhotos)
        .where('memberId', isEqualTo: uid)
        .orderBy('takenAt', descending: true)
        .limit(limit)
        .snapshots()
        .map(
          (snapshot) => snapshot.docs
              .map((doc) => ProgressPhoto.fromFirestore(doc, null))
              .where((photo) => !photo.base.isDeleted)
              .toList(growable: false),
        );
  }

  Future<String> addProgressPhoto({
    required String uid,
    required Uint8List bytes,
    DateTime? takenAt,
    double? weightKg,
    String? angle,
    String? note,
  }) async {
    final docRef = firestore.collection(Collections.progressPhotos).doc();
    final storagePath = await _storage.uploadProgressPhoto(
      uid: uid,
      photoId: docRef.id,
      bytes: bytes,
    );
    try {
      final trimmedNote = note?.trim();
      final trimmedAngle = angle?.trim();
      await guard(
        () => docRef.set({
          'memberId': uid,
          'storagePath': storagePath,
          'takenAt': takenAt != null
              ? Timestamp.fromDate(takenAt)
              : FieldValue.serverTimestamp(),
          'weightKg': ?weightKg,
          if (trimmedAngle != null && trimmedAngle.isNotEmpty)
            'angle': trimmedAngle,
          if (trimmedNote != null && trimmedNote.isNotEmpty)
            'note': trimmedNote,
          ...BaseFields.onCreate(createdBy: uid),
        }),
        operation: 'add_progress_photo',
      );
      return docRef.id;
    } catch (_) {
      // Avoid leaving orphaned files in private Storage when the metadata
      // write fails.
      try {
        await _storage.deleteFile(storagePath);
      } catch (_) {}
      rethrow;
    }
  }

  Future<String> getProgressPhotoUrl(String storagePath) =>
      _storage.getDownloadUrl(storagePath);

  Future<void> deleteProgressPhoto(ProgressPhoto photo) async {
    await _storage.deleteFile(photo.storagePath);
    await guard(
      () => firestore
          .collection(Collections.progressPhotos)
          .doc(photo.id)
          .delete(),
      operation: 'delete_progress_photo',
    );
  }

  // ── Personal exercise notes (`exercise_notes`) ──────────────────────────────

  Stream<ExerciseNote?> watchExerciseNote(String uid, String exerciseId) {
    final id = ExerciseNote.docId(uid, exerciseId);
    return firestore
        .collection(Collections.exerciseNotes)
        .doc(id)
        .snapshots()
        .map(
          (snapshot) => snapshot.exists
              ? ExerciseNote.fromFirestore(snapshot, null)
              : null,
        );
  }

  Stream<List<ExerciseNote>> watchExerciseNotes(String uid) {
    return firestore
        .collection(Collections.exerciseNotes)
        .where('memberId', isEqualTo: uid)
        .snapshots()
        .map(
          (snapshot) => snapshot.docs
              .map((doc) => ExerciseNote.fromFirestore(doc, null))
              .toList(growable: false),
        );
  }

  Future<void> saveExerciseNote({
    required String uid,
    required String exerciseId,
    required String text,
  }) {
    final trimmed = text.trim();
    if (trimmed.length > ExerciseNote.maxLength) {
      throw RepositoryFailure.fromFirestore(
        FirebaseException(
          plugin: 'cloud_firestore',
          code: 'invalid-argument',
          message:
              'Exercise notes cannot exceed ${ExerciseNote.maxLength} characters.',
        ),
      );
    }
    return guard(() {
      final ref = firestore
          .collection(Collections.exerciseNotes)
          .doc(ExerciseNote.docId(uid, exerciseId));
      if (trimmed.isEmpty) {
        return ref.delete();
      }
      return ref.set({
        'memberId': uid,
        'exerciseId': exerciseId,
        'text': trimmed,
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    }, operation: 'save_exercise_note');
  }

  Future<void> deleteExerciseNote({
    required String uid,
    required String exerciseId,
  }) {
    return guard(
      () => firestore
          .collection(Collections.exerciseNotes)
          .doc(ExerciseNote.docId(uid, exerciseId))
          .delete(),
      operation: 'delete_exercise_note',
    );
  }
}

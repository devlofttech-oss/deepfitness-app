import 'dart:typed_data';

import 'package:deepfitness/core/repositories/repository_failure.dart';
import 'package:deepfitness/core/utils/image_resizer.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final firebaseStorageProvider = Provider<FirebaseStorage>(
  (ref) => FirebaseStorage.instance,
);

final storageServiceProvider = Provider<StorageService>(
  (ref) => StorageService(ref.watch(firebaseStorageProvider)),
);

/// Largest compressed image the dashboard may store.
///
/// The storage rules use the same ceiling. A phone photo is resized first;
/// this rejects only what is still over the limit after that.
const int kMaxContentUploadBytes = 2 * 1024 * 1024;

/// Cloud Storage uploads. Every image is resized here rather than at the
/// call site, so no screen can skip the step.
class StorageService {
  const StorageService(this._storage);

  final FirebaseStorage _storage;

  /// Uploads an image for an exercise, an event, or a class.
  ///
  /// The bytes stored are a JPEG no wider than 1024 px, and never over
  /// [kMaxContentUploadBytes]. The original file is not uploaded.
  Future<String> uploadContentImage({
    required String folder,
    required String id,
    required Uint8List bytes,
  }) async {
    try {
      final resized = await resizeForUpload(bytes);
      if (resized.lengthInBytes > kMaxContentUploadBytes) {
        throw const RepositoryFailure(
          FailureKind.invalidInput,
          'That image is still over 2 MB after compression. Choose a smaller picture.',
        );
      }
      final ref = _storage.ref(
        '$folder/$id/${DateTime.now().millisecondsSinceEpoch}.jpg',
      );
      await ref.putData(resized, SettableMetadata(contentType: 'image/jpeg'));
      return await ref.getDownloadURL();
    } on FirebaseException catch (error) {
      throw RepositoryFailure.fromFirestore(error);
    }
  }

  /// Uploads a member's profile photo and returns its download URL.
  ///
  /// The path matches the storage rules, which allow a member to write
  /// only under their own uid.
  Future<String> uploadProfilePhoto({
    required String uid,
    required Uint8List bytes,
  }) async {
    try {
      final resized = await resizeForUpload(bytes);
      final ref = _storage.ref('members/$uid/profile/avatar.jpg');
      await ref.putData(resized, SettableMetadata(contentType: 'image/jpeg'));
      return await ref.getDownloadURL();
    } on FirebaseException catch (error) {
      throw RepositoryFailure.fromFirestore(error);
    }
  }

  /// Uploads a private progress photo under `members/$uid/progress/$photoId.jpg`
  /// and returns the storage path (never a long-lived public token URL).
  Future<String> uploadProgressPhoto({
    required String uid,
    required String photoId,
    required Uint8List bytes,
  }) async {
    try {
      final resized = await resizeForUpload(bytes);
      final storagePath = 'members/$uid/progress/$photoId.jpg';
      final ref = _storage.ref(storagePath);
      await ref.putData(resized, SettableMetadata(contentType: 'image/jpeg'));
      return storagePath;
    } on FirebaseException catch (error) {
      throw RepositoryFailure.fromFirestore(error);
    }
  }

  /// Resolves a signed download URL for an owner-only Storage object path.
  Future<String> getDownloadUrl(String storagePath) async {
    try {
      return await _storage.ref(storagePath).getDownloadURL();
    } on FirebaseException catch (error) {
      throw RepositoryFailure.fromFirestore(error);
    }
  }

  /// Deletes an object at [storagePath], ignoring missing-object errors so
  /// metadata cleanup can still complete if the file was already removed.
  Future<void> deleteFile(String storagePath) async {
    try {
      await _storage.ref(storagePath).delete();
    } on FirebaseException catch (error) {
      if (error.code == 'object-not-found') return;
      throw RepositoryFailure.fromFirestore(error);
    }
  }
}

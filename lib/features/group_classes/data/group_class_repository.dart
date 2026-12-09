import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:deepfitness/core/models/base_fields.dart';
import 'package:deepfitness/core/models/group_class.dart';
import 'package:deepfitness/core/repositories/base_repository.dart';
import 'package:deepfitness/features/auth/data/member_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final groupClassRepositoryProvider = Provider<GroupClassRepository>(
  (ref) => GroupClassRepository(ref.watch(firestoreProvider)),
);

/// The on-demand class library.
class GroupClassRepository extends BaseRepository {
  const GroupClassRepository(super.firestore);

  /// Watches all non-deleted on-demand classes ordered by title.
  Stream<List<GroupClass>> watchClasses() {
    return notDeleted(firestore.collection(Collections.groupClasses))
        .orderBy('title')
        .snapshots()
        .map(
          (snapshot) => snapshot.docs
              .map((doc) => GroupClass.fromFirestore(doc, null))
              .where((item) => !item.base.isDeleted)
              .toList(growable: false),
        );
  }

  /// Watches this member's bookmarked class ids, newest saved first.
  Stream<List<SavedVideo>> watchSavedVideos(String memberId) {
    return firestore
        .collection(Collections.savedVideos)
        .where('memberId', isEqualTo: memberId)
        .snapshots()
        .map((snapshot) {
          final items = snapshot.docs
              .map((doc) => SavedVideo.fromFirestore(doc, null))
              .toList(growable: false);
          items.sort((a, b) {
            final at = a.savedAt, bt = b.savedAt;
            if (at == null && bt == null) return 0;
            if (at == null || bt == null) return at == null ? 1 : -1;
            return bt.compareTo(at);
          });
          return items;
        });
  }

  /// Saves or removes a bookmark for [classId].
  Future<void> toggleSavedVideo({
    required String memberId,
    required String classId,
    required bool save,
  }) {
    return guard(() {
      final ref = firestore
          .collection(Collections.savedVideos)
          .doc(SavedVideo.docId(memberId, classId));
      if (!save) return ref.delete();
      return ref.set({
        'memberId': memberId,
        'classId': classId,
        'savedAt': FieldValue.serverTimestamp(),
        ...BaseFields.onCreate(createdBy: memberId),
      });
    }, operation: 'toggle_saved_video');
  }

  /// Watches playback progress for every video this member started, keyed by
  /// `classId`.
  Stream<Map<String, VideoProgress>> watchVideoProgress(String memberId) {
    return firestore
        .collection(Collections.videoProgress)
        .where('memberId', isEqualTo: memberId)
        .snapshots()
        .map((snapshot) {
          final progress = <String, VideoProgress>{};
          for (final doc in snapshot.docs) {
            final item = VideoProgress.fromFirestore(doc, null);
            if (item.classId.isNotEmpty) {
              progress[item.classId] = item;
            }
          }
          return progress;
        });
  }

  /// Persists resume-watching progress for [classId].
  Future<void> saveVideoProgress({
    required String memberId,
    required String classId,
    required double fraction,
    int positionSeconds = 0,
    int durationSeconds = 0,
  }) {
    return guard(() {
      final clamped = fraction.clamp(0.0, 1.0).toDouble();
      return firestore
          .collection(Collections.videoProgress)
          .doc(VideoProgress.docId(memberId, classId))
          .set({
            'memberId': memberId,
            'classId': classId,
            'fraction': clamped,
            'positionSeconds': positionSeconds,
            'durationSeconds': durationSeconds,
            'updatedAt': FieldValue.serverTimestamp(),
          }, SetOptions(merge: true));
    }, operation: 'save_video_progress');
  }

  /// One class, for a deep link into the detail screen where the list
  /// has not been loaded.
  Future<GroupClass?> find(String id) {
    return guard(() async {
      final snapshot = await firestore
          .collection(Collections.groupClasses)
          .doc(id)
          .get();
      if (!snapshot.exists) return null;
      final groupClass = GroupClass.fromFirestore(snapshot, null);
      return groupClass.base.isDeleted ? null : groupClass;
    });
  }

  Future<Page<GroupClass>> list({
    int limit = 20,
    DocumentSnapshot<Map<String, dynamic>>? startAfter,
  }) {
    return paginate<GroupClass>(
      notDeleted(firestore.collection(Collections.groupClasses))
          .orderBy('title'),
      map: (doc) => GroupClass.fromFirestore(doc, null),
      limit: limit,
      startAfter: startAfter,
    );
  }

  /// Files a broken-video report, once per member per class.
  ///
  /// The id is `${classId}_${memberId}` and the rules allow create only, so
  /// a second tap would be refused; it is read first and a report already
  /// there counts as done. Returns false when it was already filed.
  Future<bool> reportBrokenVideo({
    required GroupClass groupClass,
    required String memberId,
  }) {
    return guard(() async {
      final ref = firestore
          .collection(Collections.videoReports)
          .doc('${groupClass.id}_$memberId');
      if ((await ref.get()).exists) return false;

      await ref.set({
        'classId': groupClass.id,
        'memberId': memberId,
        'videoId': groupClass.videoId,
        'provider': groupClass.videoProvider.name,
        ...BaseFields.onCreate(createdBy: memberId),
      });
      return true;
    });
  }
}

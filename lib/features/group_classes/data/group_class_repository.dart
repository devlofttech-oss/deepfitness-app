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
      notDeleted(
        firestore.collection(Collections.groupClasses),
      ).orderBy('title'),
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

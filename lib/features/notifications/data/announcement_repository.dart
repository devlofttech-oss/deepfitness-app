import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:deepfitness/core/models/announcement.dart';
import 'package:deepfitness/core/models/app_notification.dart';
import 'package:deepfitness/core/repositories/base_repository.dart';
import 'package:deepfitness/features/auth/data/member_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final announcementRepositoryProvider = Provider<AnnouncementRepository>(
  (ref) => AnnouncementRepository(ref.watch(firestoreProvider)),
);

/// The announcements a member can see.
class AnnouncementRepository extends BaseRepository {
  const AnnouncementRepository(super.firestore);

  /// Announcements for this member, newest first.
  ///
  /// `audience` is matched against 'all' and 'members' together, because
  /// a broadcast sent to everyone and one sent to the member segment
  /// should both appear in the same list.
  Future<Page<Announcement>> list({
    int limit = 20,
    DocumentSnapshot<Map<String, dynamic>>? startAfter,
    List<String> audiences = const ['all', 'members'],
  }) {
    return paginate<Announcement>(
      firestore
          .collection(Collections.announcements)
          .where('audience', whereIn: audiences)
          .orderBy('sentAt', descending: true),
      map: (doc) => Announcement.fromFirestore(doc, null),
      limit: limit,
      startAfter: startAfter,
    );
  }

  /// The most inbox rows the app loads, and so the badge's ceiling.
  static const inboxLimit = 50;

  /// The member's own inbox, newest first, live.
  Stream<List<AppNotification>> watchMine(String memberId) {
    return firestore
        .collection(Collections.notifications)
        .where('memberId', isEqualTo: memberId)
        .orderBy('createdAt', descending: true)
        .limit(inboxLimit)
        .snapshots()
        .map(
          (snapshot) => snapshot.docs
              .map((doc) => AppNotification.fromFirestore(doc, null))
              .toList(growable: false),
        );
  }

  /// Only unread inbox rows (`readAt == null`) for the Unread tab, newest
  /// first via the `(memberId ASC, readAt ASC, createdAt DESC)` index.
  Stream<List<AppNotification>> watchUnread(String memberId) {
    return firestore
        .collection(Collections.notifications)
        .where('memberId', isEqualTo: memberId)
        .where('readAt', isNull: true)
        .orderBy('createdAt', descending: true)
        .limit(inboxLimit)
        .snapshots()
        .map(
          (snapshot) => snapshot.docs
              .map((doc) => AppNotification.fromFirestore(doc, null))
              .toList(growable: false),
        );
  }

  /// Marks one row read. Only `readAt` and `updatedAt` change, which is
  /// all the rules let a member write.
  Future<void> markRead(String notificationId) {
    return guard(() async {
      await firestore
          .collection(Collections.notifications)
          .doc(notificationId)
          .update({
            'readAt': FieldValue.serverTimestamp(),
            'updatedAt': FieldValue.serverTimestamp(),
          });
    });
  }
}

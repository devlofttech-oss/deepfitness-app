import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:deepfitness/core/models/base_fields.dart';
import 'package:deepfitness/core/models/gym_info.dart';
import 'package:deepfitness/core/repositories/base_repository.dart';
import 'package:deepfitness/core/repositories/repository_failure.dart';
import 'package:deepfitness/features/auth/data/member_repository.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final infoRepositoryProvider = Provider<InfoRepository>(
  (ref) => InfoRepository(ref.watch(firestoreProvider)),
);

/// Reads gym hours, location, FAQs (`config/gym`, `config/faq`), public trainer
/// cards (`staff_directory`), and submits member `feedback`.
class InfoRepository extends BaseRepository {
  const InfoRepository(super.firestore);

  static const int maxFeedbackLength = 2000;

  Stream<GymInfo> watchGymInfo() {
    return firestore
        .collection(Collections.config)
        .doc('gym')
        .snapshots()
        .map(
          (snapshot) => snapshot.exists
              ? GymInfo.fromFirestore(snapshot, null)
              : const GymInfo(),
        );
  }

  /// The picture on the member home card, or null when none is set.
  Stream<String?> watchHomeBanner() {
    return firestore.collection(Collections.config).doc('app').snapshots().map(
      (snapshot) {
        final url = snapshot.data()?['homeBannerUrl'];
        if (url is! String) return null;
        final trimmed = url.trim();
        return trimmed.isEmpty ? null : trimmed;
      },
    );
  }

  Stream<List<FaqItem>> watchFaqs() {
    return firestore
        .collection(Collections.config)
        .doc('faq')
        .snapshots()
        .map(
          (snapshot) => snapshot.exists
              ? FaqItem.listFromMap(snapshot.data() ?? const {})
              : const <FaqItem>[],
        );
  }

  Stream<StaffMember?> watchStaffMember(String staffId) {
    if (staffId.isEmpty) return Stream.value(null);
    return firestore
        .collection(Collections.staffDirectory)
        .doc(staffId)
        .snapshots()
        .map(
          (snapshot) => snapshot.exists
              ? StaffMember.fromFirestore(snapshot, null)
              : null,
        );
  }

  Stream<List<StaffMember>> watchStaffDirectory() {
    return firestore
        .collection(Collections.staffDirectory)
        .orderBy('name')
        .snapshots()
        .map(
          (snapshot) => snapshot.docs
              .map((doc) => StaffMember.fromFirestore(doc, null))
              .toList(growable: false),
        );
  }

  Future<String> submitFeedback({
    required String memberId,
    required FeedbackCategory category,
    required int rating,
    required String message,
    required bool contactOk,
    String? appVersion,
    String? platform,
  }) {
    final trimmed = message.trim();
    if (rating < 1 || rating > 5) {
      throw RepositoryFailure.fromFirestore(
        FirebaseException(
          plugin: 'cloud_firestore',
          code: 'invalid-argument',
          message: 'Rating must be between 1 and 5.',
        ),
      );
    }
    if (trimmed.isEmpty || trimmed.length > maxFeedbackLength) {
      throw RepositoryFailure.fromFirestore(
        FirebaseException(
          plugin: 'cloud_firestore',
          code: 'invalid-argument',
          message:
              'Feedback message must be 1 to $maxFeedbackLength characters.',
        ),
      );
    }

    return guard(() async {
      final ref = await firestore.collection(Collections.feedback).add({
        'memberId': memberId,
        'category': category.name,
        'rating': rating,
        'message': trimmed,
        'contactOk': contactOk,
        if (appVersion != null && appVersion.isNotEmpty)
          'appVersion': appVersion,
        'platform': platform ?? (kIsWeb ? 'web' : defaultTargetPlatform.name),
        ...BaseFields.onCreate(createdBy: memberId),
      });
      return ref.id;
    }, operation: 'submit_feedback');
  }
}

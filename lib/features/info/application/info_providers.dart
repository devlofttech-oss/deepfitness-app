import 'package:deepfitness/core/models/gym_info.dart';
import 'package:deepfitness/features/info/data/info_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Live gym info document (`config/gym`) containing hours, address, map, and
/// front desk contact info.
final gymInfoProvider = StreamProvider<GymInfo>((ref) {
  return ref.watch(infoRepositoryProvider).watchGymInfo();
});

/// Picture for the member home card (`config/app.homeBannerUrl`).
/// Null means the built-in card.
final homeBannerProvider = StreamProvider<String?>((ref) {
  return ref.watch(infoRepositoryProvider).watchHomeBanner();
});

/// Live FAQ entries (`config/faq`) ordered by display priority.
final faqsProvider = StreamProvider<List<FaqItem>>((ref) {
  return ref.watch(infoRepositoryProvider).watchFaqs();
});

/// Public trainer profile from `staff_directory/{staffId}`.
final staffMemberProvider = StreamProvider.family<StaffMember?, String>((
  ref,
  staffId,
) {
  if (staffId.trim().isEmpty) return Stream.value(null);
  return ref.watch(infoRepositoryProvider).watchStaffMember(staffId);
});

/// Full public staff directory (`staff_directory`).
final staffDirectoryProvider = StreamProvider<List<StaffMember>>((ref) {
  return ref.watch(infoRepositoryProvider).watchStaffDirectory();
});

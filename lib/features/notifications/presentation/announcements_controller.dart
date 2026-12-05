import 'package:deepfitness/core/models/announcement.dart';
import 'package:deepfitness/core/models/app_notification.dart';
import 'package:deepfitness/core/repositories/base_repository.dart';
import 'package:deepfitness/features/auth/application/auth_controller.dart';
import 'package:deepfitness/features/notifications/data/announcement_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final announcementsProvider =
    AsyncNotifierProvider<AnnouncementsController, List<Announcement>>(
      AnnouncementsController.new,
    );

class AnnouncementsController extends AsyncNotifier<List<Announcement>> {
  Page<Announcement>? _lastPage;

  @override
  Future<List<Announcement>> build() async {
    final page = await ref.watch(announcementRepositoryProvider).list();
    _lastPage = page;
    return page.items;
  }

  Future<void> loadMore() async {
    final cursor = _lastPage;
    if (cursor == null || !cursor.hasMore || state.isLoading) return;

    final current = state.value ?? const <Announcement>[];
    final next = await ref
        .read(announcementRepositoryProvider)
        .list(startAfter: cursor.lastDocument);

    _lastPage = next;
    state = AsyncData([...current, ...next.items]);
  }
}

/// The signed-in member's own inbox, live, newest first.
final myNotificationsProvider = StreamProvider<List<AppNotification>>((ref) {
  final memberId = ref.watch(authControllerProvider).value?.member?.id;
  if (memberId == null) return Stream.value(const []);
  return ref.watch(announcementRepositoryProvider).watchMine(memberId);
});

/// Unread rows in the loaded inbox page, for the bell's badge.
final unreadNotificationsProvider = Provider<int>(
  (ref) => unreadCount(ref.watch(myNotificationsProvider).value ?? const []),
);

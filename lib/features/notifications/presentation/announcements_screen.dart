import 'package:deepfitness/app/colors.dart';
import 'package:deepfitness/core/models/announcement.dart';
import 'package:deepfitness/core/models/app_notification.dart';
import 'package:deepfitness/core/widgets/df_card.dart';
import 'package:deepfitness/core/widgets/df_chrome.dart';
import 'package:deepfitness/features/notifications/data/announcement_repository.dart';
import 'package:deepfitness/features/notifications/presentation/announcements_controller.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// Everything the gym has sent.
///
/// Two sources: the member's own inbox (bookings, reminders, messages to a
/// group they are in), and the gym-wide notices every member sees. A push
/// that was swiped away or held back by the toggle is still here.
class AnnouncementsScreen extends ConsumerWidget {
  const AnnouncementsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mine = ref.watch(myNotificationsProvider);
    final announcements = ref.watch(announcementsProvider);

    final personal = mine.value ?? const <AppNotification>[];
    final broadcast = announcements.value ?? const <Announcement>[];
    final loading = mine.isLoading || announcements.isLoading;
    final failed = mine.hasError && announcements.hasError;

    Widget body;
    if (loading && personal.isEmpty && broadcast.isEmpty) {
      body = const Center(child: CircularProgressIndicator());
    } else if (failed) {
      body = const DfMessage(
        icon: Icons.wifi_off,
        title: 'Could not load notices',
        body: 'Check your connection and try again.',
      );
    } else if (personal.isEmpty && broadcast.isEmpty) {
      body = const DfMessage(
        icon: Icons.campaign_outlined,
        title: 'Nothing from the gym yet',
        body: 'Announcements and reminders arrive here.',
      );
    } else {
      body = RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(announcementsProvider);
          ref.invalidate(myNotificationsProvider);
        },
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            if (personal.isNotEmpty) ...[
              const _SectionLabel('FOR YOU'),
              for (final row in personal) ...[
                _NotificationCard(notification: row),
                const SizedBox(height: 12),
              ],
              const SizedBox(height: 12),
            ],
            if (broadcast.isNotEmpty) ...[
              const _SectionLabel('FROM THE GYM'),
              for (final announcement in broadcast) ...[
                _AnnouncementCard(announcement: announcement),
                const SizedBox(height: 12),
              ],
            ],
          ],
        ),
      );
    }

    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: AppBar(title: const DfBrandTitle('NOTICES')),
      body: SafeArea(child: body),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Text(
        text,
        style: Theme.of(context).textTheme.labelLarge?.copyWith(
          color: AppColors.onSurfaceVariant,
          letterSpacing: 1.2,
        ),
      ),
    );
  }
}

String _date(DateTime value) => '${value.day}/${value.month}/${value.year}';

/// One inbox row. Tapping marks it read and opens what it is about.
class _NotificationCard extends ConsumerWidget {
  const _NotificationCard({required this.notification});

  final AppNotification notification;

  Future<void> _open(BuildContext context, WidgetRef ref) async {
    if (notification.isUnread) {
      // Not awaited before navigating: a slow write must not hold the
      // member on this screen, and a failed one only leaves the dot.
      ref
          .read(announcementRepositoryProvider)
          .markRead(notification.id)
          .catchError((Object _) {});
    }
    if (notification.route != '/notices') context.go(notification.route);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final created = notification.createdAt;
    final unread = notification.isUnread;

    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: () => _open(context, ref),
      child: DfCard(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 6, right: 12),
              child: Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: unread
                      ? AppColors.primaryContainer
                      : Colors.transparent,
                ),
              ),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    notification.title,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: unread ? FontWeight.w700 : FontWeight.w500,
                    ),
                  ),
                  if (created != null) ...[
                    const SizedBox(height: 4),
                    Text(
                      _date(created),
                      style: TextStyle(
                        color: AppColors.onSurfaceVariant,
                        fontSize: 12,
                      ),
                    ),
                  ],
                  if (notification.body.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Text(notification.body),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AnnouncementCard extends StatelessWidget {
  const _AnnouncementCard({required this.announcement});

  final Announcement announcement;

  @override
  Widget build(BuildContext context) {
    final sent = announcement.sentAt;

    return DfCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            announcement.title.toUpperCase(),
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          if (sent != null) ...[
            const SizedBox(height: 4),
            Text(
              _date(sent),
              style: TextStyle(color: AppColors.onSurfaceVariant, fontSize: 12),
            ),
          ],
          if (announcement.body.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(announcement.body),
          ],
        ],
      ),
    );
  }
}

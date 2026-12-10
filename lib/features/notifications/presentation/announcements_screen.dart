import 'package:deepfitness/app/v2_theme.dart';
import 'package:deepfitness/core/models/announcement.dart';
import 'package:deepfitness/core/models/app_notification.dart';
import 'package:deepfitness/core/utils/ist_time.dart';
import 'package:deepfitness/core/widgets/v2/v2_kit.dart';
import 'package:deepfitness/features/auth/application/auth_controller.dart';
import 'package:deepfitness/features/notifications/data/announcement_repository.dart';
import 'package:deepfitness/features/notifications/presentation/announcements_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// Notifications & gym announcements with `ALL` and `UNREAD` tabs.
class AnnouncementsScreen extends ConsumerStatefulWidget {
  const AnnouncementsScreen({super.key});

  @override
  ConsumerState<AnnouncementsScreen> createState() =>
      _AnnouncementsScreenState();
}

class _AnnouncementsScreenState extends ConsumerState<AnnouncementsScreen> {
  int _segment = 0;

  @override
  Widget build(BuildContext context) {
    final p = context.df;
    final allMine = ref.watch(myNotificationsProvider);
    final unreadMine = ref.watch(unreadNotificationsStreamProvider);
    final announcements = ref.watch(announcementsProvider);

    final personalAll = allMine.value ?? const <AppNotification>[];
    final personalUnread =
        unreadMine.value ??
        personalAll.where((n) => n.isUnread).toList(growable: false);
    final broadcast = announcements.value ?? const <Announcement>[];

    // One inbox, newest first: the member's own notifications and the gym's
    // announcements side by side. Announcements have no per-member read
    // state, so they only appear under ALL, and always as read.
    final rows = _segment == 0
        ? _mergeByTime(personalAll, broadcast)
        : [for (final n in personalUnread) _InboxRow.personal(n)];
    final isLoading =
        rows.isEmpty &&
        (_segment == 0
            ? allMine.isLoading || announcements.isLoading
            : unreadMine.isLoading);

    return DfScreen(
      header: DfTopBar(
        title: 'NOTIFICATIONS',
        subtitle: '${personalUnread.length} unread',
        action: IconSquareButton(
          icon: Icons.settings_outlined,
          semanticLabel: 'Notification settings',
          onPressed: () => context.push('/settings'),
        ),
      ),
      bottomNav: DfBottomNav(
        current: NavTab.home,
        profilePhotoUrl: ref.watch(
          authControllerProvider.select((a) => a.value?.member?.photoUrl),
        ),
        profileName: ref.watch(
          authControllerProvider.select((a) => a.value?.member?.name),
        ),
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SegmentedControl(
            items: const ['ALL', 'UNREAD'],
            selectedIndex: _segment,
            height: 40,
            onChanged: (i) => setState(() => _segment = i),
          ),
          const SizedBox(height: 14),
          if (isLoading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 48),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (rows.isEmpty)
            DfCard(
              padding: const EdgeInsets.all(22),
              child: Column(
                children: [
                  Icon(
                    Icons.notifications_none_rounded,
                    size: 32,
                    color: p.textDim,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    _segment == 1
                        ? 'ALL CAUGHT UP'
                        : 'NOTHING FROM THE GYM YET',
                    style: DfText.h4(color: p.text),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _segment == 1
                        ? 'You have no unread notifications right now.'
                        : 'Class alerts, plan updates, and announcements land here.',
                    textAlign: TextAlign.center,
                    style: DfText.meta(color: p.textMuted),
                  ),
                ],
              ),
            )
          else
            for (final row in rows) ...[
              row.notification != null
                  ? _NotificationRow(item: row.notification!)
                  : _AnnouncementRow(announcement: row.announcement!),
              const SizedBox(height: 9),
            ],
        ],
      ),
    );
  }
}

/// One row of the merged inbox: either a personal notification or a gym
/// announcement.
class _InboxRow {
  const _InboxRow.personal(AppNotification this.notification)
    : announcement = null;
  const _InboxRow.broadcast(Announcement this.announcement)
    : notification = null;

  final AppNotification? notification;
  final Announcement? announcement;

  DateTime? get at => notification?.createdAt ?? announcement?.sentAt;
}

/// Newest first. A row whose server timestamp has not landed yet is the
/// newest thing there is, so it sorts to the top.
List<_InboxRow> _mergeByTime(
  List<AppNotification> personal,
  List<Announcement> broadcast,
) {
  final rows = [
    for (final n in personal) _InboxRow.personal(n),
    for (final a in broadcast) _InboxRow.broadcast(a),
  ];
  rows.sort((a, b) {
    final x = a.at;
    final y = b.at;
    if (x == null && y == null) return 0;
    if (x == null) return -1;
    if (y == null) return 1;
    return y.compareTo(x);
  });
  return rows;
}

class _NotificationRow extends ConsumerWidget {
  const _NotificationRow({required this.item});

  final AppNotification item;

  IconData get _icon {
    final t = item.type;
    if (t.contains('booking') || t.contains('class') || t.contains('session')) {
      return Icons.groups_outlined;
    }
    if (t.contains('plan') || t.contains('skip')) {
      return Icons.fitness_center_rounded;
    }
    if (t.contains('event')) {
      return Icons.confirmation_number_outlined;
    }
    if (t.contains('badge') || t.contains('personal_best')) {
      return Icons.workspace_premium_outlined;
    }
    return Icons.notifications_none_rounded;
  }

  void _open(BuildContext context, WidgetRef ref) {
    if (item.isUnread) {
      ref
          .read(announcementRepositoryProvider)
          .markRead(item.id)
          .catchError((Object _) {});
    }
    final route = item.route;
    if (route == '/notices' || route == '/notifications') return;
    const tabRoutes = {
      '/',
      '/plan',
      '/classes',
      '/reports',
      '/progress',
      '/profile',
    };
    if (tabRoutes.contains(route)) {
      context.go(route);
    } else {
      context.push(route);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.df;
    final unread = item.isUnread;
    final created = item.createdAt;
    final when = created == null ? '' : formatIstRelative(created);

    return Material(
      color: unread ? p.purple.withValues(alpha: 0.10) : p.surfaceMuted,
      borderRadius: BorderRadius.circular(15),
      child: InkWell(
        onTap: () => _open(context, ref),
        borderRadius: BorderRadius.circular(15),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 13),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(15),
            border: Border.all(
              color: unread ? p.purple.withValues(alpha: 0.45) : p.borderFaint,
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: unread ? p.yellow : p.iconTileBg,
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(
                  _icon,
                  size: 18,
                  color: unread ? p.buttonFg : p.iconTileFg,
                ),
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      item.title,
                      style: DfText.label(
                        color: unread ? p.text : p.textChipMuted,
                      ).copyWith(fontWeight: FontWeight.w700),
                    ),
                    if (item.body.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(
                        item.body,
                        style: DfText.meta(color: p.textMuted, size: 12),
                      ),
                    ],
                    if (when.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(
                        when,
                        style: DfText.eyebrow(
                          color: p.textDim,
                          size: 10.5,
                        ).copyWith(letterSpacing: 0),
                      ),
                    ],
                  ],
                ),
              ),
              if (unread) ...[
                const SizedBox(width: 10),
                Container(
                  width: 9,
                  height: 9,
                  margin: const EdgeInsets.only(top: 5),
                  decoration: BoxDecoration(
                    color: p.yellow,
                    shape: BoxShape.circle,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _AnnouncementRow extends StatelessWidget {
  const _AnnouncementRow({required this.announcement});

  final Announcement announcement;

  @override
  Widget build(BuildContext context) {
    final p = context.df;
    final sent = announcement.sentAt;
    return DfCard(
      padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 13),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: p.iconTileBg,
              borderRadius: BorderRadius.circular(11),
            ),
            child: Icon(Icons.campaign_outlined, size: 18, color: p.iconTileFg),
          ),
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  announcement.title,
                  style: DfText.label(color: p.textChipMuted)
                      .copyWith(fontWeight: FontWeight.w700),
                ),
                if (announcement.body.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(
                    announcement.body,
                    style: DfText.meta(color: p.textMuted, size: 12),
                  ),
                ],
                if (sent != null) ...[
                  const SizedBox(height: 6),
                  Text(
                    formatIstRelative(sent),
                    style: DfText.eyebrow(
                      color: p.textDim,
                      size: 10.5,
                    ).copyWith(letterSpacing: 0),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

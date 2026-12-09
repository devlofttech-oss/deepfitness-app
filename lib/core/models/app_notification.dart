import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:deepfitness/core/models/base_fields.dart';

/// One row in a member's own inbox: a copy of something the gym told them.
///
/// Written by the functions with the Admin SDK whenever a push is decided
/// for this member, even if the push itself was held back by the
/// notifications toggle. The member may only mark it read.
class AppNotification {
  const AppNotification({
    required this.base,
    required this.memberId,
    required this.title,
    this.body = '',
    this.type = 'general',
    this.category = 'general',
    this.route = '/notices',
    this.essential = false,
    this.readAt,
    this.createdAt,
  });

  factory AppNotification.fromFirestore(
    DocumentSnapshot<Map<String, dynamic>> snapshot,
    SnapshotOptions? _,
  ) => AppNotification.fromMap(snapshot.data() ?? const {}, snapshot.id);

  factory AppNotification.fromMap(Map<String, dynamic> data, String id) {
    final route = data['route'];
    final essential = data['essential'] == true;
    final category =
        (data['category'] as String?) ?? (essential ? 'essential' : 'general');
    return AppNotification(
      base: BaseFields.fromMap(id, data),
      memberId: (data['memberId'] as String?) ?? '',
      title: (data['title'] as String?) ?? '',
      body: (data['body'] as String?) ?? '',
      type: (data['type'] as String?) ?? 'general',
      category: category,
      // Only an in-app path is followed; anything else opens the list.
      route: route is String && route.startsWith('/') ? route : '/notices',
      essential: essential,
      readAt: readTimestamp(data['readAt']),
      createdAt: readTimestamp(data['createdAt']),
    );
  }

  final BaseFields base;
  final String memberId;
  final String title;
  final String body;
  final String type;
  final String category;
  final String route;
  final bool essential;
  final DateTime? readAt;
  final DateTime? createdAt;

  String get id => base.id;

  bool get isUnread => readAt == null;
}

/// Unread rows in a loaded page, for the badge. The page is capped, so
/// the badge never claims more than it can show.
int unreadCount(Iterable<AppNotification> rows) =>
    rows.where((row) => row.isUnread).length;

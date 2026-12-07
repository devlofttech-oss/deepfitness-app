import 'package:deepfitness/admin/application/admin_controllers.dart';
import 'package:deepfitness/admin/presentation/admin_shell.dart';
import 'package:deepfitness/admin/presentation/admin_ui.dart';
import 'package:deepfitness/core/models/class_session.dart';
import 'package:deepfitness/core/models/event.dart';
import 'package:deepfitness/core/models/group_class.dart';
import 'package:deepfitness/features/events/presentation/events_controller.dart';
import 'package:deepfitness/features/group_classes/presentation/classes_controller.dart';
import 'package:deepfitness/admin/data/admin_repository.dart';
import 'package:deepfitness/core/utils/ist_time.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Who an announcement goes to, as the dashboard offers it.
enum AnnouncementAudience {
  all('all', 'Everyone', 'every signed-in phone, and the notices list'),
  active('active', 'Active members', 'every member whose membership is live'),
  lapsed('lapsed', 'Lapsed members', 'every member whose membership lapsed'),
  session('session', 'Booked on a session', 'everyone booked on one session'),
  event('event', 'Going to an event', 'everyone who said they are going'),
  manual('manual', 'Pick members', 'the members you pick');

  const AnnouncementAudience(this.wire, this.label, this.reaches);

  /// The value the callable takes.
  final String wire;
  final String label;

  /// Finishes "This pushes … to ___".
  final String reaches;
}

/// The most members a hand-picked send may name; the callable enforces it.
const kMaxManualRecipients = 200;

/// Compose and send a broadcast.
class AdminAnnouncementsScreen extends ConsumerStatefulWidget {
  const AdminAnnouncementsScreen({super.key});

  @override
  ConsumerState<AdminAnnouncementsScreen> createState() =>
      _AdminAnnouncementsScreenState();
}

class _AdminAnnouncementsScreenState
    extends ConsumerState<AdminAnnouncementsScreen> {
  final _title = TextEditingController();
  final _body = TextEditingController();
  AnnouncementAudience _audience = AnnouncementAudience.all;
  String? _sessionId;
  String? _eventId;
  final Set<String> _memberIds = {};

  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    super.dispose();
  }

  /// What is still missing before this can be sent, or null.
  String? get _missing {
    if (_title.text.trim().isEmpty || _body.text.trim().isEmpty) {
      return 'Give it a title and a message.';
    }
    return switch (_audience) {
      AnnouncementAudience.session when _sessionId == null =>
        'Choose the session.',
      AnnouncementAudience.event when _eventId == null => 'Choose the event.',
      AnnouncementAudience.manual when _memberIds.isEmpty =>
        'Pick at least one member.',
      AnnouncementAudience.manual
          when _memberIds.length > kMaxManualRecipients =>
        'Pick at most $kMaxManualRecipients members.',
      _ => null,
    };
  }

  Future<void> _send() async {
    final missing = _missing;
    if (missing != null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(missing)));
      return;
    }

    // Sending reaches phones and cannot be recalled, so it is confirmed
    // rather than fired on one tap.
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Send this?'),
        content: Text(
          'This pushes "${_title.text.trim()}" to ${_audience.reaches}. '
          'It cannot be unsent.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Send'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    final audience = _audience;
    final sent = await ref
        .read(adminActionProvider.notifier)
        .run(
          (repository) => repository.sendAnnouncement(
            title: _title.text.trim(),
            body: _body.text.trim(),
            audience: audience.wire,
            sessionId: audience == AnnouncementAudience.session
                ? _sessionId
                : null,
            eventId: audience == AnnouncementAudience.event ? _eventId : null,
            memberIds: audience == AnnouncementAudience.manual
                ? _memberIds.toList()
                : const [],
          ),
          refresh: [sentNoticesProvider],
        );

    if (!mounted) return;
    if (sent) {
      _title.clear();
      _body.clear();
      setState(_memberIds.clear);
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(sent ? 'Sent.' : 'Could not send that.')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final sending = ref.watch(adminActionProvider).isLoading;
    final past = ref.watch(sentNoticesProvider);
    final palette = AdminPalette.of(context);

    return ListView(
      padding: const EdgeInsets.only(bottom: 32),
      children: [
        const AdminHeader(
          title: 'Notices',
          subtitle: 'Broadcast announcements to members or targeted groups.',
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 28),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final composerCard = AdminSurfaceCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Compose notice',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: _title,
                      decoration: const InputDecoration(labelText: 'Title'),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _body,
                      maxLines: 4,
                      decoration: const InputDecoration(labelText: 'Message'),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        const Text('Audience:'),
                        const SizedBox(width: 12),
                        DropdownButton<AnnouncementAudience>(
                          value: _audience,
                          items: [
                            for (final audience
                                in AnnouncementAudience.values)
                              DropdownMenuItem(
                                value: audience,
                                child: Text(audience.label),
                              ),
                          ],
                          onChanged: (value) => setState(
                            () => _audience =
                                value ?? AnnouncementAudience.all,
                          ),
                        ),
                        const Spacer(),
                        FilledButton.icon(
                          onPressed: sending ? null : _send,
                          icon: const Icon(Icons.send, size: 17),
                          label: Text(sending ? 'Sending…' : 'Send notice'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      _audience == AnnouncementAudience.all
                          ? 'Shown in every member\'s notices list.'
                          : 'Goes only to these members\' own inboxes; it is not '
                                'shown to anyone else. Members who turned '
                                'notifications off get the inbox row, not the push.',
                      style: TextStyle(color: palette.muted, fontSize: 12),
                    ),
                    const SizedBox(height: 12),
                    switch (_audience) {
                      AnnouncementAudience.session => _SessionPicker(
                        selected: _sessionId,
                        onChanged: (id) => setState(() => _sessionId = id),
                      ),
                      AnnouncementAudience.event => _EventPicker(
                        selected: _eventId,
                        onChanged: (id) => setState(() => _eventId = id),
                      ),
                      AnnouncementAudience.manual => _MemberPicker(
                        selected: _memberIds,
                        onToggle: (id, picked) => setState(
                          () => picked
                              ? _memberIds.add(id)
                              : _memberIds.remove(id),
                        ),
                      ),
                      _ => const SizedBox.shrink(),
                    },
                  ],
                ),
              );

              final historyCard = AdminSurfaceCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Sent before',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 12),
                    past.when(
                      loading: () => const LinearProgressIndicator(),
                      error: (_, _) =>
                          const Text('Could not load past notices.'),
                      data: (list) => list.isEmpty
                          ? Text(
                              'Nothing sent yet.',
                              style: TextStyle(color: palette.muted),
                            )
                          : Column(
                              children: [
                                for (var i = 0; i < list.length; i++) ...[
                                  if (i > 0)
                                    Container(
                                      height: 1,
                                      color: palette.border,
                                    ),
                                  ListTile(
                                    contentPadding: const EdgeInsets.symmetric(
                                      vertical: 4,
                                    ),
                                    title: Text(list[i].title),
                                    isThreeLine: true,
                                    subtitle: Text(
                                      '${list[i].body}\n${sentSummary(list[i])}',
                                    ),
                                  ),
                                ],
                              ],
                            ),
                    ),
                  ],
                ),
              );

              if (constraints.maxWidth >= 1020) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(flex: 5, child: composerCard),
                    const SizedBox(width: 20),
                    Expanded(flex: 6, child: historyCard),
                  ],
                );
              }

              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  composerCard,
                  const SizedBox(height: 20),
                  historyCard,
                ],
              );
            },
          ),
        ),
      ],
    );
  }
}

String _when(DateTime? value) =>
    value == null ? 'time to be confirmed' : formatIst(value);

/// "Active members · 3 Dec, 09:00 · by Asha · 12 members, 15 devices".
String sentSummary(SentNotice notice) {
  final audience = AnnouncementAudience.values
      .where((a) => a.wire == notice.audience)
      .map((a) => a.label)
      .firstOrNull;
  final reach = notice.recipients == null
      ? (notice.topicSent == false ? 'topic send failed' : 'all devices')
      : '${notice.recipients} members, ${notice.delivered ?? 0} devices';
  return [
    audience ?? notice.audience,
    if (notice.sentAt != null) formatIst(notice.sentAt!),
    if (notice.sentBy.isNotEmpty) 'by ${notice.sentBy}',
    reach,
  ].join(' · ');
}

class _SessionPicker extends ConsumerWidget {
  const _SessionPicker({required this.selected, required this.onChanged});

  final String? selected;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sessions = ref.watch(upcomingSessionsProvider);
    final classes = ref.watch(classesProvider).value ?? const <GroupClass>[];
    final titles = {for (final c in classes) c.id: c.title};

    String label(ClassSession session) {
      final title = session.classTitle.isNotEmpty
          ? session.classTitle
          : (titles[session.classId] ?? 'Class');
      return '$title, ${_when(session.startsAt)} '
          '(${session.bookedCount} booked)';
    }

    return sessions.when(
      loading: () => const LinearProgressIndicator(),
      error: (_, _) => const Text('Could not load the sessions.'),
      data: (list) => list.isEmpty
          ? const Text('No upcoming sessions.')
          : DropdownButton<String>(
              isExpanded: true,
              hint: const Text('Choose a session'),
              value: list.any((s) => s.id == selected) ? selected : null,
              items: [
                for (final session in list)
                  DropdownMenuItem(
                    value: session.id,
                    child: Text(label(session)),
                  ),
              ],
              onChanged: onChanged,
            ),
    );
  }
}

class _EventPicker extends ConsumerWidget {
  const _EventPicker({required this.selected, required this.onChanged});

  final String? selected;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final events = ref.watch(upcomingEventsProvider);

    return events.when(
      loading: () => const LinearProgressIndicator(),
      error: (_, _) => const Text('Could not load the events.'),
      data: (List<Event> list) => list.isEmpty
          ? const Text('No upcoming events.')
          : DropdownButton<String>(
              isExpanded: true,
              hint: const Text('Choose an event'),
              value: list.any((e) => e.id == selected) ? selected : null,
              items: [
                for (final event in list)
                  DropdownMenuItem(
                    value: event.id,
                    child: Text('${event.title}, ${_when(event.startsAt)}'),
                  ),
              ],
              onChanged: onChanged,
            ),
    );
  }
}

class _MemberPicker extends ConsumerWidget {
  const _MemberPicker({required this.selected, required this.onToggle});

  final Set<String> selected;
  final void Function(String id, bool picked) onToggle;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final members = ref.watch(adminMembersProvider);
    final list = ref.read(adminMembersProvider.notifier);

    return members.when(
      loading: () => const LinearProgressIndicator(),
      error: (_, _) => const Text('Could not load the members.'),
      data: (rows) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('${selected.length} picked'),
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 320),
            child: ListView(
              shrinkWrap: true,
              children: [
                for (final member in rows)
                  CheckboxListTile(
                    dense: true,
                    value: selected.contains(member.id),
                    title: Text(member.name.isEmpty ? member.id : member.name),
                    subtitle: Text(member.membershipStatus.name),
                    onChanged: (picked) => onToggle(member.id, picked ?? false),
                  ),
              ],
            ),
          ),
          if (list.hasMore)
            TextButton(
              onPressed: list.loadMore,
              child: const Text('Load more members'),
            ),
        ],
      ),
    );
  }
}

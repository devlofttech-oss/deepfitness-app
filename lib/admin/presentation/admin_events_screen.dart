import 'package:deepfitness/admin/application/admin_controllers.dart';
import 'package:deepfitness/admin/data/admin_repository.dart';
import 'package:deepfitness/admin/presentation/admin_shell.dart';
import 'package:deepfitness/admin/presentation/admin_ui.dart';
import 'package:deepfitness/admin/presentation/deleted_items_dialog.dart';
import 'package:deepfitness/admin/presentation/image_field.dart';
import 'package:deepfitness/core/repositories/base_repository.dart';
import 'package:deepfitness/core/models/base_fields.dart';
import 'package:deepfitness/core/models/event.dart';
import 'package:deepfitness/features/events/presentation/events_controller.dart';
import 'package:deepfitness/core/utils/ist_time.dart';
import 'package:deepfitness/admin/presentation/changed_by.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Who is going to one event, with names; read-only apart from Remove.
final eventRsvpsProvider = FutureProvider.family<List<EventRsvpRow>, String>(
  (ref, eventId) => ref.watch(adminRepositoryProvider).eventRsvps(eventId),
);

/// Gym events. The list is the same query the app runs, so staff see
/// exactly what a member sees.
class AdminEventsScreen extends ConsumerWidget {
  const AdminEventsScreen({super.key});

  Future<void> _edit(
    BuildContext context,
    WidgetRef ref, {
    Event? existing,
  }) async {
    final draft = await showDialog<Event>(
      context: context,
      builder: (context) => EventDialog(existing: existing),
    );
    if (draft == null) return;

    final saved = await ref
        .read(adminActionProvider.notifier)
        .run(
          (repository) => repository.saveEvent(
            draft,
            authorId: ref.read(adminAuthorIdProvider),
          ),
          refresh: [upcomingEventsProvider],
        );

    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(saved ? 'Saved.' : 'Could not save that.')),
    );
  }

  Future<void> _delete(BuildContext context, WidgetRef ref, Event event) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Delete ${event.title}?'),
        content: const Text(
          'It leaves the members\' events list. Find it under Deleted to '
          'restore it.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await ref
        .read(adminActionProvider.notifier)
        .run(
          (repository) => repository.softDelete(Collections.events, event.id),
          refresh: [upcomingEventsProvider],
        );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final events = ref.watch(upcomingEventsProvider);
    final palette = AdminPalette.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AdminHeader(
          title: 'Events',
          subtitle: 'Schedule gym events and manage member RSVPs.',
          action: Wrap(
            spacing: 10,
            runSpacing: 8,
            children: [
              DeletedButton(
                onPressed: () => showDeletedItems(
                  context,
                  collection: Collections.events,
                  title: 'events',
                  refresh: [upcomingEventsProvider],
                ),
              ),
              FilledButton.icon(
                onPressed: () => _edit(context, ref),
                icon: const Icon(Icons.add, size: 18),
                label: const Text('New event'),
              ),
            ],
          ),
        ),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(28, 0, 28, 24),
            child: AdminSurfaceCard(
              padding: EdgeInsets.zero,
              child: events.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (error, _) => Center(child: Text('$error')),
                data: (list) => list.isEmpty
                    ? const Center(child: Text('Nothing coming up.'))
                    : ListView.separated(
                        itemCount: list.length,
                        separatorBuilder: (_, _) =>
                            Container(height: 1, color: palette.border),
                        itemBuilder: (context, index) {
                          final event = list[index];
                          final starts = event.startsAt;
                          return ListTile(
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 20,
                              vertical: 8,
                            ),
                            title: Text(event.title),
                            subtitle: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  [
                                    if (starts != null) formatIst(starts),
                                    if (event.venue.isNotEmpty) event.venue,
                                  ].join(' · '),
                                ),
                                ChangedByLine(base: event.base),
                              ],
                            ),
                            onTap: () => _edit(context, ref, existing: event),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                AdminActionButton(
                                  label: 'Going',
                                  icon: Icons.people_outline,
                                  tone: AdminButtonTone.accent,
                                  onPressed: () => showDialog<void>(
                                    context: context,
                                    builder: (context) =>
                                        _RsvpListDialog(event: event),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                IconButton(
                                  tooltip: 'Delete',
                                  icon: const Icon(Icons.delete_outline),
                                  onPressed: () => _delete(context, ref, event),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Whether [value] is an http(s) link, the only kind the app will open.
@visibleForTesting
bool isHttpUrl(String value) {
  final uri = Uri.tryParse(value);
  return uri != null &&
      (uri.scheme == 'https' || uri.scheme == 'http') &&
      uri.host.isNotEmpty;
}

class EventDialog extends StatefulWidget {
  const EventDialog({super.key, this.existing});

  final Event? existing;

  @override
  State<EventDialog> createState() => _EventDialogState();
}

class _EventDialogState extends State<EventDialog> {
  late final _title = TextEditingController(text: widget.existing?.title ?? '');
  late final _description = TextEditingController(
    text: widget.existing?.description ?? '',
  );
  late final _venue = TextEditingController(text: widget.existing?.venue ?? '');
  late final _venueDetail = TextEditingController(
    text: widget.existing?.venueDetail ?? '',
  );
  late final _mapsUrl = TextEditingController(
    text: widget.existing?.mapsUrl ?? '',
  );
  late final _capacity = TextEditingController(
    text: widget.existing?.capacity?.toString() ?? '',
  );
  late final _audienceNote = TextEditingController(
    text: widget.existing?.audienceNote ?? '',
  );
  late DateTime? _startsAt = widget.existing?.startsAt;
  late DateTime? _endsAt = widget.existing?.endsAt;
  late int _reminderMinutes =
      widget.existing?.reminderMinutesBefore ?? kDefaultReminderMinutes;
  late String? _imageUrl = widget.existing?.imageUrl;
  String? _error;

  /// Reminder choices offered, in minutes before the start.
  static const _reminderChoices = <int, String>{
    15: '15 minutes before',
    30: '30 minutes before',
    60: '1 hour before',
    120: '2 hours before',
    360: '6 hours before',
    720: '12 hours before',
    1440: '1 day before',
    2880: '2 days before',
    10080: '7 days before',
  };

  @override
  void dispose() {
    _title.dispose();
    _description.dispose();
    _venue.dispose();
    _venueDetail.dispose();
    _mapsUrl.dispose();
    _capacity.dispose();
    _audienceNote.dispose();
    super.dispose();
  }

  Future<DateTime?> _pickDateTime(DateTime? initial) async {
    // The gym's clock, India time, whatever zone the browser is in.
    final shown = toIst(initial ?? DateTime.now());
    final today = istToday();
    final initialDate = DateTime(shown.year, shown.month, shown.day);
    final date = await showDatePicker(
      context: context,
      initialDate: initialDate.isBefore(today) ? today : initialDate,
      firstDate: today.subtract(const Duration(days: 1)),
      lastDate: DateTime(2100),
    );
    if (date == null || !mounted) return null;

    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: shown.hour, minute: shown.minute),
    );
    if (!mounted) return null;

    return fromIstWallClock(
      date.year,
      date.month,
      date.day,
      time?.hour ?? 0,
      time?.minute ?? 0,
    );
  }

  static String _format(DateTime value) => '${formatIst(value)} (India time)';

  @override
  Widget build(BuildContext context) {
    final starts = _startsAt;
    final ends = _endsAt;
    final choices = {
      ..._reminderChoices,
      // An offset saved some other way still shows as selected.
      if (!_reminderChoices.containsKey(_reminderMinutes))
        _reminderMinutes: '$_reminderMinutes minutes before',
    };

    return AlertDialog(
      title: Text(widget.existing == null ? 'New event' : 'Edit event'),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ImageField(
                folder: 'events',
                id: widget.existing?.id ?? '',
                initialUrl: _imageUrl,
                onUploaded: (url) => setState(() => _imageUrl = url),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _title,
                decoration: const InputDecoration(labelText: 'Title'),
              ),
              TextField(
                controller: _venue,
                decoration: const InputDecoration(
                  labelText: 'Venue',
                  hintText: 'Deep Fitness Mysore',
                ),
              ),
              TextField(
                controller: _venueDetail,
                decoration: const InputDecoration(
                  labelText: 'Venue detail (optional)',
                  hintText: 'Main floor · Saraswathipuram',
                ),
              ),
              TextField(
                controller: _mapsUrl,
                keyboardType: TextInputType.url,
                decoration: const InputDecoration(
                  labelText: 'Map link (optional)',
                  hintText: 'https://maps.app.goo.gl/…',
                  helperText: 'Shows a Map button on the event.',
                ),
              ),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 120,
                    child: TextField(
                      controller: _capacity,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      decoration: InputDecoration(
                        labelText: 'Capacity',
                        hintText: 'No limit',
                        helperText: (widget.existing?.rsvpCount ?? 0) > 0
                            ? '${widget.existing!.rsvpCount} going'
                            : null,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextField(
                      controller: _audienceNote,
                      decoration: const InputDecoration(
                        labelText: 'Who it is for (optional)',
                        hintText: 'Open to all levels',
                      ),
                    ),
                  ),
                ],
              ),
              TextField(
                controller: _description,
                maxLines: 3,
                decoration: const InputDecoration(labelText: 'Description'),
              ),
              const SizedBox(height: 12),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  starts == null ? 'No start set' : 'Starts ${_format(starts)}',
                ),
                trailing: TextButton(
                  onPressed: () async {
                    final picked = await _pickDateTime(_startsAt);
                    if (picked != null) setState(() => _startsAt = picked);
                  },
                  child: const Text('Pick start'),
                ),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  ends == null
                      ? 'Ends: 2 hours after the start'
                      : 'Ends ${_format(ends)}',
                ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (ends != null)
                      IconButton(
                        tooltip: 'Clear end time',
                        icon: const Icon(Icons.clear),
                        onPressed: () => setState(() => _endsAt = null),
                      ),
                    TextButton(
                      onPressed: () async {
                        final picked = await _pickDateTime(
                          _endsAt ?? _startsAt,
                        );
                        if (picked != null) setState(() => _endsAt = picked);
                      },
                      child: const Text('Pick end'),
                    ),
                  ],
                ),
              ),
              DropdownButtonFormField<int>(
                initialValue: _reminderMinutes,
                decoration: const InputDecoration(
                  labelText: 'Remind members who are going',
                ),
                items: [
                  for (final entry in choices.entries)
                    DropdownMenuItem(
                      value: entry.key,
                      child: Text(entry.value),
                    ),
                ],
                onChanged: (value) => setState(
                  () => _reminderMinutes = value ?? _reminderMinutes,
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 8),
                Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
            // An event with no start time would never appear in the app:
            // the members' list filters on startsAt.
            if (_title.text.trim().isEmpty || _startsAt == null) {
              setState(() => _error = 'A title and a start time are needed.');
              return;
            }
            if (_endsAt != null && !_endsAt!.isAfter(_startsAt!)) {
              setState(() => _error = 'The end must be after the start.');
              return;
            }
            final mapsUrl = _mapsUrl.text.trim();
            if (mapsUrl.isNotEmpty && !isHttpUrl(mapsUrl)) {
              setState(() => _error = 'The map link must start with https://.');
              return;
            }
            // Blank or 0 means no limit: members can always RSVP.
            final capacity = int.tryParse(_capacity.text.trim());
            String? optional(TextEditingController c) =>
                c.text.trim().isEmpty ? null : c.text.trim();
            Navigator.of(context).pop(
              Event(
                base: BaseFields(id: widget.existing?.id ?? ''),
                title: _title.text.trim(),
                description: _description.text.trim(),
                venue: _venue.text.trim(),
                startsAt: _startsAt,
                endsAt: _endsAt,
                reminderMinutesBefore: _reminderMinutes,
                imageUrl: _imageUrl,
                venueDetail: optional(_venueDetail),
                mapsUrl: mapsUrl.isEmpty ? null : mapsUrl,
                audienceNote: optional(_audienceNote),
                capacity: capacity != null && capacity > 0 ? capacity : null,
              ),
            );
          },
          child: const Text('Save'),
        ),
      ],
    );
  }
}

/// The members going to one event. Staff may take someone off, before or
/// after the start.
class _RsvpListDialog extends ConsumerWidget {
  const _RsvpListDialog({required this.event});

  final Event event;

  Future<void> _remove(
    BuildContext context,
    WidgetRef ref,
    EventRsvpRow row,
  ) async {
    final ok = await ref
        .read(adminActionProvider.notifier)
        .run(
          (repository) => repository.removeRsvp(row.rsvpId),
          refresh: [eventRsvpsProvider(event.id)],
        );
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(ok ? 'Removed.' : 'Could not remove that.')),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rsvps = ref.watch(eventRsvpsProvider(event.id));

    return AlertDialog(
      title: Text('Going to ${event.title}'),
      content: SizedBox(
        width: 420,
        height: 420,
        child: rsvps.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (_, _) =>
              const Center(child: Text('Could not load the list.')),
          data: (rows) => rows.isEmpty
              ? Center(
                  child: Text(
                    'Nobody yet.',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                )
              : ListView(
                  children: [
                    Text(
                      rows.length >= 50
                          ? 'Showing the first 50.'
                          : '${rows.length} going',
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                    for (final row in rows)
                      ListTile(
                        title: Text(row.name.isEmpty ? row.memberId : row.name),
                        trailing: IconButton(
                          tooltip: 'Remove from the list',
                          icon: const Icon(Icons.person_remove_outlined),
                          onPressed: () => _remove(context, ref, row),
                        ),
                      ),
                  ],
                ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Close'),
        ),
      ],
    );
  }
}

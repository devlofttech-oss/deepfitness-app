import 'package:deepfitness/admin/application/admin_controllers.dart';
import 'package:deepfitness/admin/presentation/admin_shell.dart';
import 'package:deepfitness/admin/presentation/image_field.dart';
import 'package:deepfitness/core/models/base_fields.dart';
import 'package:deepfitness/core/models/event.dart';
import 'package:deepfitness/features/events/presentation/events_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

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
      builder: (context) => _EventDialog(existing: existing),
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

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final events = ref.watch(upcomingEventsProvider);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AdminHeader(
          title: 'Events',
          action: FilledButton.icon(
            onPressed: () => _edit(context, ref),
            icon: const Icon(Icons.add),
            label: const Text('New event'),
          ),
        ),
        Expanded(
          child: events.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (error, _) => Center(child: Text('$error')),
            data: (list) => list.isEmpty
                ? const Center(child: Text('Nothing coming up.'))
                : ListView.separated(
                    padding: const EdgeInsets.symmetric(horizontal: 32),
                    itemCount: list.length,
                    separatorBuilder: (_, _) => const Divider(height: 1),
                    itemBuilder: (context, index) {
                      final event = list[index];
                      final starts = event.startsAt;
                      return ListTile(
                        title: Text(event.title),
                        subtitle: Text(
                          [
                            if (starts != null)
                              '${starts.day}/${starts.month}/${starts.year}',
                            if (event.venue.isNotEmpty) event.venue,
                          ].join(' · '),
                        ),
                        onTap: () => _edit(context, ref, existing: event),
                      );
                    },
                  ),
          ),
        ),
      ],
    );
  }
}

class _EventDialog extends StatefulWidget {
  const _EventDialog({this.existing});

  final Event? existing;

  @override
  State<_EventDialog> createState() => _EventDialogState();
}

class _EventDialogState extends State<_EventDialog> {
  late final _title = TextEditingController(text: widget.existing?.title ?? '');
  late final _description = TextEditingController(
    text: widget.existing?.description ?? '',
  );
  late final _venue = TextEditingController(text: widget.existing?.venue ?? '');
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
    super.dispose();
  }

  Future<DateTime?> _pickDateTime(DateTime? initial) async {
    final date = await showDatePicker(
      context: context,
      initialDate: initial ?? DateTime.now(),
      firstDate: DateTime.now().subtract(const Duration(days: 1)),
      lastDate: DateTime(2100),
    );
    if (date == null || !mounted) return null;

    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(initial ?? DateTime.now()),
    );
    if (!mounted) return null;

    return DateTime(
      date.year,
      date.month,
      date.day,
      time?.hour ?? 0,
      time?.minute ?? 0,
    );
  }

  static String _format(DateTime value) =>
      '${value.day}/${value.month}/${value.year} at '
      '${value.hour.toString().padLeft(2, '0')}:'
      '${value.minute.toString().padLeft(2, '0')}';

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
              decoration: const InputDecoration(labelText: 'Venue'),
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
                      final picked = await _pickDateTime(_endsAt ?? _startsAt);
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
                  DropdownMenuItem(value: entry.key, child: Text(entry.value)),
              ],
              onChanged: (value) =>
                  setState(() => _reminderMinutes = value ?? _reminderMinutes),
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
              ),
            );
          },
          child: const Text('Save'),
        ),
      ],
    );
  }
}

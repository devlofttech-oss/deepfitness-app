import 'package:deepfitness/admin/presentation/image_field.dart';
import 'package:deepfitness/core/models/base_fields.dart';
import 'package:deepfitness/core/models/group_class.dart';
import 'package:material_ui/material_ui.dart';

/// Creates or edits a class in the library.
///
/// The video is a provider plus an id, never an upload: the document is
/// explicit that class videos are linked, not hosted.
class GroupClassDialog extends StatefulWidget {
  const GroupClassDialog({super.key, this.existing});

  final GroupClass? existing;

  @override
  State<GroupClassDialog> createState() => _GroupClassDialogState();
}

class _GroupClassDialogState extends State<GroupClassDialog> {
  late final _title = TextEditingController(text: widget.existing?.title ?? '');
  late final _description = TextEditingController(
    text: widget.existing?.description ?? '',
  );
  late final _videoId = TextEditingController(
    text: widget.existing?.videoId ?? '',
  );
  late final _duration = TextEditingController(
    text: '${widget.existing?.durationMins ?? 30}',
  );
  late final _instructor = TextEditingController(
    text: widget.existing?.instructor ?? '',
  );
  late String? _thumbnailUrl = widget.existing?.thumbnailUrl;
  late VideoProvider _provider =
      widget.existing?.videoProvider ?? VideoProvider.drive;

  @override
  void dispose() {
    _title.dispose();
    _description.dispose();
    _videoId.dispose();
    _duration.dispose();
    _instructor.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.existing == null ? 'New class' : 'Edit class'),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: _title,
                decoration: const InputDecoration(labelText: 'Title'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _description,
                maxLines: 3,
                decoration: const InputDecoration(labelText: 'Description'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _instructor,
                decoration: const InputDecoration(
                  labelText: 'Instructor',
                  helperText: 'Shown on the class. A session can name its own.',
                ),
              ),
              const SizedBox(height: 12),
              ImageField(
                folder: 'classes',
                // A class not yet saved has no id; its images sit under
                // "new" until it does.
                id: (widget.existing?.id ?? '').isEmpty
                    ? 'new'
                    : widget.existing!.id,
                initialUrl: _thumbnailUrl,
                onUploaded: (url) => setState(() => _thumbnailUrl = url),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  DropdownButton<VideoProvider>(
                    value: _provider,
                    items: [
                      for (final provider in VideoProvider.values)
                        DropdownMenuItem(
                          value: provider,
                          child: Text(provider.label),
                        ),
                    ],
                    onChanged: (value) => setState(
                      () => _provider = value ?? VideoProvider.drive,
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: TextField(
                      controller: _videoId,
                      decoration: InputDecoration(
                        labelText: _provider == VideoProvider.drive
                            ? 'Drive link or file id'
                            : 'Video id or link',
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                _provider == VideoProvider.drive
                    ? 'Paste the Google Drive share link or file id (set sharing '
                          'to "Anyone with the link" so members can play it).'
                    : 'Paste the whole link if that is easier; the id is pulled '
                          'out of it. The video stays on the provider and is '
                          'embedded, never uploaded here.',
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                  fontSize: 12,
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _duration,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Duration in minutes',
                ),
              ),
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
            if (_title.text.trim().isEmpty) return;
            Navigator.of(context).pop(
              GroupClass(
                base: BaseFields(id: widget.existing?.id ?? ''),
                title: _title.text.trim(),
                description: _description.text.trim(),
                videoProvider: _provider,
                videoId: GroupClass.extractVideoId(_provider, _videoId.text),
                thumbnailUrl: _thumbnailUrl,
                durationMins: int.tryParse(_duration.text) ?? 0,
                instructor: _instructor.text.trim(),
              ),
            );
          },
          child: const Text('Save'),
        ),
      ],
    );
  }
}

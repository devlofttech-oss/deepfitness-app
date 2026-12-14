import 'package:deepfitness/admin/presentation/image_field.dart';
import 'package:deepfitness/core/models/base_fields.dart';
import 'package:deepfitness/core/models/group_class.dart';
import 'package:material_ui/material_ui.dart';

/// Creates or edits a class in the library.
///
/// The video is a provider plus an id, never an upload: the document is
/// explicit that class videos are linked, not hosted.
class GroupClassDialog extends StatefulWidget {
  const GroupClassDialog({
    super.key,
    this.existing,
    this.knownCategories = const [],
  });

  final GroupClass? existing;

  /// Categories already used by other classes, offered as suggestions so
  /// the members' category filter does not split on a spelling difference.
  final List<String> knownCategories;

  /// Levels offered in the dropdown. A level saved some other way is kept
  /// and shown alongside these.
  static const levels = [
    'Beginner friendly',
    'All levels',
    'Intermediate',
    'Advanced',
  ];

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
  late final _category = TextEditingController(
    text: widget.existing?.category ?? '',
  );
  late String _level = widget.existing?.level.trim() ?? '';
  late String? _thumbnailUrl = widget.existing?.thumbnailUrl;
  late VideoProvider _provider =
      widget.existing?.videoProvider ?? VideoProvider.drive;
  late bool _published = widget.existing?.published ?? true;

  @override
  void dispose() {
    _title.dispose();
    _description.dispose();
    _videoId.dispose();
    _duration.dispose();
    _instructor.dispose();
    _category.dispose();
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
              _CategoryField(
                controller: _category,
                suggestions: widget.knownCategories,
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: _level,
                decoration: const InputDecoration(
                  labelText: 'Level (optional)',
                  helperText: 'Shown on the video, e.g. "Beginner friendly".',
                ),
                items: [
                  const DropdownMenuItem(value: '', child: Text('None')),
                  for (final level in {
                    ...GroupClassDialog.levels,
                    if (_level.isNotEmpty) _level,
                  })
                    DropdownMenuItem(value: level, child: Text(level)),
                ],
                onChanged: (value) => setState(() => _level = value ?? ''),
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
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(
                        labelText: switch (_provider) {
                          VideoProvider.drive => 'Drive link or file id (optional)',
                          VideoProvider.direct => 'Direct MP4 / video URL (optional)',
                          _ => 'Video id or link (optional)',
                        },
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                switch (_provider) {
                  VideoProvider.drive =>
                    'Paste the Google Drive share link or file id (set sharing to "Anyone with the link"), or leave blank if this class has no video.',
                  VideoProvider.direct =>
                    'Paste a direct HTTPS MP4/WebM URL, or leave blank if this class has no video.',
                  _ =>
                    'Paste the whole link or video id (leave blank if this upcoming class is in-person only).',
                },
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                  fontSize: 12,
                ),
              ),
              if (_videoId.text.trim().isNotEmpty) ...[
                const SizedBox(height: 6),
                Builder(
                  builder: (context) {
                    final extracted = GroupClass.extractVideoId(
                      _provider,
                      _videoId.text,
                    );
                    final previewClass = GroupClass(
                      base: const BaseFields(id: 'preview'),
                      title: _title.text.trim(),
                      videoProvider: _provider,
                      videoId: extracted,
                    );
                    return Text(
                      'Resolved ${_provider.label} embed: ${previewClass.embedUrl}',
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.primary,
                        fontSize: 11.5,
                      ),
                    );
                  },
                ),
              ],
              const SizedBox(height: 12),
              TextField(
                controller: _duration,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Duration in minutes',
                ),
              ),
              const SizedBox(height: 8),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: _published,
                onChanged: (value) => setState(() => _published = value),
                title: const Text('Published to members'),
                subtitle: Text(
                  _published
                      ? 'Visible in the Member App once scheduled.'
                      : 'Hidden as a draft in the Member App.',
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
                category: _category.text.trim(),
                level: _level,
                published: _published,
              ),
            );
          },
          child: const Text('Save'),
        ),
      ],
    );
  }
}

/// Free-text category with the ones already in use offered as you type.
class _CategoryField extends StatefulWidget {
  const _CategoryField({required this.controller, required this.suggestions});

  final TextEditingController controller;
  final List<String> suggestions;

  @override
  State<_CategoryField> createState() => _CategoryFieldState();
}

class _CategoryFieldState extends State<_CategoryField> {
  final _focus = FocusNode();

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final suggestions = widget.suggestions;
    return RawAutocomplete<String>(
      textEditingController: widget.controller,
      focusNode: _focus,
      optionsBuilder: (value) {
        final query = value.text.trim().toLowerCase();
        return suggestions.where(
          (s) => s.toLowerCase().contains(query) && s.toLowerCase() != query,
        );
      },
      fieldViewBuilder: (context, controller, focusNode, onSubmit) => TextField(
        controller: controller,
        focusNode: focusNode,
        decoration: const InputDecoration(
          labelText: 'Category (optional)',
          hintText: 'Kettlebell flow',
          helperText: 'Members filter videos by this. Reuse the same spelling.',
        ),
      ),
      optionsViewBuilder: (context, onSelected, options) => Align(
        alignment: Alignment.topLeft,
        child: Material(
          elevation: 4,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 200, maxWidth: 400),
            child: ListView(
              padding: EdgeInsets.zero,
              shrinkWrap: true,
              children: [
                for (final option in options)
                  ListTile(
                    dense: true,
                    title: Text(option),
                    onTap: () => onSelected(option),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

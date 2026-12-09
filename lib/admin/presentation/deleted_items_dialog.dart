import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:deepfitness/admin/application/admin_controllers.dart';
import 'package:deepfitness/admin/data/admin_repository.dart';
import 'package:deepfitness/admin/presentation/admin_ui.dart';
import 'package:deepfitness/core/repositories/repository_failure.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';

/// Opens the soft-deleted documents of one collection, with Restore.
///
/// [refresh] are the lists that should reload when something is restored,
/// so the restored item reappears without a page reload.
Future<void> showDeletedItems(
  BuildContext context, {
  required String collection,
  required String title,
  List<ProviderOrFamily> refresh = const [],
}) {
  return showDialog<void>(
    context: context,
    builder: (context) => _DeletedItemsDialog(
      collection: collection,
      title: title,
      refresh: refresh,
    ),
  );
}

/// A small "Deleted" button for a screen header.
class DeletedButton extends StatelessWidget {
  const DeletedButton({super.key, required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 12),
      child: AdminActionButton(
        label: 'Deleted',
        icon: Icons.restore_from_trash_outlined,
        compact: false,
        onPressed: onPressed,
      ),
    );
  }
}

class _DeletedItemsDialog extends ConsumerStatefulWidget {
  const _DeletedItemsDialog({
    required this.collection,
    required this.title,
    required this.refresh,
  });

  final String collection;
  final String title;
  final List<ProviderOrFamily> refresh;

  @override
  ConsumerState<_DeletedItemsDialog> createState() =>
      _DeletedItemsDialogState();
}

class _DeletedItemsDialogState extends ConsumerState<_DeletedItemsDialog> {
  final List<DeletedItem> _items = [];
  DocumentSnapshot<Map<String, dynamic>>? _cursor;
  bool _hasMore = false;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final page = await ref
          .read(adminRepositoryProvider)
          .deleted(widget.collection, startAfter: _cursor);
      if (!mounted) return;
      setState(() {
        _items.addAll(page.items);
        _cursor = page.lastDocument;
        _hasMore = page.hasMore;
      });
    } on RepositoryFailure catch (failure) {
      if (mounted) setState(() => _error = failure.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _restore(DeletedItem item) async {
    final ok = await ref
        .read(adminActionProvider.notifier)
        .run(
          (repository) => repository.restore(widget.collection, item.id),
          refresh: widget.refresh,
        );
    if (!mounted) return;
    if (ok) setState(() => _items.remove(item));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          ok ? '"${item.label}" restored.' : 'Could not restore that.',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('Deleted ${widget.title}'),
      content: SizedBox(
        width: 460,
        height: 420,
        child: _error != null
            ? Center(child: Text(_error!))
            : _items.isEmpty && _loading
            ? const Center(child: CircularProgressIndicator())
            : _items.isEmpty
            ? Center(
                child: Text(
                  'Nothing deleted.',
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              )
            : ListView(
                children: [
                  for (final item in _items)
                    ListTile(
                      title: Text(item.label),
                      subtitle: item.deletedAt == null
                          ? null
                          : Text(
                              'Deleted ${item.deletedAt!.day}/'
                              '${item.deletedAt!.month}/'
                              '${item.deletedAt!.year}',
                            ),
                      trailing: AdminActionButton(
                        label: 'Restore',
                        icon: Icons.restore,
                        tone: AdminButtonTone.accent,
                        onPressed: () => _restore(item),
                      ),
                    ),
                  if (_hasMore)
                    Center(
                      child: TextButton(
                        onPressed: _loading ? null : _load,
                        child: const Text('Load more'),
                      ),
                    ),
                ],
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

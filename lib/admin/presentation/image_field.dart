import 'dart:typed_data';

import 'package:deepfitness/core/repositories/repository_failure.dart';
import 'package:deepfitness/core/services/storage_service.dart';
import 'package:deepfitness/core/widgets/df_network_image.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

/// Picks an image, uploads it and hands back the download URL.
///
/// The upload happens here rather than when the surrounding form is
/// saved, so a slow upload does not hold up the dialog and a failure is
/// shown against the picture rather than the whole record.
class ImageField extends ConsumerStatefulWidget {
  const ImageField({
    super.key,
    required this.folder,
    required this.id,
    required this.initialUrl,
    required this.onUploaded,
  });

  /// Storage folder, matching the rules: `exercises`, `events`, `classes`,
  /// or `banners`.
  final String folder;

  /// Document id, or anything stable for a record not yet saved.
  final String id;

  final String? initialUrl;
  final ValueChanged<String> onUploaded;

  @override
  ConsumerState<ImageField> createState() => _ImageFieldState();
}

class _ImageFieldState extends ConsumerState<ImageField> {
  late String? _url = widget.initialUrl;
  Uint8List? _preview;
  bool _busy = false;
  String? _error;

  Future<void> _pick() async {
    final file = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 2048,
      maxHeight: 2048,
    );
    if (file == null) return;

    final bytes = await file.readAsBytes();
    if (!mounted) return;
    setState(() {
      _preview = bytes;
      _busy = true;
      _error = null;
    });

    try {
      final url = await ref
          .read(storageServiceProvider)
          .uploadContentImage(
            folder: widget.folder,
            id: widget.id.isEmpty ? 'drafts' : widget.id,
            bytes: bytes,
          );
      if (!mounted) return;
      setState(() {
        _url = url;
        _busy = false;
      });
      widget.onUploaded(url);
    } on RepositoryFailure catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = error.message;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = 'Could not upload that image.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final preview = _preview;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        InkWell(
          onTap: _busy ? null : _pick,
          child: Container(
            height: 120,
            width: double.infinity,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: Theme.of(context).colorScheme.surfaceContainerHigh,
              ),
            ),
            child: _busy
                ? const Center(child: CircularProgressIndicator())
                : preview != null
                ? Image.memory(
                    preview,
                    width: double.infinity,
                    height: 120,
                    fit: BoxFit.cover,
                  )
                : _url != null
                ? DfNetworkImage(
                    url: _url,
                    width: double.infinity,
                    height: 120,
                    fit: BoxFit.cover,
                    borderRadius: BorderRadius.zero,
                  )
                : const Center(child: Icon(Icons.add_photo_alternate_outlined)),
          ),
        ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              _error!,
              style: TextStyle(
                color: Theme.of(context).colorScheme.error,
                fontSize: 12,
              ),
            ),
          ),
      ],
    );
  }
}

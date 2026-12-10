import 'dart:typed_data';

import 'package:deepfitness/admin/data/admin_repository.dart';
import 'package:deepfitness/core/repositories/repository_failure.dart';
import 'package:deepfitness/core/services/storage_service.dart';
import 'package:deepfitness/core/utils/image_resizer.dart';
import 'package:deepfitness/core/widgets/df_network_image.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

/// Photo and video for one exercise, stored on Cloudflare next to the pack.
///
/// The photo is resized to a JPEG before it is sent. The video is not
/// re-encoded: an MP4 over 2 MB is refused.
class ExerciseCloudField extends ConsumerStatefulWidget {
  const ExerciseCloudField({
    super.key,
    required this.imageUrl,
    required this.hasVideo,
    required this.onPoster,
    required this.onVideo,
  });

  final String? imageUrl;
  final bool hasVideo;
  final ValueChanged<String> onPoster;
  final ValueChanged<String> onVideo;

  @override
  ConsumerState<ExerciseCloudField> createState() => _ExerciseCloudFieldState();
}

class _ExerciseCloudFieldState extends ConsumerState<ExerciseCloudField> {
  bool _busy = false;
  String? _error;

  Future<void> _pickPhoto() async {
    final file = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 2048,
      maxHeight: 2048,
    );
    if (file == null) return;
    final bytes = await file.readAsBytes();
    if (!mounted) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final resized = await resizeForUpload(bytes);
      if (resized.lengthInBytes > kMaxContentUploadBytes) {
        throw const RepositoryFailure(
          FailureKind.invalidInput,
          'That photo is still over 2 MB after compression. Choose a smaller one.',
        );
      }
      final saved = await ref
          .read(adminRepositoryProvider)
          .uploadExerciseMedia(imageJpeg: resized);
      final url = saved.posterUrl;
      if (url == null || url.isEmpty) {
        throw const RepositoryFailure(
          FailureKind.unknown,
          'Could not store that photo.',
        );
      }
      if (!mounted) return;
      widget.onPoster(url);
      setState(() => _busy = false);
    } on RepositoryFailure catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = error.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = 'Could not store that photo.';
      });
    }
  }

  Future<void> _pickVideo() async {
    final file = await ImagePicker().pickVideo(source: ImageSource.gallery);
    if (file == null) return;
    final bytes = await file.readAsBytes();
    if (!mounted) return;
    if (bytes.lengthInBytes > kMaxContentUploadBytes) {
      setState(() => _error = 'Choose an MP4 of 2 MB or less.');
      return;
    }
    if (!_isMp4(bytes)) {
      setState(() => _error = 'Choose an MP4 video.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final saved = await ref
          .read(adminRepositoryProvider)
          .uploadExerciseMedia(videoMp4: bytes);
      final url = saved.videoUrl;
      if (url == null || url.isEmpty) {
        throw const RepositoryFailure(
          FailureKind.unknown,
          'Could not store that video.',
        );
      }
      if (!mounted) return;
      widget.onVideo(url);
      setState(() => _busy = false);
    } on RepositoryFailure catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = error.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = 'Could not store that video.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final imageUrl = widget.imageUrl;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          height: 120,
          width: double.infinity,
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: Theme.of(context).colorScheme.surfaceContainerHigh,
              ),
            ),
            child: _busy
                ? const Center(child: CircularProgressIndicator())
                : imageUrl == null || imageUrl.isEmpty
                ? const Center(child: Icon(Icons.add_photo_alternate_outlined))
                : DfNetworkImage(
                    url: imageUrl,
                    width: double.infinity,
                    height: 120,
                    fit: BoxFit.cover,
                    borderRadius: BorderRadius.circular(12),
                  ),
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            TextButton.icon(
              onPressed: _busy ? null : _pickPhoto,
              icon: const Icon(Icons.photo_outlined, size: 18),
              label: const Text('Photo'),
            ),
            TextButton.icon(
              onPressed: _busy ? null : _pickVideo,
              icon: const Icon(Icons.videocam_outlined, size: 18),
              label: const Text('Video'),
            ),
            if (widget.hasVideo)
              const Text('Video attached', style: TextStyle(fontSize: 12)),
          ],
        ),
        Text(
          'Photos are compressed to a JPEG. Videos must be an MP4 under 2 MB. '
          'Both are stored with the other exercises.',
          style: Theme.of(context).textTheme.bodySmall,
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

bool _isMp4(Uint8List bytes) {
  if (bytes.length < 12) return false;
  return String.fromCharCodes(bytes.sublist(4, 8)) == 'ftyp';
}

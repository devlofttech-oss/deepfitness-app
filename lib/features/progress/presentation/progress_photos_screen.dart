import 'dart:typed_data';

import 'package:deepfitness/app/v2_theme.dart';
import 'package:deepfitness/core/models/member.dart';
import 'package:deepfitness/core/models/progress_items.dart';
import 'package:deepfitness/core/utils/ist_time.dart';
import 'package:deepfitness/core/utils/units.dart';
import 'package:deepfitness/core/widgets/df_network_image.dart';
import 'package:deepfitness/core/widgets/v2/v2_kit.dart';
import 'package:deepfitness/features/auth/application/auth_controller.dart';
import 'package:deepfitness/features/progress/application/progress_providers.dart';
import 'package:deepfitness/features/progress/data/progress_repository.dart';
import 'package:deepfitness/features/progress/domain/progress_copy.dart';
import 'package:deepfitness/features/workout_plan/presentation/workout_ui_helpers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

/// Private progress photos timeline: before/after side-by-side comparison,
/// privacy callout, camera/gallery upload, and photo deletion.
class ProgressPhotosScreen extends ConsumerStatefulWidget {
  const ProgressPhotosScreen({super.key});

  @override
  ConsumerState<ProgressPhotosScreen> createState() =>
      _ProgressPhotosScreenState();
}

class _ProgressPhotosScreenState extends ConsumerState<ProgressPhotosScreen> {
  String? _beforeId;
  String? _afterId;
  bool _uploading = false;

  @override
  Widget build(BuildContext context) {
    final p = context.df;
    final auth = ref.watch(authControllerProvider).value;
    final member = auth?.member;
    final unit = member?.preferredUnit ?? WeightUnit.kg;
    final isLapsed = auth?.isLapsed ?? false;
    final photosAsync = ref.watch(progressPhotosProvider);

    return DfScreen(
      header: const DfTopBar(
        title: 'PROGRESS PHOTOS',
        subtitle: 'Private to you',
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Photos stay on your account and are never shown to trainers or other members.',
            style: DfText.body(color: p.textMuted, size: 13),
          ),
          const SizedBox(height: 16),
          photosAsync.when(
            loading: () => const Padding(
              padding: EdgeInsets.only(top: 40),
              child: Center(child: CircularProgressIndicator()),
            ),
            error: (err, _) => const DfBanner(
              tone: BannerTone.warning,
              message: 'Could not load your photos. Check your connection.',
            ),
            data: (photos) {
              if (photos.isEmpty) {
                return DfCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('NO PHOTOS YET', style: DfText.h4(color: p.text)),
                      const SizedBox(height: 6),
                      Text(
                        'Take a first photo today, then compare front, side or back over the weeks.',
                        style: DfText.body(color: p.textMuted),
                      ),
                    ],
                  ),
                );
              }

              final before = _resolvePhoto(
                photos,
                _beforeId,
                fallback: photos.last,
              );
              final after = _resolvePhoto(
                photos,
                _afterId,
                fallback: photos.first,
              );

              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (photos.length >= 2) ...[
                    Text(
                      'COMPARE',
                      style: DfText.h4(color: p.text).copyWith(fontSize: 17),
                    ),
                    const SizedBox(height: 11),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: _ComparePane(
                            tag: 'BEFORE',
                            photo: before,
                            unit: unit,
                            onTap: () => _pickCompare(photos, unit, (id) {
                              setState(() => _beforeId = id);
                            }),
                          ),
                        ),
                        const SizedBox(width: 11),
                        Expanded(
                          child: _ComparePane(
                            tag: 'NOW',
                            photo: after,
                            unit: unit,
                            highlight: true,
                            onTap: () => _pickCompare(photos, unit, (id) {
                              setState(() => _afterId = id);
                            }),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(11),
                      decoration: BoxDecoration(
                        color: p.purple.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(13),
                        border: Border.all(color: p.purple),
                      ),
                      child: Center(
                        child: Text(
                          compareGapLine(before, after, unit),
                          style: DfText.label(color: p.textLilac, size: 12.5),
                        ),
                      ),
                    ),
                    const SizedBox(height: 18),
                  ],
                  SectionHeader(
                    title: 'ALL PHOTOS',
                    trailingText:
                        '${photos.length} photo${photos.length == 1 ? '' : 's'}',
                  ),
                  GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 4,
                          crossAxisSpacing: 9,
                          mainAxisSpacing: 9,
                          childAspectRatio: 0.92,
                        ),
                    itemCount: photos.length,
                    itemBuilder: (_, i) => _Thumb(
                      photo: photos[i],
                      onTap: () =>
                          _openDetailDialog(photos[i], unit, !isLapsed),
                    ),
                  ),
                  const SizedBox(height: 16),
                ],
              );
            },
          ),
        ],
      ),
      footer: (member != null && !isLapsed)
          ? PrimaryButton(
              label: "ADD TODAY'S PHOTO",
              icon: Icons.add_a_photo_rounded,
              isLoading: _uploading,
              onPressed: _uploading
                  ? null
                  : () => _startAddPhoto(member.id, unit),
            )
          : null,
    );
  }

  ProgressPhoto _resolvePhoto(
    List<ProgressPhoto> photos,
    String? id, {
    required ProgressPhoto fallback,
  }) {
    if (id != null) {
      for (final p in photos) {
        if (p.id == id) return p;
      }
    }
    return fallback;
  }

  /// Lets the member choose which photo fills a compare pane.
  Future<void> _pickCompare(
    List<ProgressPhoto> photos,
    WeightUnit unit,
    ValueChanged<String> onPick,
  ) async {
    final id = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: context.df.surface,
      builder: (ctx) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(ctx).height * 0.6,
          ),
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.symmetric(vertical: 12),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
                child: Text(
                  'CHOOSE A PHOTO',
                  style: DfText.h4(color: ctx.df.text),
                ),
              ),
              for (final photo in photos)
                ListTile(
                  title: Text(
                    formatIstDateLong(photo.takenAt),
                    style: DfText.label(color: ctx.df.text),
                  ),
                  subtitle: Text(
                    [
                      if (photo.angle?.isNotEmpty ?? false) photo.angle!,
                      if (photo.weightKg != null)
                        formatWeight(photo.weightKg!, unit),
                    ].join(' · '),
                    style: DfText.meta(color: ctx.df.textDim),
                  ),
                  onTap: () => Navigator.of(ctx).pop(photo.id),
                ),
            ],
          ),
        ),
      ),
    );
    if (id != null && mounted) onPick(id);
  }

  Future<void> _startAddPhoto(String uid, WeightUnit unit) async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      backgroundColor: context.df.surface,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('CHOOSE SOURCE', style: DfText.h3(color: context.df.text)),
            const SizedBox(height: 14),
            PrimaryButton(
              label: 'TAKE PHOTO WITH CAMERA',
              icon: Icons.photo_camera_rounded,
              onPressed: () => Navigator.of(ctx).pop(ImageSource.camera),
            ),
            const SizedBox(height: 10),
            SecondaryButton(
              label: 'PICK FROM GALLERY',
              icon: Icons.photo_library_outlined,
              onPressed: () => Navigator.of(ctx).pop(ImageSource.gallery),
            ),
          ],
        ),
      ),
    );
    if (source == null || !mounted) return;

    final picked = await ImagePicker().pickImage(
      source: source,
      maxWidth: 1600,
      imageQuality: 84,
    );
    if (picked == null || !mounted) return;

    final bytes = await picked.readAsBytes();
    if (!mounted) return;

    final meta =
        await showModalBottomSheet<({String angle, double? kg, String? note})>(
          context: context,
          isScrollControlled: true,
          backgroundColor: context.df.surface,
          builder: (_) => _PhotoDetailsSheet(bytes: bytes, unit: unit),
        );
    if (meta == null || !mounted) return;

    setState(() => _uploading = true);
    try {
      await ref
          .read(progressRepositoryProvider)
          .addProgressPhoto(
            uid: uid,
            bytes: bytes,
            angle: meta.angle,
            weightKg: meta.kg,
            note: meta.note,
          );
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  Future<void> _openDetailDialog(
    ProgressPhoto photo,
    WeightUnit unit,
    bool canDelete,
  ) async {
    await showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: context.df.surface,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AspectRatio(
                aspectRatio: 0.8,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: _PrivatePhotoImage(storagePath: photo.storagePath),
                ),
              ),
              const SizedBox(height: 10),
              Text(
                [
                  formatShortMonthDay(photo.takenAt),
                  if (photo.angle?.isNotEmpty ?? false) photo.angle!,
                  if (photo.weightKg != null)
                    formatWeight(photo.weightKg!, unit),
                ].join(' · '),
                style: DfText.label(color: context.df.text),
              ),
              if (photo.note?.trim().isNotEmpty ?? false) ...[
                const SizedBox(height: 4),
                Text(
                  photo.note!.trim(),
                  style: DfText.meta(color: context.df.textMuted),
                ),
              ],
              const SizedBox(height: 12),
              Row(
                children: [
                  if (canDelete)
                    TextButton(
                      onPressed: () async {
                        Navigator.of(ctx).pop();
                        await ref
                            .read(progressRepositoryProvider)
                            .deleteProgressPhoto(photo);
                      },
                      child: Text(
                        'Delete',
                        style: DfText.label(color: context.df.danger),
                      ),
                    ),
                  const Spacer(),
                  TextButton(
                    onPressed: () => Navigator.of(ctx).pop(),
                    child: const Text('Close'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ComparePane extends StatelessWidget {
  const _ComparePane({
    required this.tag,
    required this.photo,
    required this.unit,
    required this.onTap,
    this.highlight = false,
  });

  final String tag;
  final ProgressPhoto photo;
  final WeightUnit unit;
  final VoidCallback onTap;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final p = context.df;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          button: true,
          label:
              '$tag photo, ${formatIstDateLong(photo.takenAt)}. Tap to change',
          child: GestureDetector(
            onTap: onTap,
            child: Container(
              height: 212,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: highlight ? p.purple : p.border),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(15),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    _PrivatePhotoImage(storagePath: photo.storagePath),
                    Positioned(
                      left: 9,
                      bottom: 9,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: highlight
                              ? p.yellow
                              : Colors.black.withValues(alpha: 0.6),
                          borderRadius: BorderRadius.circular(7),
                        ),
                        child: Text(
                          tag,
                          style: DfText.eyebrow(
                            color: highlight ? p.buttonFg : Colors.white,
                            size: 9,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          formatIstDateLong(photo.takenAt),
          textAlign: TextAlign.center,
          style: DfText.label(color: p.text, size: 12),
        ),
        if (photo.weightKg != null)
          Text(
            formatWeight(photo.weightKg!, unit),
            textAlign: TextAlign.center,
            style: DfText.meta(color: p.textDim, size: 11),
          ),
      ],
    );
  }
}

class _Thumb extends StatelessWidget {
  const _Thumb({required this.photo, required this.onTap});

  final ProgressPhoto photo;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.df;
    return Semantics(
      button: true,
      label: 'Photo from ${formatIstDateLong(photo.takenAt)}',
      excludeSemantics: true,
      child: GestureDetector(
        onTap: onTap,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(11),
          child: Stack(
            fit: StackFit.expand,
            children: [
              _PrivatePhotoImage(storagePath: photo.storagePath),
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  color: Colors.black.withValues(alpha: 0.55),
                  child: Text(
                    formatIstDate(photo.takenAt).toUpperCase(),
                    textAlign: TextAlign.center,
                    style: DfText.eyebrow(color: p.textSoft, size: 8.5),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PrivatePhotoImage extends ConsumerWidget {
  const _PrivatePhotoImage({required this.storagePath});

  final String storagePath;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.df;
    final urlAsync = ref.watch(progressPhotoUrlProvider(storagePath));
    return urlAsync.when(
      loading: () => ColoredBox(
        color: p.surfaceRaised,
        child: const Center(child: CircularProgressIndicator(strokeWidth: 2)),
      ),
      error: (_, _) => ColoredBox(
        color: p.surfaceRaised,
        child: Icon(Icons.broken_image_outlined, color: p.textFaint),
      ),
      data: (url) => DfNetworkImage(url: url),
    );
  }
}

class _PhotoDetailsSheet extends StatefulWidget {
  const _PhotoDetailsSheet({required this.bytes, required this.unit});

  final Uint8List bytes;
  final WeightUnit unit;

  @override
  State<_PhotoDetailsSheet> createState() => _PhotoDetailsSheetState();
}

class _PhotoDetailsSheetState extends State<_PhotoDetailsSheet> {
  String _angle = 'Front';
  final _weightController = TextEditingController();
  final _noteController = TextEditingController();

  @override
  void dispose() {
    _weightController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.df;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        DfSpacing.screen,
        18,
        DfSpacing.screen,
        MediaQuery.viewInsetsOf(context).bottom + 20,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('SAVE PROGRESS PHOTO', style: DfText.h3(color: p.text)),
            const SizedBox(height: 12),
            SizedBox(
              height: 140,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: Image.memory(widget.bytes, fit: BoxFit.cover),
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              children: [
                for (final a in const ['Front', 'Side', 'Back'])
                  ChoiceChipButton(
                    label: a,
                    selected: _angle == a,
                    onPressed: () => setState(() => _angle = a),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            DfTextField(
              label: 'WEIGHT (${weightUnitLabel(widget.unit)}) · OPTIONAL',
              controller: _weightController,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
            ),
            const SizedBox(height: 10),
            DfTextField(label: 'NOTE · OPTIONAL', controller: _noteController),
            const SizedBox(height: 16),
            PrimaryButton(
              label: 'UPLOAD PHOTO',
              onPressed: () {
                final rawW = double.tryParse(_weightController.text.trim());
                final kg = (rawW != null && rawW > 0)
                    ? displayToKg(rawW, widget.unit)
                    : null;
                final note = _noteController.text.trim();
                Navigator.of(context).pop((
                  angle: _angle,
                  kg: kg,
                  note: note.isEmpty ? null : note,
                ));
              },
            ),
          ],
        ),
      ),
    );
  }
}

import 'package:deepfitness/app/v2_theme.dart';
import 'package:deepfitness/core/models/group_class.dart';
import 'package:deepfitness/core/widgets/v2/v2_kit.dart';
import 'package:deepfitness/features/auth/application/auth_controller.dart';
import 'package:deepfitness/features/group_classes/data/group_class_repository.dart';
import 'package:deepfitness/features/group_classes/domain/class_copy.dart';
import 'package:deepfitness/features/group_classes/presentation/classes_controller.dart';
import 'package:deepfitness/features/group_classes/presentation/video_player_view.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

/// Full On-Demand Class Video Player screen (`/classes/video/:classId`):
/// embedded playback frame, Save bookmark toggle, Share button, resume-watching
/// progress sync, Report Broken Link button, and Up Next playlist.
class VideoPlayerScreen extends ConsumerStatefulWidget {
  const VideoPlayerScreen({super.key, required this.classId});

  final String classId;

  @override
  ConsumerState<VideoPlayerScreen> createState() => _VideoPlayerScreenState();
}

class _VideoPlayerScreenState extends ConsumerState<VideoPlayerScreen> {
  bool _reporting = false;
  bool _togglingSave = false;
  bool _fullscreenOpen = false;

  @override
  Widget build(BuildContext context) {
    final p = context.df;
    final auth = ref.watch(authControllerProvider).value;
    final memberId = auth?.member?.id;
    final classAsync = ref.watch(groupClassProvider(widget.classId));
    final allClasses =
        ref.watch(watchClassesProvider).asData?.value ?? const <GroupClass>[];
    final savedIds = ref.watch(savedVideoIdsProvider).asData?.value ?? const {};
    final progressMap =
        ref.watch(videoProgressMapProvider).asData?.value ?? const {};

    final gc = classAsync.asData?.value;
    if (classAsync.isLoading && gc == null) {
      return const DfScreen(
        header: DfTopBar(title: 'VIDEO PLAYER'),
        body: Padding(
          padding: EdgeInsets.only(top: 48),
          child: Center(child: CircularProgressIndicator()),
        ),
      );
    }

    if (gc == null) {
      return DfScreen(
        header: const DfTopBar(title: 'VIDEO PLAYER'),
        body: DfCard(
          child: Text(
            'This class video could not be found.',
            style: DfText.body(color: p.textMuted),
          ),
        ),
      );
    }

    final isSaved = savedIds.contains(gc.id);
    final progress = progressMap[gc.id];
    final fraction = progress?.fraction ?? 0.0;
    final upNext = [
      for (final item in allClasses)
        if (item.hasVideo && item.id != gc.id) item,
    ].take(2).toList();

    final meta = [
      if (gc.instructor.trim().isNotEmpty) coachLabel(gc.instructor),
      '${gc.durationMins} min',
      if (gc.level.trim().isNotEmpty) gc.level.trim(),
    ].join(' · ');

    return Scaffold(
      backgroundColor: p.bg,
      body: Column(
        children: [
          _PlayerHeaderFrame(
            groupClass: gc,
            suspended: _fullscreenOpen,
            onBack: () => context.pop(),
            onFullscreen: () => _openFullscreen(context, gc),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(
                DfSpacing.screen,
                16,
                DfSpacing.screen,
                MediaQuery.of(context).padding.bottom + 24,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    gc.title.toUpperCase(),
                    style: DfText.h2(color: p.text).copyWith(fontSize: 25),
                  ),
                  if (meta.isNotEmpty) ...[
                    const SizedBox(height: 5),
                    Text(meta, style: DfText.meta(color: p.textDim, size: 12)),
                  ],
                  if (gc.description.trim().isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Text(
                      gc.description.trim(),
                      style: DfText.body(color: p.textSoft),
                    ),
                  ],
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: SecondaryButton(
                          label: isSaved ? 'Saved' : 'Save',
                          icon: isSaved
                              ? Icons.bookmark_rounded
                              : Icons.bookmark_border_rounded,
                          tone: isSaved
                              ? SecondaryTone.purple
                              : SecondaryTone.neutral,
                          height: 46,
                          isLoading: _togglingSave,
                          onPressed: (memberId == null || _togglingSave)
                              ? null
                              : () => _toggleSave(memberId, gc.id, !isSaved),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: SecondaryButton(
                          label: 'Share',
                          icon: Icons.ios_share_rounded,
                          height: 46,
                          onPressed: () {
                            SharePlus.instance.share(
                              ShareParams(
                                text:
                                    'Check out ${gc.title} at Deep Fitness Mysore!',
                              ),
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                  if (memberId != null) ...[
                    const SizedBox(height: 14),
                    _ResumeProgressCard(
                      fraction: fraction,
                      durationMins: gc.durationMins,
                      onUpdateFraction: (next) => ref
                          .read(groupClassRepositoryProvider)
                          .saveVideoProgress(
                            memberId: memberId,
                            classId: gc.id,
                            fraction: next,
                            positionSeconds: (gc.durationMins * 60 * next)
                                .round(),
                            durationSeconds: gc.durationMins * 60,
                          ),
                    ),
                  ],
                  const SizedBox(height: 14),
                  _ReportLinkBanner(
                    busy: _reporting,
                    onReport: (memberId == null || _reporting)
                        ? null
                        : () => _reportBroken(memberId, gc),
                  ),
                  if (upNext.isNotEmpty) ...[
                    const SizedBox(height: 18),
                    const SectionHeader(title: 'UP NEXT'),
                    for (var i = 0; i < upNext.length; i++) ...[
                      if (i > 0) const SizedBox(height: 9),
                      _UpNextTile(
                        groupClass: upNext[i],
                        onTap: () => context.pushReplacement(
                          '/classes/video/${upNext[i].id}',
                        ),
                      ),
                    ],
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _toggleSave(String memberId, String classId, bool save) async {
    setState(() => _togglingSave = true);
    try {
      await ref
          .read(groupClassRepositoryProvider)
          .toggleSavedVideo(memberId: memberId, classId: classId, save: save);
    } finally {
      if (mounted) setState(() => _togglingSave = false);
    }
  }

  Future<void> _reportBroken(String memberId, GroupClass gc) async {
    setState(() => _reporting = true);
    try {
      final created = await ref
          .read(groupClassRepositoryProvider)
          .reportBrokenVideo(groupClass: gc, memberId: memberId);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            created
                ? 'Reported broken link to Deep Fitness Mysore.'
                : 'You already reported this video.',
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _reporting = false);
    }
  }

  Future<void> _openFullscreen(BuildContext context, GroupClass gc) async {
    setState(() => _fullscreenOpen = true);
    try {
      await showDialog<void>(
        context: context,
        builder: (ctx) => Dialog.fullscreen(
          backgroundColor: Colors.black,
          child: Stack(
            fit: StackFit.expand,
            children: [
              Center(child: VideoPlayerView(groupClass: gc)),
              Positioned(
                top: 44,
                right: 18,
                child: IconSquareButton(
                  icon: Icons.close_rounded,
                  semanticLabel: 'Close full screen',
                  onPressed: () => Navigator.of(ctx).pop(),
                ),
              ),
            ],
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _fullscreenOpen = false);
    }
  }
}

class _PlayerHeaderFrame extends StatelessWidget {
  const _PlayerHeaderFrame({
    required this.groupClass,
    required this.suspended,
    required this.onBack,
    required this.onFullscreen,
  });

  final GroupClass groupClass;
  final bool suspended;
  final VoidCallback onBack;
  final VoidCallback onFullscreen;

  @override
  Widget build(BuildContext context) {
    final p = context.df;
    return Container(
      color: Colors.black,
      child: SafeArea(
        bottom: false,
        child: Stack(
          children: [
            VideoPlayerView(groupClass: groupClass, suspended: suspended),
            Positioned(
              top: 10,
              left: 14,
              right: 14,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  IconSquareButton(
                    icon: Icons.arrow_back_rounded,
                    semanticLabel: 'Back',
                    size: 40,
                    background: p.bg.withValues(alpha: 0.65),
                    iconColor: Colors.white,
                    onPressed: onBack,
                  ),
                  IconSquareButton(
                    icon: Icons.fullscreen_rounded,
                    semanticLabel: 'Full screen',
                    size: 40,
                    background: p.bg.withValues(alpha: 0.65),
                    iconColor: Colors.white,
                    onPressed: onFullscreen,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ResumeProgressCard extends StatefulWidget {
  const _ResumeProgressCard({
    required this.fraction,
    required this.durationMins,
    required this.onUpdateFraction,
  });

  final double fraction;
  final int durationMins;
  final ValueChanged<double> onUpdateFraction;

  @override
  State<_ResumeProgressCard> createState() => _ResumeProgressCardState();
}

class _ResumeProgressCardState extends State<_ResumeProgressCard> {
  double? _draggingValue;

  @override
  Widget build(BuildContext context) {
    final p = context.df;
    final effective = (_draggingValue ?? widget.fraction).clamp(0.0, 1.0);
    final pct = (effective * 100).round();
    return DfCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'WATCH PROGRESS · $pct%',
                  style: DfText.eyebrow(color: p.yellow, size: 10),
                ),
              ),
              TextButton(
                onPressed: () {
                  setState(() => _draggingValue = null);
                  widget.onUpdateFraction(effective >= 0.98 ? 0.0 : 1.0);
                },
                child: Text(
                  effective >= 0.98 ? 'Reset' : 'Mark watched',
                  style: DfText.label(color: p.textLilac, size: 11.5),
                ),
              ),
            ],
          ),
          Slider(
            value: effective,
            activeColor: p.yellow,
            inactiveColor: p.borderFaint,
            onChanged: (v) => setState(() => _draggingValue = v),
            onChangeEnd: (v) {
              setState(() => _draggingValue = null);
              widget.onUpdateFraction(v);
            },
          ),
          Text(
            widget.durationMins > 0
                ? 'Resume point syncs across your devices (${widget.durationMins} min class)'
                : 'Resume point syncs across your devices',
            style: DfText.meta(color: p.textDim, size: 11),
          ),
        ],
      ),
    );
  }
}

/// `Video not playing? Report a broken link`, the second half tappable.
class _ReportLinkBanner extends StatelessWidget {
  const _ReportLinkBanner({required this.busy, required this.onReport});

  final bool busy;
  final VoidCallback? onReport;

  @override
  Widget build(BuildContext context) {
    final p = context.df;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
      decoration: BoxDecoration(
        color: p.purple.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: p.purple.withValues(alpha: 0.4)),
      ),
      child: Row(
        children: [
          Icon(Icons.info_outline_rounded, size: 17, color: p.textLilac),
          const SizedBox(width: 10),
          Text(
            'Video not playing? ',
            style: DfText.meta(color: p.textSoft, size: 12),
          ),
          Flexible(
            child: Semantics(
              button: true,
              child: GestureDetector(
                onTap: onReport,
                behavior: HitTestBehavior.opaque,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Text(
                    busy ? 'Reporting…' : 'Report a broken link',
                    style: DfText.label(color: p.yellow, size: 12),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _UpNextTile extends StatelessWidget {
  const _UpNextTile({required this.groupClass, required this.onTap});

  final GroupClass groupClass;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.df;
    return DfCard(
      onTap: onTap,
      padding: const EdgeInsets.all(10),
      child: Row(
        children: [
          Container(
            width: 68,
            height: 46,
            decoration: BoxDecoration(
              color: p.purpleDark,
              borderRadius: BorderRadius.circular(9),
            ),
            child: const Icon(
              Icons.play_arrow_rounded,
              color: Colors.white,
              size: 22,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  groupClass.title.toUpperCase(),
                  style: DfText.h4(color: p.yellow).copyWith(fontSize: 15),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  [
                    if (groupClass.instructor.trim().isNotEmpty)
                      coachLabel(groupClass.instructor),
                    '${groupClass.durationMins} min',
                  ].join(' · '),
                  style: DfText.meta(color: p.textDim, size: 11),
                ),
              ],
            ),
          ),
          Icon(Icons.chevron_right_rounded, color: p.textDim),
        ],
      ),
    );
  }
}

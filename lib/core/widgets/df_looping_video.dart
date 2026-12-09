import 'package:deepfitness/core/widgets/df_network_image.dart';
import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';

/// Makes the player for a URL. Replaced in tests, where there is no
/// platform video plugin to talk to.
typedef LoopingVideoFactory = VideoPlayerController Function(Uri url);

VideoPlayerController _networkPlayer(Uri url) =>
    VideoPlayerController.networkUrl(
      url,
      // The clips are silent; mixing means starting one never pauses the
      // member's own music.
      videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
    );

/// An exercise demonstration: a silent clip on a loop, over its poster.
///
/// The poster paints first (it is cached, so it shows offline too) and the
/// video fades in over it once it can play. Anything that stops the video
/// — no network, an unsupported device, a missing file — leaves the poster
/// in place rather than an error, because the name, the sets and the
/// instructions are all still on the screen.
class DfLoopingVideo extends StatefulWidget {
  const DfLoopingVideo({
    super.key,
    required this.videoUrl,
    this.posterUrl,
    this.createPlayer,
  });

  final String videoUrl;
  final String? posterUrl;

  /// Defaults to a network player.
  final LoopingVideoFactory? createPlayer;

  @override
  State<DfLoopingVideo> createState() => _DfLoopingVideoState();
}

class _DfLoopingVideoState extends State<DfLoopingVideo> {
  VideoPlayerController? _player;
  bool _playing = false;

  @override
  void initState() {
    super.initState();
    _start();
  }

  @override
  void didUpdateWidget(DfLoopingVideo oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.videoUrl != widget.videoUrl) {
      _stop();
      _start();
    }
  }

  @override
  void dispose() {
    _stop();
    super.dispose();
  }

  Future<void> _start() async {
    final uri = Uri.tryParse(widget.videoUrl);
    if (uri == null || !uri.hasScheme) return;

    final VideoPlayerController player;
    try {
      player = (widget.createPlayer ?? _networkPlayer)(uri);
    } on Object catch (error) {
      debugPrint('DfLoopingVideo: no player for ${widget.videoUrl}: $error');
      return;
    }
    _player = player;
    try {
      await player.initialize();
      await player.setVolume(0);
      await player.setLooping(true);
      await player.play();
    } on Object catch (error) {
      // The poster stays; see the class comment. Logged, because a silent
      // fallback otherwise looks exactly like a video that never existed.
      debugPrint('DfLoopingVideo: ${widget.videoUrl} did not play: $error');
      return;
    }
    // A newer URL, or the screen closing, replaced this player meanwhile.
    if (!mounted || !identical(_player, player)) return;
    player.addListener(_onPlayerChanged);
    setState(() => _playing = true);
  }

  /// A stream that fails after it started (the network dropped) would
  /// leave a frozen frame; fade back to the poster instead.
  void _onPlayerChanged() {
    final player = _player;
    if (player == null || !mounted) return;
    if (player.value.hasError && _playing) setState(() => _playing = false);
  }

  void _stop() {
    final player = _player;
    _player = null;
    _playing = false;
    if (player != null) {
      player.removeListener(_onPlayerChanged);
      // Disposing a player whose start failed can itself fail; there is
      // nothing left to clean up then.
      player.dispose().catchError((Object _) {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final player = _player;
    final size = player?.value.size ?? Size.zero;
    // A clip that reports no size yet is drawn square, as the pack is.
    final frame = size.isEmpty ? const Size(1, 1) : size;
    return Stack(
      fit: StackFit.expand,
      children: [
        DfNetworkImage(url: widget.posterUrl),
        if (player != null)
          AnimatedOpacity(
            opacity: _playing ? 1 : 0,
            duration: const Duration(milliseconds: 250),
            child: _playing
                ? FittedBox(
                    fit: BoxFit.cover,
                    clipBehavior: Clip.hardEdge,
                    child: SizedBox(
                      width: frame.width,
                      height: frame.height,
                      child: VideoPlayer(player),
                    ),
                  )
                : const SizedBox.shrink(),
          ),
      ],
    );
  }
}

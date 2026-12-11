import 'dart:convert' show htmlEscape;

import 'package:deepfitness/app/colors.dart';
import 'package:deepfitness/core/models/group_class.dart';
import 'package:deepfitness/core/services/analytics_events.dart';
import 'package:deepfitness/core/widgets/df_network_image.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';

/// The class video, embedded in the page on mobile with a browser/Drive
/// fallback on web.
class VideoPlayerView extends ConsumerStatefulWidget {
  const VideoPlayerView({
    super.key,
    required this.groupClass,
    this.suspended = false,
  });

  final GroupClass groupClass;

  /// Hides the active WebView (e.g. while fullscreen player dialog is open)
  /// so two concurrent embeds do not play duplicate audio.
  final bool suspended;

  /// Decides whether an in-player navigation stays inside the embed or is
  /// blocked as an external jump-out.
  static bool allowNavigation(
    GroupClass groupClass, {
    required String url,
    required bool isMainFrame,
  }) {
    if (!isMainFrame) return true;
    final host = Uri.tryParse(url)?.host.toLowerCase() ?? '';
    return switch (groupClass.videoProvider) {
      VideoProvider.drive =>
        host == 'drive.google.com' ||
            host == 'docs.google.com' ||
            host == 'googleusercontent.com' ||
            host.endsWith('.googleusercontent.com'),
      VideoProvider.youtube =>
        url.startsWith(groupClass.embedUrl) ||
            host == 'youtube.com' ||
            host == 'www.youtube.com' ||
            host == 'youtube-nocookie.com' ||
            host == 'www.youtube-nocookie.com' ||
            host == 'youtu.be',
      VideoProvider.vimeo =>
        url.startsWith(groupClass.embedUrl) ||
            host == 'player.vimeo.com' ||
            host == 'vimeo.com',
      VideoProvider.direct =>
        url == 'about:blank' ||
            url.startsWith('data:') ||
            url == groupClass.embedUrl,
    };
  }

  @override
  ConsumerState<VideoPlayerView> createState() => _VideoPlayerViewState();
}

class _VideoPlayerViewState extends ConsumerState<VideoPlayerView> {
  WebViewController? _controller;

  /// The embed's first load is logged once; later page loads inside the
  /// player (a replay) are not.
  bool _logged = false;

  @override
  void initState() {
    super.initState();
    if (kIsWeb) return;

    try {
      _controller = WebViewController()
        ..setJavaScriptMode(JavaScriptMode.unrestricted)
        ..setBackgroundColor(AppColors.surface)
        // Keep playback inside the app's embed without turning into a general
        // browser.
        ..setNavigationDelegate(
          NavigationDelegate(
            onPageFinished: (_) {
              if (_logged || !mounted) return;
              _logged = true;
              ref
                  .read(analyticsEventsProvider)
                  .classVideoPlayed(widget.groupClass.id);
            },
            onNavigationRequest: (request) =>
                VideoPlayerView.allowNavigation(
                  widget.groupClass,
                  url: request.url,
                  isMainFrame: request.isMainFrame,
                )
                ? NavigationDecision.navigate
                : NavigationDecision.prevent,
          ),
        );
      if (widget.groupClass.videoProvider == VideoProvider.direct) {
        final safeSrc = htmlEscape.convert(widget.groupClass.embedUrl);
        final thumb = widget.groupClass.thumbnailUrl;
        final posterAttr = (thumb != null && thumb.isNotEmpty)
            ? ' poster="${htmlEscape.convert(thumb)}"'
            : '';
        _controller!.loadHtmlString('''
<!DOCTYPE html>
<html>
<head><meta name="viewport" content="width=device-width,initial-scale=1"></head>
<body style="margin:0;background:#000;display:flex;align-items:center;justify-content:center;height:100vh;">
<video controls playsinline$posterAttr style="width:100%;height:100%;object-fit:contain;" src="$safeSrc"></video>
</body>
</html>
''');
      } else {
        _controller!.loadRequest(Uri.parse(widget.groupClass.embedUrl));
      }
    } catch (_) {
      _controller = null;
    }
  }

  Future<void> _openExternal() async {
    final uri = Uri.tryParse(widget.groupClass.openUrl);
    if (uri == null) return;
    if (!_logged) {
      _logged = true;
      ref.read(analyticsEventsProvider).classVideoPlayed(widget.groupClass.id);
    }
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.suspended ? null : _controller;
    if (controller == null) {
      final thumb = widget.groupClass.thumbnailUrl;
      return AspectRatio(
        aspectRatio: 16 / 9,
        child: Stack(
          fit: StackFit.expand,
          children: [
            ColoredBox(color: AppColors.surfaceContainerLow),
            if (thumb != null && thumb.isNotEmpty)
              Opacity(
                opacity: 0.32,
                child: DfNetworkImage(url: thumb),
              ),
            Center(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.play_circle_outline,
                      size: 44,
                      color: AppColors.primaryContainer,
                    ),
                    const SizedBox(height: 12),
                    FilledButton.icon(
                      onPressed: _openExternal,
                      icon: const Icon(Icons.open_in_new, size: 18),
                      label: Text(
                        widget.groupClass.videoProvider == VideoProvider.direct
                            ? 'Open video'
                            : 'Open in ${widget.groupClass.videoProvider.label}',
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      );
    }

    return AspectRatio(
      aspectRatio: 16 / 9,
      child: ColoredBox(
        color: AppColors.surface,
        child: WebViewWidget(controller: controller),
      ),
    );
  }
}

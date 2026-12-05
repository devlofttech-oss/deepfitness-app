import 'package:deepfitness/app/colors.dart';
import 'package:deepfitness/core/models/group_class.dart';
import 'package:deepfitness/core/services/analytics_events.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:webview_flutter/webview_flutter.dart';

/// The class video, embedded in the page.
///
/// The document is explicit that the member is not thrown out to YouTube,
/// so the provider's embed player is loaded in a web view rather than the
/// video URL being handed to the system browser.
class VideoPlayerView extends ConsumerStatefulWidget {
  const VideoPlayerView({super.key, required this.groupClass});

  final GroupClass groupClass;

  @override
  ConsumerState<VideoPlayerView> createState() => _VideoPlayerViewState();
}

class _VideoPlayerViewState extends ConsumerState<VideoPlayerView> {
  late final WebViewController _controller;

  /// The embed's first load is logged once; later page loads inside the
  /// player (a replay) are not.
  bool _logged = false;

  @override
  void initState() {
    super.initState();
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(AppColors.surface)
      // The embed itself is the only thing this view may load. A tap on
      // a related video or a channel link must not turn the player into
      // a browser inside the app.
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
              request.url.startsWith(widget.groupClass.embedUrl)
              ? NavigationDecision.navigate
              : NavigationDecision.prevent,
        ),
      )
      ..loadRequest(Uri.parse(widget.groupClass.embedUrl));
  }

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: 16 / 9,
      child: ColoredBox(
        color: AppColors.surface,
        child: WebViewWidget(controller: _controller),
      ),
    );
  }
}

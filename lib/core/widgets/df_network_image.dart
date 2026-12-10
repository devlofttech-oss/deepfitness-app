import 'package:cached_network_image/cached_network_image.dart';
import 'package:deepfitness/app/colors.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

/// The image provider for a remote avatar or a `DecorationImage`.
///
/// The same cache policy as [DfNetworkImage]: the disk cache on a phone,
/// so a photo already seen still paints offline; the browser's own cache
/// on web, where the package keeps no disk cache of its own.
ImageProvider<Object> dfAvatarImageProvider(String url, {int cacheSize = 96}) =>
    kIsWeb
    ? ResizeImage.resizeIfNeeded(
        cacheSize,
        cacheSize,
        NetworkImage(
          url,
          webHtmlElementStrategy: WebHtmlElementStrategy.fallback,
        ),
      )
    : CachedNetworkImageProvider(url);

/// A network image with a coloured placeholder and an error icon.
///
/// Every remote image in the app goes through this, so the cache policy is
/// in one place. On a phone images are kept in a disk cache, so an image
/// seen once still paints with no network; a URL never seen shows the
/// error icon. A null or empty [url] shows the placeholder with
/// [fallbackIcon].
class DfNetworkImage extends StatelessWidget {
  const DfNetworkImage({
    super.key,
    required this.url,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
    this.borderRadius,
    this.fallbackIcon = Icons.fitness_center,
    this.semanticLabel,
  });

  final String? url;
  final double? width;
  final double? height;
  final BoxFit fit;
  final BorderRadius? borderRadius;
  final IconData fallbackIcon;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final source = url;
    Widget placeholder(IconData icon) => ColoredBox(
      color: AppColors.surfaceContainerHighest,
      child: Center(
        child: Icon(icon, size: 18, color: AppColors.onSurfaceVariant),
      ),
    );
    const loading = ColoredBox(color: AppColors.surfaceContainerHighest);

    final Widget image;
    if (source == null || source.isEmpty) {
      image = placeholder(fallbackIcon);
    } else if (kIsWeb) {
      int? cacheDim(double? value) =>
          (value != null && value.isFinite && value > 0)
          ? (value * 2).round()
          : null;

      // The browser caches; constrain decoded texture size to 2x display
      // bounds so 2048px uploads do not bloat WebGL/CanvasKit memory.
      image = Image.network(
        source,
        width: width,
        height: height,
        cacheWidth: cacheDim(width),
        cacheHeight: cacheDim(height),
        fit: fit,
        // Exercise posters live on Cloudflare R2, which does not send a
        // CORS header. The byte fetch then fails on the web admin. Falling
        // back to an <img> still paints the picture.
        webHtmlElementStrategy: WebHtmlElementStrategy.fallback,
        semanticLabel: semanticLabel,
        loadingBuilder: (context, child, progress) =>
            progress == null ? child : loading,
        errorBuilder: (_, _, _) => placeholder(Icons.broken_image_outlined),
      );
    } else {
      final cached = CachedNetworkImage(
        imageUrl: source,
        width: width,
        height: height,
        fit: fit,
        placeholder: (_, _) => loading,
        errorWidget: (_, _, _) => placeholder(Icons.broken_image_outlined),
      );
      image = semanticLabel == null
          ? cached
          : Semantics(label: semanticLabel, image: true, child: cached);
    }

    return SizedBox(
      width: width,
      height: height,
      child: borderRadius == null
          ? image
          : ClipRRect(borderRadius: borderRadius!, child: image),
    );
  }
}

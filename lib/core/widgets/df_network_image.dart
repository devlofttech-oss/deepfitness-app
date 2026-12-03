import 'package:deepfitness/app/colors.dart';
import 'package:flutter/material.dart';

/// A network image with a coloured placeholder and an error icon.
///
/// Every remote image in the app goes through this, so swapping in a disk
/// cache later changes this body and no call site. A null or empty [url]
/// shows the placeholder with [fallbackIcon].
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

    final Widget image = source == null || source.isEmpty
        ? placeholder(fallbackIcon)
        : Image.network(
            source,
            width: width,
            height: height,
            fit: fit,
            semanticLabel: semanticLabel,
            loadingBuilder: (context, child, progress) => progress == null
                ? child
                : const ColoredBox(color: AppColors.surfaceContainerHighest),
            errorBuilder: (_, _, _) => placeholder(Icons.broken_image_outlined),
          );

    return SizedBox(
      width: width,
      height: height,
      child: borderRadius == null
          ? image
          : ClipRRect(borderRadius: borderRadius!, child: image),
    );
  }
}

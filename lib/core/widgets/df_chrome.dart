import 'dart:math' as math;

import 'package:deepfitness/app/colors.dart';
import 'package:deepfitness/core/constants/app_constants.dart';
import 'package:deepfitness/core/widgets/df_card.dart';
import 'package:deepfitness/core/widgets/df_network_image.dart';
import 'package:material_ui/material_ui.dart';

/// The Deep Fitness Mysore emblem from `assets/logo.png`.
///
/// Clipped to its rounded-square contour so the source's black outer
/// corners never show against lighter surface layers.
class DfAppLogo extends StatelessWidget {
  const DfAppLogo({
    super.key,
    this.size = 32,
    this.radius,
    this.semanticLabel,
    this.highQuality = false,
  });

  final double size;
  final double? radius;
  final String? semanticLabel;
  final bool highQuality;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius ?? size * 0.18),
      child: Image.asset(
        'assets/logo.png',
        width: size,
        height: size,
        fit: BoxFit.cover,
        semanticLabel: semanticLabel,
        excludeFromSemantics: semanticLabel == null,
        filterQuality: highQuality ? FilterQuality.high : FilterQuality.medium,
      ),
    );
  }
}

/// An AppBar title pairing [DfAppLogo] with the Deep Fitness Mysore brand
/// label and the screen's title.
class DfBrandTitle extends StatelessWidget {
  const DfBrandTitle(this.title, {super.key, this.logoSize = 30});

  final String title;
  final double logoSize;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        DfAppLogo(size: logoSize),
        const SizedBox(width: Insets.sm),
        Flexible(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'DEEP FITNESS MYSORE',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.labelSmall?.copyWith(
                  fontSize: 10,
                  height: 1.15,
                  color: AppColors.primaryContainer,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.headlineSmall?.copyWith(height: 1.15),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// The app bar used across the member screens: the wordmark on the left,
/// notices and the member's avatar on the right.
class DfBrandBar extends StatelessWidget implements PreferredSizeWidget {
  const DfBrandBar({
    super.key,
    this.photoUrl,
    this.onNotices,
    this.onProfile,
    this.unread = 0,
  });

  final String? photoUrl;

  /// Unread inbox rows, shown as a badge on the bell. Zero hides it.
  final int unread;
  final VoidCallback? onNotices;
  final VoidCallback? onProfile;

  @override
  Size get preferredSize => const Size.fromHeight(64);

  @override
  Widget build(BuildContext context) {
    return AppBar(
      toolbarHeight: 64,
      backgroundColor: AppColors.surfaceContainerLowest,
      title: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const DfAppLogo(size: 32),
          const SizedBox(width: Insets.sm),
          Flexible(
            child: Text(
              'DEEP FITNESS MYSORE',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(
                context,
              ).textTheme.headlineSmall?.copyWith(letterSpacing: 0.6),
            ),
          ),
        ],
      ),
      actions: [
        IconButton(
          onPressed: onNotices,
          tooltip: unread > 0 ? 'Notices, $unread unread' : 'Notices',
          icon: Badge(
            isLabelVisible: unread > 0,
            label: Text(unread >= 50 ? '50+' : '$unread'),
            child: const Icon(Icons.notifications_none),
          ),
        ),
        GestureDetector(
          onTap: onProfile,
          child: Padding(
            padding: const EdgeInsets.only(right: Insets.md, left: Insets.xs),
            child: CircleAvatar(
              radius: 16,
              backgroundColor: AppColors.surfaceContainerHigh,
              backgroundImage: photoUrl == null
                  ? null
                  : dfAvatarImageProvider(photoUrl!),
              child: photoUrl == null
                  ? const Icon(Icons.person, size: 18)
                  : null,
            ),
          ),
        ),
      ],
    );
  }
}

/// A flat telemetry ring: a 1px-to-4px track, a solid accent arc, and the
/// percentage in the middle. No caps, no glow — the system is explicit.
class DfProgressRing extends StatelessWidget {
  const DfProgressRing({
    super.key,
    required this.value,
    this.size = 80,
    this.stroke = 6,
    this.label,
  });

  /// 0 to 1.
  final double value;
  final double size;
  final double stroke;
  final String? label;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _RingPainter(value: value.clamp(0, 1), stroke: stroke),
        child: Center(
          child: Text(
            label ?? '${(value * 100).round()}%',
            style: Theme.of(context).textTheme.labelLarge,
          ),
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  const _RingPainter({required this.value, required this.stroke});

  final double value;
  final double stroke;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final centre = rect.center;
    final radius = (math.min(size.width, size.height) - stroke) / 2;

    final track = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..color = AppColors.surfaceContainerHigh;

    final arc = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      // Butt, not round: the design system asks for no stroke caps.
      ..strokeCap = StrokeCap.butt
      ..color = AppColors.primaryContainer;

    canvas.drawCircle(centre, radius, track);
    canvas.drawArc(
      Rect.fromCircle(center: centre, radius: radius),
      -math.pi / 2,
      2 * math.pi * value,
      false,
      arc,
    );
  }

  @override
  bool shouldRepaint(_RingPainter oldDelegate) =>
      oldDelegate.value != value || oldDelegate.stroke != stroke;
}

/// A flat progress bar, matching the ring's track and fill.
class DfProgressBar extends StatelessWidget {
  const DfProgressBar({super.key, required this.value, this.height = 8});

  final double value;
  final double height;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(Radii.sm),
      child: LinearProgressIndicator(
        value: value.clamp(0, 1),
        minHeight: height,
        backgroundColor: AppColors.surfaceContainerHigh,
        valueColor: const AlwaysStoppedAnimation(AppColors.primaryContainer),
      ),
    );
  }
}

/// Banner shown when the member's pass has lapsed, explaining that history
/// stays readable while workouts, RSVPs, and bookings require renewal.
class DfLapsedBanner extends StatelessWidget {
  const DfLapsedBanner({super.key, this.onTap});

  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return DfCard(
      onTap: onTap,
      borderColour: AppColors.error,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.gpp_bad_outlined, color: AppColors.error, size: 20),
          const SizedBox(width: Insets.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const DfLabel('Membership lapsed', colour: AppColors.error),
                const SizedBox(height: Insets.xs),
                Text(
                  AppConstants.lapsedActionMessage,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: AppColors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          if (onTap != null)
            const Icon(Icons.chevron_right, color: AppColors.onSurfaceVariant),
        ],
      ),
    );
  }
}

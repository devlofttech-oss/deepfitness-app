import 'package:deepfitness/app/colors.dart';
import 'package:material_ui/material_ui.dart';

/// Theme-aware colors for the web admin portal across dark and light modes.
class AdminPalette {
  const AdminPalette._({
    required this.isDark,
    required this.canvas,
    required this.panel,
    required this.card,
    required this.hover,
    required this.border,
    required this.text,
    required this.muted,
    required this.subtle,
    required this.accentBg,
    required this.onAccentBg,
    required this.accentText,
    required this.accentSoftBg,
    required this.successFg,
    required this.successBg,
    required this.dangerFg,
    required this.dangerBg,
    required this.warningFg,
    required this.warningBg,
    required this.infoFg,
    required this.infoBg,
  });

  factory AdminPalette.of(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    if (isDark) {
      return AdminPalette._(
        isDark: true,
        canvas: AppColors.surface,
        panel: AppColors.surfaceContainerLowest,
        card: AppColors.surfaceContainerLow,
        hover: AppColors.surfaceContainer,
        border: AppColors.surfaceContainerHigh,
        text: AppColors.onSurface,
        muted: AppColors.onSurfaceVariant,
        subtle: AppColors.outline,
        accentBg: AppColors.primaryContainer,
        onAccentBg: AppColors.onPrimaryContainer,
        accentText: AppColors.primaryContainer,
        accentSoftBg: AppColors.primaryContainer.withValues(alpha: 0.14),
        successFg: const Color(0xFF34D399),
        successBg: const Color(0xFF12A86B).withValues(alpha: 0.16),
        dangerFg: AppColors.error,
        dangerBg: AppColors.errorContainer.withValues(alpha: 0.45),
        warningFg: const Color(0xFFFBBF24),
        warningBg: AppColors.warning.withValues(alpha: 0.16),
        infoFg: AppColors.tertiaryContainer,
        infoBg: AppColors.tertiaryContainer.withValues(alpha: 0.14),
      );
    }

    return AdminPalette._(
      isDark: false,
      canvas: AppLightColors.surface,
      panel: AppLightColors.surfaceContainerLowest,
      card: AppLightColors.surfaceContainerLow,
      hover: AppLightColors.surfaceContainer,
      border: AppLightColors.surfaceContainerHigh,
      text: AppLightColors.onSurface,
      muted: AppLightColors.onSurfaceVariant,
      subtle: AppLightColors.outline,
      accentBg: AppLightColors.primaryContainer,
      onAccentBg: AppLightColors.onPrimaryContainer,
      accentText: AppLightColors.accentText,
      accentSoftBg: AppLightColors.primaryContainer.withValues(alpha: 0.24),
      successFg: AppLightColors.success,
      successBg: AppLightColors.successContainer,
      dangerFg: AppLightColors.error,
      dangerBg: AppLightColors.errorContainer,
      warningFg: AppLightColors.warning,
      warningBg: const Color(0xFFFEF3C7),
      infoFg: AppLightColors.tertiaryContainer,
      infoBg: const Color(0xFFE0F2FE),
    );
  }

  final bool isDark;
  final Color canvas;
  final Color panel;
  final Color card;
  final Color hover;
  final Color border;
  final Color text;
  final Color muted;
  final Color subtle;
  final Color accentBg;
  final Color onAccentBg;
  final Color accentText;
  final Color accentSoftBg;
  final Color successFg;
  final Color successBg;
  final Color dangerFg;
  final Color dangerBg;
  final Color warningFg;
  final Color warningBg;
  final Color infoFg;
  final Color infoBg;
}

/// Rounded, 1px-bordered card container used across admin portal workspaces.
class AdminSurfaceCard extends StatelessWidget {
  const AdminSurfaceCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(20),
    this.radius = Radii.md,
    this.background,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;
  final Color? background;

  @override
  Widget build(BuildContext context) {
    final palette = AdminPalette.of(context);
    return Container(
      decoration: BoxDecoration(
        color: background ?? palette.card,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: palette.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: padding == EdgeInsets.zero
          ? child
          : Padding(padding: padding, child: child),
    );
  }
}

/// Summary KPI card shown above desktop data tables.
class AdminStatTile extends StatelessWidget {
  const AdminStatTile({
    super.key,
    required this.label,
    required this.value,
    required this.icon,
    this.toneColor,
    this.subtitle,
  });

  final String label;
  final String value;
  final IconData icon;
  final Color? toneColor;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final palette = AdminPalette.of(context);
    final accent = toneColor ?? palette.accentText;

    return AdminSurfaceCard(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: accent.withValues(alpha: palette.isDark ? 0.16 : 0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, size: 20, color: accent),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  label.toUpperCase(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: palette.muted,
                    letterSpacing: 0.7,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                    color: palette.text,
                  ),
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    subtitle!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: palette.subtle,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Compact pill badge for membership status, role, or counts.
class AdminStatusBadge extends StatelessWidget {
  const AdminStatusBadge({
    super.key,
    required this.label,
    required this.foreground,
    required this.background,
    this.icon,
    this.showDot = false,
  });

  final String label;
  final Color foreground;
  final Color background;
  final IconData? icon;
  final bool showDot;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(Radii.full),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (showDot) ...[
            Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(
                color: foreground,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 6),
          ] else if (icon != null) ...[
            Icon(icon, size: 13, color: foreground),
            const SizedBox(width: 5),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: foreground,
                fontWeight: FontWeight.w600,
                height: 1.1,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

enum AdminButtonTone { neutral, primary, accent, danger }

/// Crisp, hover-friendly button for table row actions and secondary toolbars.
class AdminActionButton extends StatelessWidget {
  const AdminActionButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.tone = AdminButtonTone.neutral,
    this.compact = true,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final AdminButtonTone tone;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final palette = AdminPalette.of(context);
    final (fg, bg, side) = switch (tone) {
      AdminButtonTone.primary => (
        palette.onAccentBg,
        palette.accentBg,
        Colors.transparent,
      ),
      AdminButtonTone.accent => (
        palette.accentText,
        palette.accentSoftBg,
        palette.accentText.withValues(alpha: 0.35),
      ),
      AdminButtonTone.danger => (
        palette.dangerFg,
        palette.dangerBg,
        palette.dangerFg.withValues(alpha: 0.3),
      ),
      AdminButtonTone.neutral => (
        palette.text,
        palette.hover,
        palette.border,
      ),
    };

    return OutlinedButton(
      onPressed: onPressed,
      style: OutlinedButton.styleFrom(
        foregroundColor: fg,
        backgroundColor: bg,
        side: BorderSide(color: side),
        minimumSize: Size(0, compact ? 34 : 40),
        padding: EdgeInsets.symmetric(
          horizontal: compact ? 12 : 16,
          vertical: compact ? 6 : 10,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Radii.base),
        ),
        textStyle: Theme.of(context).textTheme.bodySmall?.copyWith(
          fontWeight: FontWeight.w600,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: compact ? 15 : 17),
            const SizedBox(width: 6),
          ],
          Text(label),
        ],
      ),
    );
  }
}

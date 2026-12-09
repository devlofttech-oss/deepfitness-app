import 'package:deepfitness/app/v2_theme.dart';
import 'package:deepfitness/core/widgets/v2/glow_background.dart';
import 'package:material_ui/material_ui.dart';

/// Bordered card container adapting automatically to Light & Dark palettes.
class DfCard extends StatelessWidget {
  const DfCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(DfSpacing.card),
    this.background,
    this.borderColor,
    this.radius = DfSpacing.rCard,
    this.leadingAccent,
    this.onTap,
  });

  final Widget child;
  final EdgeInsets padding;
  final Color? background;
  final Color? borderColor;
  final double radius;

  /// Optional 3px stripe on the left edge — used for "today" or warnings.
  final Color? leadingAccent;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.df;
    final bg = background ?? p.surface;
    final bc = borderColor ?? p.border;
    final br = BorderRadius.circular(radius);

    final inner = Stack(
      children: [
        Padding(padding: padding, child: child),
        if (leadingAccent != null)
          Positioned(
            left: 0,
            top: 0,
            bottom: 0,
            child: Container(width: 3, color: leadingAccent),
          ),
      ],
    );

    if (onTap == null) {
      return Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: bg,
          borderRadius: br,
          border: Border.all(color: bc),
        ),
        child: inner,
      );
    }

    return Material(
      color: bg,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: br,
        side: BorderSide(color: bc),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: br,
        child: inner,
      ),
    );
  }
}

/// Purple gradient poster panel with the raking yellow [LightBeam].
class GradientPanel extends StatelessWidget {
  const GradientPanel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(18),
    this.height,
    this.gradient,
    this.beamRight = 28,
    this.radius = DfSpacing.rPanel,
  });

  final Widget child;
  final EdgeInsets padding;
  final double? height;
  final Gradient? gradient;
  final double beamRight;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final p = context.df;
    return Container(
      height: height,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        gradient: gradient ?? p.panelWash,
        borderRadius: BorderRadius.circular(radius),
      ),
      child: Stack(
        children: [
          LightBeam(right: beamRight),
          Padding(padding: padding, child: child),
        ],
      ),
    );
  }
}

/// Section heading with optional trailing link or meta text.
class SectionHeader extends StatelessWidget {
  const SectionHeader({
    super.key,
    required this.title,
    this.actionLabel,
    this.onAction,
    this.trailingText,
  });

  final String title;
  final String? actionLabel;
  final VoidCallback? onAction;
  final String? trailingText;

  @override
  Widget build(BuildContext context) {
    final p = context.df;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          Expanded(child: Text(title, style: DfText.h4(color: p.text))),
          if (trailingText != null)
            Text(trailingText!, style: DfText.meta(color: p.textMuted, size: 11.5)),
          if (actionLabel != null)
            GestureDetector(
              onTap: onAction,
              behavior: HitTestBehavior.opaque,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
                child: Text(
                  actionLabel!,
                  style: DfText.label(
                    color: p.isDark ? p.yellow : p.purple,
                    size: 12,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Rounded progress bar with fractional [value] in `0..1`.
class DfProgressBar extends StatelessWidget {
  const DfProgressBar({
    super.key,
    required this.value,
    this.height = 7,
    this.background,
    this.fill,
    this.gradient,
  });

  final double value;
  final double height;
  final Color? background;
  final Color? fill;
  final Gradient? gradient;

  @override
  Widget build(BuildContext context) {
    final p = context.df;
    final clamped = value.clamp(0.0, 1.0);
    return ClipRRect(
      borderRadius: BorderRadius.circular(height / 2),
      child: Stack(
        children: [
          Container(height: height, color: background ?? p.borderFaint),
          FractionallySizedBox(
            widthFactor: clamped,
            child: Container(
              height: height,
              decoration: BoxDecoration(
                color: gradient == null ? (fill ?? p.yellow) : null,
                gradient: gradient,
                borderRadius: BorderRadius.circular(height / 2),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

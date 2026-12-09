import 'package:deepfitness/app/v2_theme.dart';
import 'package:material_ui/material_ui.dart';

/// Primary yellow action button. At most one dominant CTA per screen.
class PrimaryButton extends StatelessWidget {
  const PrimaryButton({
    super.key,
    required this.label,
    this.onPressed,
    this.icon,
    this.iconLeading = false,
    this.height = 52,
    this.expand = true,
    this.isLoading = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool iconLeading;
  final double height;
  final bool expand;
  final bool isLoading;

  @override
  Widget build(BuildContext context) {
    final p = context.df;
    final enabled = onPressed != null && !isLoading;
    final fg = enabled ? p.buttonFg : p.textMuted;

    final content = isLoading
        ? SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(
              strokeWidth: 2.2,
              color: p.buttonFg,
            ),
          )
        : Row(
            mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (icon != null && iconLeading) ...[
                Icon(icon, size: 18, color: fg),
                const SizedBox(width: 8),
              ],
              Flexible(
                child: Text(
                  label,
                  style: DfText.button(color: fg),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (icon != null && !iconLeading) ...[
                const SizedBox(width: 8),
                Icon(icon, size: 17, color: fg),
              ],
            ],
          );

    return SizedBox(
      height: height,
      width: expand ? double.infinity : null,
      child: Material(
        color: enabled ? p.yellow : p.surfaceRaised,
        borderRadius: BorderRadius.circular(15),
        child: InkWell(
          onTap: enabled ? onPressed : null,
          borderRadius: BorderRadius.circular(15),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18),
            child: Center(child: content),
          ),
        ),
      ),
    );
  }
}

enum SecondaryTone { neutral, purple, danger }

/// Quieter companion action button.
class SecondaryButton extends StatelessWidget {
  const SecondaryButton({
    super.key,
    required this.label,
    this.onPressed,
    this.height = 52,
    this.expand = true,
    this.tone = SecondaryTone.neutral,
    this.icon,
    this.isLoading = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final double height;
  final bool expand;
  final SecondaryTone tone;
  final IconData? icon;
  final bool isLoading;

  @override
  Widget build(BuildContext context) {
    final p = context.df;
    final enabled = onPressed != null && !isLoading;
    final (Color bg, Color border, Color fg) = switch (tone) {
      SecondaryTone.neutral => (p.surfaceRaised, p.borderStrong, p.textChipMuted),
      SecondaryTone.purple => (
          p.purple.withValues(alpha: 0.18),
          p.purple,
          p.textSoft,
        ),
      SecondaryTone.danger => (
          p.danger.withValues(alpha: 0.1),
          p.danger.withValues(alpha: 0.4),
          p.danger,
        ),
    };

    return SizedBox(
      height: height,
      width: expand ? double.infinity : null,
      child: Material(
        color: bg,
        borderRadius: BorderRadius.circular(15),
        child: InkWell(
          onTap: enabled ? onPressed : null,
          borderRadius: BorderRadius.circular(15),
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(15),
              border: Border.all(color: border),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 18),
            child: Center(
              child: isLoading
                  ? SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2, color: fg),
                    )
                  : Row(
                      mainAxisSize: MainAxisSize.min,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        if (icon != null) ...[
                          Icon(icon, size: 17, color: fg),
                          const SizedBox(width: 7),
                        ],
                        Flexible(
                          child: Text(
                            label,
                            style: DfText.label(color: fg, size: 13.5),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Square icon button in headers with a required semantic label.
class IconSquareButton extends StatelessWidget {
  const IconSquareButton({
    super.key,
    required this.icon,
    required this.semanticLabel,
    this.onPressed,
    this.size = 44,
    this.background,
    this.borderColor,
    this.iconColor,
    this.badge = false,
  });

  final IconData icon;
  final String semanticLabel;
  final VoidCallback? onPressed;
  final double size;
  final Color? background;
  final Color? borderColor;
  final Color? iconColor;
  final bool badge;

  @override
  Widget build(BuildContext context) {
    final p = context.df;
    final bg = background ?? p.surfaceRaised;
    final fg = iconColor ?? p.textSoft;

    return Semantics(
      label: semanticLabel,
      button: true,
      child: SizedBox(
        width: size,
        height: size,
        child: Material(
          color: bg,
          borderRadius: BorderRadius.circular(13),
          child: InkWell(
            onTap: onPressed,
            borderRadius: BorderRadius.circular(13),
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(13),
                border: borderColor == null
                    ? Border.all(color: p.borderFaint)
                    : Border.all(color: borderColor!),
              ),
              child: Stack(
                children: [
                  Center(child: Icon(icon, size: 19, color: fg)),
                  if (badge)
                    Positioned(
                      top: 9,
                      right: 9,
                      child: Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: p.yellow,
                          shape: BoxShape.circle,
                          border: Border.all(color: bg, width: 2),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Choice chip used for goals, feedback topics, muscles, and category filters.
class ChoiceChipButton extends StatelessWidget {
  const ChoiceChipButton({
    super.key,
    required this.label,
    required this.selected,
    this.onPressed,
  });

  final String label;
  final bool selected;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final p = context.df;
    return Semantics(
      selected: selected,
      button: true,
      child: SizedBox(
        height: DfSpacing.tapTarget,
        child: Material(
          color: selected ? p.yellow : p.surface,
          borderRadius: BorderRadius.circular(12),
          child: InkWell(
            onTap: onPressed,
            borderRadius: BorderRadius.circular(12),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: selected ? p.yellow : p.borderStrong,
                ),
              ),
              child: Center(
                child: Text(
                  label,
                  style: DfText.label(
                    color: selected ? p.buttonFg : p.textChipMuted,
                    size: 12.5,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

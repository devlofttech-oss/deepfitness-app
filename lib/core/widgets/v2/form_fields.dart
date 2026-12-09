import 'package:deepfitness/app/v2_theme.dart';
import 'package:material_ui/material_ui.dart';

/// Labelled text input matching the reference rounded purple-bordered boxes.
class DfTextField extends StatelessWidget {
  const DfTextField({
    super.key,
    this.fieldKey,
    required this.label,
    this.hint,
    this.initialValue,
    this.icon,
    this.suffixIcon,
    this.obscure = false,
    this.keyboardType,
    this.textInputAction,
    this.autofillHints,
    this.helper,
    this.controller,
    this.validator,
    this.onChanged,
    this.onFieldSubmitted,
    this.maxLines = 1,
    this.enabled = true,
  });

  final Key? fieldKey;
  final String label;
  final String? hint;
  final String? initialValue;
  final IconData? icon;
  final Widget? suffixIcon;
  final bool obscure;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final Iterable<String>? autofillHints;
  final String? helper;
  final TextEditingController? controller;
  final FormFieldValidator<String>? validator;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onFieldSubmitted;
  final int maxLines;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final p = context.df;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          style: DfText.eyebrow(color: p.textMuted, size: 10.5).copyWith(
            letterSpacing: 1.3,
          ),
        ),
        const SizedBox(height: 7),
        TextFormField(
          key: fieldKey,
          controller: controller,
          initialValue: controller == null ? initialValue : null,
          obscureText: obscure,
          keyboardType: keyboardType,
          textInputAction: textInputAction,
          autofillHints: autofillHints,
          validator: validator,
          onChanged: onChanged,
          onFieldSubmitted: onFieldSubmitted,
          maxLines: obscure ? 1 : maxLines,
          enabled: enabled,
          style: DfText.label(color: p.text, size: 14.5),
          cursorColor: p.yellow,
          decoration: InputDecoration(
            filled: true,
            fillColor: p.surface,
            hintText: hint,
            hintStyle: DfText.meta(color: p.textFaint, size: 14),
            prefixIcon: icon == null
                ? null
                : Icon(icon, size: 18, color: p.textDim),
            suffixIcon: suffixIcon,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 14,
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(13),
              borderSide: BorderSide(color: p.borderStrong),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(13),
              borderSide: BorderSide(color: p.borderStrong),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(13),
              borderSide: BorderSide(color: p.yellow, width: 1.4),
            ),
            errorBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(13),
              borderSide: BorderSide(color: p.danger),
            ),
            focusedErrorBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(13),
              borderSide: BorderSide(color: p.danger, width: 1.4),
            ),
          ),
        ),
        if (helper != null) ...[
          const SizedBox(height: 6),
          Text(helper!, style: DfText.meta(color: p.textDim, size: 11)),
        ],
      ],
    );
  }
}

/// Settings toggle card with a yellow-when-on switch.
class DfToggleRow extends StatelessWidget {
  const DfToggleRow({
    super.key,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final p = context.df;
    return Material(
      color: p.surface,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: () => onChanged(!value),
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 11),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: p.border),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(title, style: DfText.label(color: p.text)),
                    const SizedBox(height: 2),
                    Text(subtitle, style: DfText.meta(color: p.textDim)),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Switch(
                value: value,
                onChanged: onChanged,
                thumbColor: WidgetStateProperty.resolveWith(
                  (s) => s.contains(WidgetState.selected) ? p.buttonFg : p.textDim,
                ),
                trackColor: WidgetStateProperty.resolveWith(
                  (s) => s.contains(WidgetState.selected) ? p.yellow : p.border,
                ),
                trackOutlineColor:
                    const WidgetStatePropertyAll(Colors.transparent),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Chevron navigation row used in Profile, Progress Hub, and Settings.
class DfNavRow extends StatelessWidget {
  const DfNavRow({
    super.key,
    required this.label,
    this.subtitle,
    this.icon,
    this.onTap,
  });

  final String label;
  final String? subtitle;
  final IconData? icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.df;
    return Material(
      color: p.surface,
      borderRadius: BorderRadius.circular(13),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(13),
        child: Container(
          constraints: const BoxConstraints(minHeight: DfSpacing.tapTarget),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(13),
            border: Border.all(color: p.border),
          ),
          child: Row(
            children: [
              if (icon != null) ...[
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: p.iconTileBg,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(icon, size: 18, color: p.iconTileFg),
                ),
                const SizedBox(width: 13),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(label, style: DfText.label(color: p.textSoft)),
                    if (subtitle != null) ...[
                      const SizedBox(height: 1),
                      Text(
                        subtitle!,
                        style: DfText.meta(color: p.textDim, size: 11),
                      ),
                    ],
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, size: 20, color: p.textDim),
            ],
          ),
        ),
      ),
    );
  }
}

enum BannerTone { info, warning, success }

/// Inline notice box (offline warning, privacy reminder, broken-link callout).
class DfBanner extends StatelessWidget {
  const DfBanner({
    super.key,
    required this.message,
    this.icon = Icons.info_outline_rounded,
    this.tone = BannerTone.info,
  });

  final String message;
  final IconData icon;
  final BannerTone tone;

  @override
  Widget build(BuildContext context) {
    final p = context.df;
    final (Color bg, Color border, Color fg) = switch (tone) {
      BannerTone.info => (
          p.purple.withValues(alpha: 0.12),
          p.purple,
          p.textLilac,
        ),
      BannerTone.warning => (
          p.warning.withValues(alpha: 0.1),
          p.warning.withValues(alpha: 0.38),
          p.bannerWarningText,
        ),
      BannerTone.success => (
          p.success.withValues(alpha: 0.08),
          p.success.withValues(alpha: 0.3),
          p.textSoft,
        ),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: fg),
          const SizedBox(width: 11),
          Expanded(child: Text(message, style: DfText.meta(color: fg, size: 12))),
        ],
      ),
    );
  }
}

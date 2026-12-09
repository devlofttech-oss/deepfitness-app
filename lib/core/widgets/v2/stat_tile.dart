import 'dart:math' as math;

import 'package:deepfitness/app/v2_theme.dart';
import 'package:deepfitness/core/widgets/v2/panels.dart';
import 'package:material_ui/material_ui.dart';

/// Big condensed numeral over a small caps eyebrow label.
class StatTile extends StatelessWidget {
  const StatTile({
    super.key,
    required this.value,
    required this.label,
    this.valueColor,
    this.onTap,
    this.valueSize = 22,
    this.suffix,
  });

  final String value;
  final String label;
  final Color? valueColor;
  final VoidCallback? onTap;
  final double valueSize;
  final String? suffix;

  @override
  Widget build(BuildContext context) {
    final p = context.df;
    final fg = valueColor ?? p.text;
    return DfCard(
      onTap: onTap,
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 12),
      radius: 15,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (suffix == null)
            Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: DfText.number(valueSize, color: fg),
            )
          else
            RichText(
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              text: TextSpan(
                text: value,
                style: DfText.number(valueSize, color: fg),
                children: [
                  TextSpan(
                    text: suffix,
                    style: DfText.number(valueSize * 0.62, color: fg),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 4),
          Text(
            label,
            style: DfText.eyebrow(
              size: 9,
              color: p.textMuted,
            ).copyWith(letterSpacing: 0.9),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}

/// Compact bar chart row with labels underneath (weekly volume, weight trend).
class SimpleBarChart extends StatelessWidget {
  const SimpleBarChart({
    super.key,
    required this.bars,
    this.height = 96,
    this.showValues = false,
    this.highlightIndex,
  });

  /// Each bar holds a short label, a `0..1` height factor, and optional text.
  final List<({String label, double factor, String? value})> bars;
  final double height;
  final bool showValues;

  /// The one bar drawn in yellow. Left null, every bar near the peak is.
  final int? highlightIndex;

  @override
  Widget build(BuildContext context) {
    if (bars.isEmpty) {
      return SizedBox(height: height);
    }
    return SizedBox(
      height: height,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (var i = 0; i < bars.length; i++) ...[
            if (i > 0) const SizedBox(width: 7),
            Expanded(child: _bar(context, bars[i], i)),
          ],
        ],
      ),
    );
  }

  Widget _bar(
    BuildContext context,
    ({String label, double factor, String? value}) b,
    int index,
  ) {
    final p = context.df;
    final factor = b.factor.clamp(0.0, 1.0);
    final empty = factor <= 0.01;
    final reserved = showValues ? 46.0 : 26.0;
    final maxBar = math.max(8.0, height - reserved);
    final barHeight = empty ? 4.0 : math.max(6.0, maxBar * factor);

    return Column(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        if (showValues && b.value != null) ...[
          Text(
            b.value!,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: DfText.eyebrow(
              size: 9.5,
              color: empty ? p.textFaint : p.textMuted,
            ).copyWith(letterSpacing: 0),
          ),
          const SizedBox(height: 5),
        ],
        Container(
          height: barHeight,
          decoration: BoxDecoration(
            color: empty
                ? p.borderFaint
                : ((highlightIndex == null
                          ? factor >= 0.92
                          : index == highlightIndex)
                      ? p.yellow
                      : p.purple),
            borderRadius: const BorderRadius.vertical(
              top: Radius.circular(5),
              bottom: Radius.circular(2),
            ),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          b.label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: DfText.eyebrow(
            size: 9.5,
            color: empty ? p.textFaint : p.textMuted,
          ).copyWith(letterSpacing: 0.6),
        ),
      ],
    );
  }
}

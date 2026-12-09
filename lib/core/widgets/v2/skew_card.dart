import 'dart:math' as math;

import 'package:deepfitness/app/v2_theme.dart';
import 'package:material_ui/material_ui.dart';

/// The signature poster-style list row: a parallelogram leaning 8 degrees left,
/// with its contents counter-skewed so text stays upright.
class SkewCard extends StatelessWidget {
  const SkewCard({
    super.key,
    required this.child,
    this.onTap,
    this.background,
    this.borderColor,
    this.accentBar,
    this.padding = const EdgeInsets.fromLTRB(17, 13, 15, 13),
    this.angleDegrees = -8,
    this.semanticLabel,
  });

  final Widget child;
  final VoidCallback? onTap;
  final Color? background;
  final Color? borderColor;

  /// Optional 5px stripe down the leading edge.
  final Color? accentBar;
  final EdgeInsets padding;
  final double angleDegrees;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final p = context.df;
    final skew = angleDegrees * math.pi / 180;

    final card = Transform(
      transform: Matrix4.skewX(skew),
      alignment: Alignment.center,
      child: Container(
        decoration: BoxDecoration(
          color: background ?? p.surface,
          borderRadius: BorderRadius.circular(DfSpacing.rRow + 1),
          border: Border.all(color: borderColor ?? p.border),
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          children: [
            if (accentBar != null)
              Positioned(
                left: 0,
                top: 0,
                bottom: 0,
                child: Container(width: 5, color: accentBar),
              ),
            Padding(
              padding: padding,
              child: Transform(
                transform: Matrix4.skewX(-skew),
                alignment: Alignment.center,
                child: child,
              ),
            ),
          ],
        ),
      ),
    );

    if (onTap == null) {
      return Semantics(label: semanticLabel, child: card);
    }
    return Semantics(
      label: semanticLabel,
      button: true,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: card,
      ),
    );
  }
}

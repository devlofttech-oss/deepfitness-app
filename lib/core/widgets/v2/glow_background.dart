import 'package:deepfitness/app/v2_theme.dart';
import 'package:material_ui/material_ui.dart';

/// Soft purple radial light pools behind member screens. Purely decorative and
/// excluded from semantics.
class GlowBackground extends StatelessWidget {
  const GlowBackground({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        const Positioned(
          top: -90,
          right: -130,
          child: _Glow(size: 330, opacity: 0.36),
        ),
        const Positioned(
          bottom: 70,
          left: -160,
          child: _Glow(size: 330, opacity: 0.20),
        ),
        child,
      ],
    );
  }
}

class _Glow extends StatelessWidget {
  const _Glow({required this.size, required this.opacity});

  final double size;
  final double opacity;

  @override
  Widget build(BuildContext context) {
    final p = context.df;
    final scaled = (opacity * p.glowAlphaScale).clamp(0.0, 1.0);
    return ExcludeSemantics(
      child: IgnorePointer(
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: RadialGradient(
              colors: [
                p.purple.withValues(alpha: scaled),
                p.bg.withValues(alpha: 0),
              ],
              stops: const [0.0, 0.7],
            ),
          ),
        ),
      ),
    );
  }
}

/// The skewed light beam that cuts across hero panels, echoing the poster art.
class LightBeam extends StatelessWidget {
  const LightBeam({
    super.key,
    required this.right,
    this.width = 20,
    this.height = 230,
    this.top = -50,
    this.color = const Color(0x80FFC800),
  });

  final double right;
  final double width;
  final double height;
  final double top;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Positioned(
      top: top,
      right: right,
      child: ExcludeSemantics(
        child: Transform(
          transform: Matrix4.skewX(-0.32),
          child: Container(width: width, height: height, color: color),
        ),
      ),
    );
  }
}

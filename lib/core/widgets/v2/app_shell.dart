import 'package:deepfitness/app/v2_theme.dart';
import 'package:deepfitness/core/widgets/v2/buttons.dart';
import 'package:deepfitness/core/widgets/v2/glow_background.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// Standard header: optional back button, italic condensed title, subtitle,
/// and optional trailing action button.
class DfTopBar extends StatelessWidget {
  const DfTopBar({
    super.key,
    required this.title,
    this.subtitle,
    this.showBack = true,
    this.onBack,
    this.fallbackRoute = '/',
    this.action,
    this.titleSize = 25,
  });

  final String title;
  final String? subtitle;
  final bool showBack;
  final VoidCallback? onBack;
  final String fallbackRoute;
  final Widget? action;
  final double titleSize;

  @override
  Widget build(BuildContext context) {
    final p = context.df;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        DfSpacing.screen,
        18,
        DfSpacing.screen,
        14,
      ),
      child: Row(
        children: [
          if (showBack) ...[
            IconSquareButton(
              icon: Icons.arrow_back_rounded,
              semanticLabel: 'Back',
              onPressed:
                  onBack ??
                  () {
                    final router = GoRouter.maybeOf(context);
                    if (router != null && router.canPop()) {
                      router.pop();
                    } else if (Navigator.of(context).canPop()) {
                      Navigator.of(context).pop();
                    } else {
                      router?.go(fallbackRoute);
                    }
                  },
            ),
            const SizedBox(width: 12),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  style: DfText.h2(color: p.text).copyWith(fontSize: titleSize),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 3),
                  Text(
                    subtitle!,
                    style: DfText.meta(color: p.textMuted, size: 12),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ],
            ),
          ),
          if (action != null) ...[const SizedBox(width: 12), action!],
        ],
      ),
    );
  }
}

/// Poster page frame: palette ground, subtle purple glow pools, header,
/// scrolling body, optional pinned footer and bottom navigation.
class DfScreen extends StatelessWidget {
  const DfScreen({
    super.key,
    this.header,
    required this.body,
    this.footer,
    this.bottomNav,
    this.bodyPadding = const EdgeInsets.fromLTRB(
      DfSpacing.screen,
      0,
      DfSpacing.screen,
      12,
    ),
    this.scrollable = true,
  });

  final Widget? header;
  final Widget body;
  final Widget? footer;
  final Widget? bottomNav;
  final EdgeInsets bodyPadding;
  final bool scrollable;

  @override
  Widget build(BuildContext context) {
    final p = context.df;
    final content = Padding(padding: bodyPadding, child: body);

    return Scaffold(
      backgroundColor: p.bg,
      body: GlowBackground(
        child: SafeArea(
          bottom: false,
          child: Column(
            children: [
              ?header,
              Expanded(
                child: scrollable
                    ? SingleChildScrollView(
                        physics: const BouncingScrollPhysics(),
                        child: content,
                      )
                    : content,
              ),
              if (footer != null)
                Padding(
                  padding: EdgeInsets.fromLTRB(
                    DfSpacing.screen,
                    6,
                    DfSpacing.screen,
                    bottomNav == null
                        ? MediaQuery.of(context).padding.bottom + 10
                        : 6,
                  ),
                  child: footer!,
                ),
              ?bottomNav,
              if (bottomNav == null && footer == null)
                SizedBox(height: MediaQuery.of(context).padding.bottom),
            ],
          ),
        ),
      ),
    );
  }
}

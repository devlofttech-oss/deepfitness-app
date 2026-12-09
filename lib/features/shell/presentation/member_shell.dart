import 'package:deepfitness/app/v2_theme.dart';
import 'package:deepfitness/core/widgets/offline_banner.dart';
import 'package:deepfitness/core/widgets/v2/bottom_nav.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// Shared five-tab frame for member destinations (`Home · Workouts · Classes ·
/// Progress · Profile`), wrapping content in [OfflineBannerFrame] above the
/// v2 bottom navigation bar.
class MemberShell extends StatelessWidget {
  const MemberShell({super.key, required this.child, required this.location});

  final Widget child;
  final String location;

  @override
  Widget build(BuildContext context) {
    final p = context.df;
    final current = navTabForLocation(location);

    return Scaffold(
      backgroundColor: p.bg,
      body: OfflineBannerFrame(child: child),
      bottomNavigationBar: DfBottomNav(
        current: current,
        onSelect: (tab) => context.go(tab.route),
      ),
    );
  }
}

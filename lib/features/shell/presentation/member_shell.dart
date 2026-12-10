import 'package:deepfitness/app/v2_theme.dart';
import 'package:deepfitness/core/widgets/offline_banner.dart';
import 'package:deepfitness/core/widgets/v2/bottom_nav.dart';
import 'package:deepfitness/features/auth/application/auth_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// Shared five-tab frame for member destinations (`Home · Workouts · Classes ·
/// Progress · Profile`), wrapping content in [OfflineBannerFrame] above the
/// v2 bottom navigation bar.
class MemberShell extends ConsumerWidget {
  const MemberShell({super.key, required this.child, required this.location});

  final Widget child;
  final String location;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.df;
    final photoUrl = ref.watch(
      authControllerProvider.select((a) => a.value?.member?.photoUrl),
    );
    final profileName = ref.watch(
      authControllerProvider.select((a) => a.value?.member?.name),
    );
    final current = navTabForLocation(location);

    return Scaffold(
      backgroundColor: p.bg,
      body: OfflineBannerFrame(child: child),
      bottomNavigationBar: DfBottomNav(
        current: current,
        onSelect: (tab) => context.go(tab.route),
        profilePhotoUrl: photoUrl,
        profileName: profileName,
      ),
    );
  }
}

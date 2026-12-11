import 'package:deepfitness/core/widgets/df_chrome.dart';
import 'package:deepfitness/features/auth/application/auth_controller.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// Shown to a signed-in member who opens a dashboard URL.
///
/// They are not signed out: the member app is one tap away. The rules,
/// not this screen, are what keep a member token out of staff data.
class StaffDeniedScreen extends StatelessWidget {
  const StaffDeniedScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Theme.of(context).colorScheme.surface,
    body: const StaffOnlyMessage(),
  );
}

/// The message itself, also used by the dashboard shell if it is ever
/// built for a role that is not staff.
class StaffOnlyMessage extends ConsumerWidget {
  const StaffOnlyMessage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const DfAppLogo(size: 56, highQuality: true),
            const SizedBox(height: 16),
            Text(
              'Staff portal only',
              style: Theme.of(context).textTheme.headlineSmall,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              'Only Deep Fitness Mysore administrators and trainers can access '
              'the web portal. Please use the Deep Fitness Mysore Android '
              'application from the Google Play Store to sign in as a member.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 24),
            FilledButton(
              onPressed: () {
                if (kIsWeb) {
                  ref.read(authControllerProvider.notifier).signOut();
                } else {
                  context.go('/');
                }
              },
              child: Text(kIsWeb ? 'Sign out & switch account' : 'Go to the app'),
            ),
          ],
        ),
      ),
    );
  }
}

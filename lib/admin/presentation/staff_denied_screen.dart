import 'package:deepfitness/app/colors.dart';
import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

/// Shown to a signed-in member who opens a dashboard URL.
///
/// They are not signed out: the member app is one tap away. The rules,
/// not this screen, are what keep a member token out of staff data.
class StaffDeniedScreen extends StatelessWidget {
  const StaffDeniedScreen({super.key});

  @override
  Widget build(BuildContext context) => const Scaffold(
    backgroundColor: AppColors.surface,
    body: StaffOnlyMessage(),
  );
}

/// The message itself, also used by the dashboard shell if it is ever
/// built for a role that is not staff.
class StaffOnlyMessage extends StatelessWidget {
  const StaffOnlyMessage({super.key});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.lock_outline,
              size: 48,
              color: AppColors.primaryContainer,
            ),
            const SizedBox(height: 16),
            Text(
              'The dashboard is for staff',
              style: Theme.of(context).textTheme.headlineSmall,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              'Your account is a member account. Ask the gym if you need '
              'staff access.',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.onSurfaceVariant),
            ),
            const SizedBox(height: 24),
            FilledButton(
              onPressed: () => context.go('/'),
              child: const Text('Go to the app'),
            ),
          ],
        ),
      ),
    );
  }
}

import 'package:deepfitness/admin/application/admin_controllers.dart';
import 'package:deepfitness/admin/presentation/admin_shell.dart';
import 'package:deepfitness/admin/presentation/admin_ui.dart';
import 'package:deepfitness/admin/presentation/image_field.dart';
import 'package:deepfitness/core/widgets/df_network_image.dart';
import 'package:deepfitness/features/info/application/info_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// Uploads the picture shown in the top card on the member home screen.
class AdminBannerScreen extends ConsumerWidget {
  const AdminBannerScreen({super.key});

  Future<void> _save(BuildContext context, WidgetRef ref, String? url) async {
    final saved = await ref
        .read(adminActionProvider.notifier)
        .run((repository) => repository.saveHomeBanner(url));
    if (!context.mounted) return;
    final removed = url == null || url.trim().isEmpty;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          saved
              ? (removed
                    ? 'Banner removed. Members see the built-in card again.'
                    : 'Banner saved. It shows on the member home card.')
              : 'Could not save the banner.',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final banner = ref.watch(homeBannerProvider);
    final current = banner.asData?.value;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const AdminHeader(
          title: 'Home banner',
          subtitle: 'Upload one picture. It replaces the top card on the member home screen.',
        ),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(28, 0, 28, 24),
            child: AdminSurfaceCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Current card',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 12),
                  if (banner.isLoading)
                    const LinearProgressIndicator()
                  else if (current == null)
                    Text(
                      'No picture yet. Members see the built-in Better Health card.',
                      style: Theme.of(context).textTheme.bodyMedium
                          ?.copyWith(color: AdminPalette.of(context).muted),
                    )
                  else
                    ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: DfNetworkImage(
                        url: current,
                        height: 180,
                        width: 420,
                        fit: BoxFit.cover,
                      ),
                    ),
                  const SizedBox(height: 20),
                  ImageField(
                    folder: 'banners',
                    id: 'home',
                    initialUrl: current,
                    onUploaded: (url) => _save(context, ref, url),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'The picture is compressed before it is stored. Members see it after the next time the app opens.',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  if (current != null) ...[
                    const SizedBox(height: 16),
                    OutlinedButton.icon(
                      onPressed: () => _save(context, ref, null),
                      icon: const Icon(Icons.hide_image_outlined, size: 18),
                      label: const Text('Remove banner'),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

import 'package:deepfitness/app/v2_theme.dart';
import 'package:deepfitness/core/models/gym_info.dart';
import 'package:deepfitness/core/widgets/v2/v2_kit.dart';
import 'package:deepfitness/features/info/application/info_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

/// V2 Gym Information screen (`phase6.png`): live IST open indicator,
/// interactive Google Maps location panel, opening hours, holiday hours note,
/// and tap-to-call / WhatsApp / address links.
class GymInfoScreen extends ConsumerWidget {
  const GymInfoScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.df;
    final gymAsync = ref.watch(gymInfoProvider);

    return DfScreen(
      header: DfTopBar(
        title: 'GYM INFORMATION',
        subtitle: gymAsync.asData?.value.name ?? 'Deep Fitness Mysore',
      ),
      body: gymAsync.when(
        loading: () => const Padding(
          padding: EdgeInsets.only(top: 48),
          child: Center(child: CircularProgressIndicator()),
        ),
        error: (err, _) => DfBanner(
          tone: BannerTone.warning,
          message: 'Could not load gym information: $err',
        ),
        data: (info) {
          final now = DateTime.now();
          final openNow = info.isOpenAt(now);
          final headline = info.headline.trim().isNotEmpty
              ? info.headline.trim()
              : 'Deep Fitness Mysore';
          final address = info.address.trim().isNotEmpty
              ? info.address.trim()
              : 'Saraswathipuram, Mysuru 570009';

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              GestureDetector(
                onTap: () => _openMaps(info),
                child: Semantics(
                  button: true,
                  label: 'Open the gym location in maps',
                  child: GradientPanel(
                    height: 132,
                    beamRight: 36,
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        Row(
                          children: [
                            Icon(
                              Icons.place_outlined,
                              color: p.yellow,
                              size: 19,
                            ),
                            const SizedBox(width: 7),
                            Expanded(
                              child: Text(
                                headline.toUpperCase(),
                                style: DfText.h4(color: p.onHero),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            if (openNow)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: p.success,
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  'OPEN NOW',
                                  style: DfText.eyebrow(
                                    color: p.buttonFg,
                                    size: 9,
                                  ),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          info.mapsUrl.trim().isNotEmpty
                              ? 'Tap to open in maps'
                              : address,
                          style: DfText.meta(color: p.onHeroMuted, size: 11.5),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              if (info.description.trim().isNotEmpty) ...[
                const SizedBox(height: DfSpacing.md),
                DfCard(
                  padding: const EdgeInsets.all(15),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'ABOUT THE GYM',
                        style: DfText.eyebrow(color: p.textMuted, size: 10),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        info.description.trim(),
                        style: DfText.body(color: p.textSoft),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: DfSpacing.lg),
              Text(
                'OPENING HOURS',
                style: DfText.eyebrow(color: p.textMuted, size: 10.5),
              ),
              const SizedBox(height: 10),
              DfCard(
                padding: const EdgeInsets.symmetric(
                  horizontal: 15,
                  vertical: 6,
                ),
                child: info.hours.isEmpty
                    ? Padding(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        child: Text(
                          'Hours will be posted here shortly.',
                          style: DfText.meta(color: p.textMuted),
                        ),
                      )
                    : Column(
                        children: [
                          for (var i = 0; i < info.hours.length; i++)
                            _HourRow(
                              entry: info.hours[i],
                              isOpenNow: info.hours[i].isOpenAt(now),
                              isLast: i == info.hours.length - 1,
                            ),
                        ],
                      ),
              ),
              if (info.holidayHours.trim().isNotEmpty) ...[
                const SizedBox(height: DfSpacing.md),
                DfBanner(
                  icon: Icons.event_note_outlined,
                  message: info.holidayHours.trim(),
                ),
              ],
              const SizedBox(height: DfSpacing.lg),
              Text(
                'GET IN TOUCH',
                style: DfText.eyebrow(color: p.textMuted, size: 10.5),
              ),
              const SizedBox(height: 10),
              if (info.phone.trim().isNotEmpty) ...[
                _ContactTile(
                  icon: Icons.call_outlined,
                  label: 'CALL THE FRONT DESK',
                  value: info.phone.trim(),
                  tint: p.yellow,
                  onTap: () => launchUrl(Uri.parse('tel:${info.phone.trim()}')),
                ),
                const SizedBox(height: 9),
              ],
              if (info.whatsapp.trim().isNotEmpty) ...[
                _ContactTile(
                  icon: Icons.chat_bubble_outline_rounded,
                  label: 'WHATSAPP',
                  value: 'Message the gym',
                  tint: p.success,
                  onTap: () {
                    final uri = _whatsAppUri(info.whatsapp);
                    if (uri != null) {
                      launchUrl(uri, mode: LaunchMode.externalApplication);
                    }
                  },
                ),
                const SizedBox(height: 9),
              ],
              if (info.email.trim().isNotEmpty) ...[
                _ContactTile(
                  icon: Icons.mail_outline_rounded,
                  label: 'EMAIL',
                  value: info.email.trim(),
                  tint: p.purple,
                  onTap: () => launchUrl(Uri.parse('mailto:${info.email.trim()}')),
                ),
                const SizedBox(height: 9),
              ],
              _ContactTile(
                icon: Icons.place_outlined,
                label: 'ADDRESS',
                value: address,
                tint: p.iconTileFg,
                onTap: () => _openMaps(info),
              ),
              const SizedBox(height: 16),
            ],
          );
        },
      ),
    );
  }

  Future<void> _openMaps(GymInfo info) async {
    final url = info.mapsUrl.trim();
    if (url.isNotEmpty) {
      final uri = Uri.tryParse(url);
      if (uri != null) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      }
      return;
    }
    if (info.lat != null && info.lng != null) {
      final uri = Uri.parse(
        'https://maps.google.com/?q=${info.lat},${info.lng}',
      );
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  static Uri? _whatsAppUri(String raw) {
    final trimmed = raw.trim();
    if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      return Uri.tryParse(trimmed);
    }
    final digits = trimmed.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.isEmpty) return null;
    final normalized = digits.length == 10 ? '91$digits' : digits;
    return Uri.parse('https://wa.me/$normalized');
  }
}

class _HourRow extends StatelessWidget {
  const _HourRow({
    required this.entry,
    required this.isOpenNow,
    required this.isLast,
  });

  final GymHoursEntry entry;
  final bool isOpenNow;
  final bool isLast;

  @override
  Widget build(BuildContext context) {
    final p = context.df;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 11),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(
            color: isLast ? Colors.transparent : p.borderFaint,
          ),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              entry.day,
              style: DfText.label(
                color: isOpenNow ? p.text : p.textChipMuted,
                size: 13,
              ),
            ),
          ),
          Text(
            entry.time,
            style: DfText.meta(
              color: isOpenNow ? p.yellow : p.textMuted,
              size: 12.5,
            ),
          ),
          if (isOpenNow) ...[
            const SizedBox(width: 9),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
              decoration: BoxDecoration(
                color: p.success.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                'OPEN',
                style: DfText.eyebrow(color: p.success, size: 9),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _ContactTile extends StatelessWidget {
  const _ContactTile({
    required this.icon,
    required this.label,
    required this.value,
    required this.tint,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final String value;
  final Color tint;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.df;
    return DfCard(
      onTap: onTap,
      padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 13),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: tint.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(11),
            ),
            child: Icon(icon, size: 18, color: tint),
          ),
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: DfText.eyebrow(color: p.textMuted, size: 10),
                ),
                const SizedBox(height: 2),
                Text(value, style: DfText.label(color: p.text)),
              ],
            ),
          ),
          Icon(Icons.chevron_right_rounded, size: 20, color: p.textDim),
        ],
      ),
    );
  }
}

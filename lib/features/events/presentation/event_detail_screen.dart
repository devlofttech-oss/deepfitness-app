import 'package:deepfitness/app/v2_theme.dart';
import 'package:deepfitness/core/models/event.dart';
import 'package:deepfitness/core/repositories/repository_failure.dart';
import 'package:deepfitness/core/widgets/df_network_image.dart';
import 'package:deepfitness/core/widgets/v2/v2_kit.dart';
import 'package:deepfitness/features/auth/application/auth_controller.dart';
import 'package:deepfitness/features/events/domain/event_copy.dart';
import 'package:deepfitness/features/events/presentation/events_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

/// V2 Club Event Detail (`phase5.png`): poster hero, IST date/time, venue +
/// clickable `Map` link, capacity & `rsvpCount going`, 24h reminder note,
/// and `Not going` / `GOING` RSVP toggle footer.
class EventDetailScreen extends ConsumerWidget {
  const EventDetailScreen({super.key, required this.eventId});

  final String eventId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.df;
    final eventAsync = ref.watch(eventProvider(eventId));
    final myRsvps =
        ref.watch(myRsvpsProvider).asData?.value ?? const <String>{};
    final isLapsed = ref.watch(authControllerProvider).value?.isLapsed ?? false;
    final rsvpState = ref.watch(rsvpControllerProvider);
    final isSaving = rsvpState.isLoading;

    final event = eventAsync.asData?.value;
    if (eventAsync.isLoading && event == null) {
      return const DfScreen(
        header: DfTopBar(title: 'EVENT'),
        body: Padding(
          padding: EdgeInsets.only(top: 48),
          child: Center(child: CircularProgressIndicator()),
        ),
      );
    }

    if (event == null) {
      return DfScreen(
        header: const DfTopBar(title: 'EVENT'),
        body: DfCard(
          child: Text(
            'This event could not be found.',
            style: DfText.body(color: p.textMuted),
          ),
        ),
      );
    }

    final going = myRsvps.contains(event.base.id);
    final startsAt = event.startsAt;
    final now = DateTime.now();
    final windowStatus = event.rsvpStatusAt(now);

    return Scaffold(
      backgroundColor: p.bg,
      body: Column(
        children: [
          _EventPosterHeader(
            event: event,
            onBack: () =>
                context.canPop() ? context.pop() : context.go('/events'),
            onShare: () => SharePlus.instance.share(
              ShareParams(
                text:
                    '${event.title} at Deep Fitness Mysore — ${eventDateLine(event)}',
              ),
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(
                DfSpacing.screen,
                16,
                DfSpacing.screen,
                14,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _FactTile(
                    icon: Icons.calendar_today_outlined,
                    main: startsAt == null
                        ? 'Date to be announced'
                        : eventDay(startsAt),
                    sub: eventTimeRange(event),
                  ),
                  const SizedBox(height: 9),
                  _FactTile(
                    icon: Icons.place_outlined,
                    main: event.venue.trim().isNotEmpty
                        ? event.venue.trim()
                        : 'Deep Fitness Mysore',
                    sub: event.venueDetail?.trim() ?? '',
                    actionLabel: (event.mapsUrl?.trim().isNotEmpty ?? false)
                        ? 'Map'
                        : null,
                    onAction: () => _openMap(event.mapsUrl),
                  ),
                  const SizedBox(height: 9),
                  _FactTile(
                    icon: Icons.groups_outlined,
                    main: '${event.rsvpCount} members going',
                    sub: _capacitySubtitle(event),
                  ),
                  if (event.description.trim().isNotEmpty) ...[
                    const SizedBox(height: 15),
                    Text(
                      event.description.trim(),
                      style: DfText.body(color: p.textSoft),
                    ),
                  ],
                  const SizedBox(height: 15),
                  DfBanner(
                    icon: Icons.notifications_none_rounded,
                    message: reminderNote(event, going: going, now: now),
                  ),
                  if (isLapsed) ...[
                    const SizedBox(height: 12),
                    const DfBanner(
                      icon: Icons.lock_clock_outlined,
                      tone: BannerTone.warning,
                      message: 'Membership lapsed · Renew your membership at the gym to RSVP.',
                    ),
                  ],
                ],
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(
              DfSpacing.screen,
              6,
              DfSpacing.screen,
              MediaQuery.of(context).padding.bottom + 16,
            ),
            child: _buildFooter(
              context: context,
              ref: ref,
              event: event,
              going: going,
              isLapsed: isLapsed,
              windowStatus: windowStatus,
              now: now,
              isSaving: isSaving,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFooter({
    required BuildContext context,
    required WidgetRef ref,
    required Event event,
    required bool going,
    required bool isLapsed,
    required RsvpWindowStatus windowStatus,
    required DateTime now,
    required bool isSaving,
  }) {
    if (isLapsed) {
      return SecondaryButton(
        label: 'Renew membership to RSVP',
        tone: SecondaryTone.purple,
        onPressed: () => context.push('/renew'),
      );
    }
    if (windowStatus == RsvpWindowStatus.notOpenYet) {
      return DfBanner(
        icon: Icons.schedule_rounded,
        message: reminderNote(event, going: going, now: now),
      );
    }
    if (windowStatus == RsvpWindowStatus.closed) {
      final started = event.startsAt != null && !now.isBefore(event.startsAt!);
      return DfBanner(
        icon: Icons.event_busy_outlined,
        message: going
            ? (started
                ? 'This event has started — enjoy!'
                : 'You are going — cancellations closed 15 minutes before start.')
            : 'RSVP closed 15 minutes before start.',
      );
    }

    final cannotJoinNew = !going && event.isFull;
    return Row(
      children: [
        Expanded(
          child: SecondaryButton(
            label: 'Not going',
            onPressed: (isSaving || !going)
                ? null
                : () => _toggleRsvp(context, ref, event, currentlyGoing: true),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: PrimaryButton(
            label: going ? 'GOING' : (cannotJoinNew ? 'EVENT FULL' : 'RSVP'),
            icon: going ? Icons.check_rounded : null,
            iconLeading: true,
            isLoading: isSaving,
            onPressed: (isSaving || going || cannotJoinNew)
                ? null
                : () => _toggleRsvp(context, ref, event, currentlyGoing: false),
          ),
        ),
      ],
    );
  }

  Future<void> _toggleRsvp(
    BuildContext context,
    WidgetRef ref,
    Event event, {
    required bool currentlyGoing,
  }) async {
    final ok = await ref
        .read(rsvpControllerProvider.notifier)
        .toggle(
          eventId: event.base.id,
          going: currentlyGoing,
          startsAt: event.startsAt,
        );
    if (!context.mounted) return;
    if (!ok) {
      final err = ref.read(rsvpControllerProvider).error;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            err is RepositoryFailure ? err.message : 'Could not update RSVP.',
          ),
        ),
      );
    } else {
      ref.invalidate(eventProvider(event.base.id));
    }
  }

  Future<void> _openMap(String? url) async {
    final uri = Uri.tryParse(url?.trim() ?? '');
    if (uri == null) return;
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  static String _capacitySubtitle(Event event) {
    final parts = [
      if (event.hasCapacity) 'Capacity ${event.capacity}',
      if (event.audienceNote?.trim().isNotEmpty ?? false)
        event.audienceNote!.trim(),
    ];
    return parts.isEmpty ? 'Open to all members' : parts.join(' · ');
  }
}

class _EventPosterHeader extends StatelessWidget {
  const _EventPosterHeader({
    required this.event,
    required this.onBack,
    required this.onShare,
  });

  final Event event;
  final VoidCallback onBack;
  final VoidCallback onShare;

  @override
  Widget build(BuildContext context) {
    final p = context.df;
    final countdown = eventCountdown(event);
    return SizedBox(
      height: 230,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Container(decoration: BoxDecoration(gradient: p.heroWash)),
          if (event.imageUrl != null)
            Opacity(opacity: 0.3, child: DfNetworkImage(url: event.imageUrl)),
          const LightBeam(right: 44, width: 22, height: 280, top: -40),
          SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: Align(
                alignment: Alignment.topCenter,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    IconSquareButton(
                      icon: Icons.arrow_back_rounded,
                      semanticLabel: 'Back to events',
                      size: 40,
                      background: p.bg.withValues(alpha: 0.55),
                      iconColor: Colors.white,
                      onPressed: onBack,
                    ),
                    IconSquareButton(
                      icon: Icons.ios_share_rounded,
                      semanticLabel: 'Share event',
                      size: 40,
                      background: p.bg.withValues(alpha: 0.55),
                      iconColor: Colors.white,
                      onPressed: onShare,
                    ),
                  ],
                ),
              ),
            ),
          ),
          Positioned(
            left: 20,
            right: 20,
            bottom: 16,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: p.yellow,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    countdown,
                    style: DfText.eyebrow(color: p.buttonFg, size: 10),
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  event.title.toUpperCase(),
                  style: DfText.h1(color: p.onHero),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _FactTile extends StatelessWidget {
  const _FactTile({
    required this.icon,
    required this.main,
    required this.sub,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String main;
  final String sub;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final p = context.df;
    return DfCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: p.iconTileBg,
              borderRadius: BorderRadius.circular(11),
            ),
            child: Icon(icon, size: 18, color: p.iconTileFg),
          ),
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(main, style: DfText.label(color: p.text)),
                if (sub.isNotEmpty) ...[
                  const SizedBox(height: 1),
                  Text(sub, style: DfText.meta(color: p.textDim, size: 11.5)),
                ],
              ],
            ),
          ),
          if (actionLabel != null)
            TextButton(
              onPressed: onAction,
              child: Text(
                actionLabel!,
                style: DfText.label(color: p.yellow, size: 12),
              ),
            ),
        ],
      ),
    );
  }
}

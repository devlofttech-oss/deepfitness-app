import 'package:deepfitness/app/v2_theme.dart';
import 'package:deepfitness/core/models/event.dart';
import 'package:deepfitness/core/widgets/df_network_image.dart';
import 'package:deepfitness/core/widgets/v2/v2_kit.dart';
import 'package:deepfitness/features/auth/application/auth_controller.dart';
import 'package:deepfitness/features/events/domain/event_copy.dart';
import 'package:deepfitness/features/events/presentation/events_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// V2 Club Events screen (`phase5.png`): poster event cards with IST countdown
/// badge, `GOING`/`FULL`/`RSVP` status, venue, and live `rsvpCount going`.
class EventsScreen extends ConsumerWidget {
  const EventsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.df;
    final eventsAsync = ref.watch(upcomingEventsProvider);
    final myRsvps =
        ref.watch(myRsvpsProvider).asData?.value ?? const <String>{};
    final isLapsed = ref.watch(authControllerProvider).value?.isLapsed ?? false;

    return DfScreen(
      header: DfTopBar(
        title: 'CLUB EVENTS',
        subtitle: 'Everything coming up at the gym',
        action: IconSquareButton(
          icon: Icons.calendar_today_outlined,
          semanticLabel: 'My bookings',
          onPressed: () => context.push('/classes/bookings'),
        ),
      ),
      body: eventsAsync.when(
        loading: () => const Padding(
          padding: EdgeInsets.only(top: 48),
          child: Center(child: CircularProgressIndicator()),
        ),
        error: (err, _) => DfBanner(
          tone: BannerTone.warning,
          message: 'Could not load club events: $err',
        ),
        data: (events) {
          if (events.isEmpty) {
            return DfCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('NO UPCOMING EVENTS', style: DfText.h4(color: p.text)),
                  const SizedBox(height: 6),
                  Text(
                    'Community throwdowns, workshops, and Sunday meetups appear here.',
                    style: DfText.body(color: p.textMuted),
                  ),
                ],
              ),
            );
          }

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (isLapsed) ...[
                const DfBanner(
                  icon: Icons.lock_clock_outlined,
                  tone: BannerTone.warning,
                  message: 'Membership lapsed · Renew to RSVP to upcoming club events.',
                ),
                const SizedBox(height: DfSpacing.gap),
              ],
              for (var i = 0; i < events.length; i++) ...[
                if (i > 0) const SizedBox(height: 13),
                _PosterEventCard(
                  event: events[i],
                  isGoing: myRsvps.contains(events[i].base.id),
                  onTap: () => context.push('/events/${events[i].base.id}'),
                ),
              ],
              const SizedBox(height: 16),
            ],
          );
        },
      ),
    );
  }
}

class _PosterEventCard extends StatelessWidget {
  const _PosterEventCard({
    required this.event,
    required this.isGoing,
    required this.onTap,
  });

  final Event event;
  final bool isGoing;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.df;
    final countdown = eventCountdown(event);
    final venueLine = [
      if (event.venue.trim().isNotEmpty) event.venue.trim(),
      if (event.venueDetail?.trim().isNotEmpty ?? false)
        event.venueDetail!.trim(),
    ].join(' · ');

    final windowStatus = event.rsvpStatusAt(DateTime.now());
    final statusLabel = isGoing
        ? 'GOING'
        : switch (windowStatus) {
            RsvpWindowStatus.notOpenYet => 'OPENS 24H BEFORE',
            RsvpWindowStatus.closed => 'RSVP CLOSED',
            RsvpWindowStatus.open => event.isFull ? 'FULL' : 'RSVP',
          };

    return Material(
      color: p.surface,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(
          color: isGoing ? p.yellow.withValues(alpha: 0.55) : p.border,
        ),
      ),
      child: InkWell(
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: 108,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Container(decoration: BoxDecoration(gradient: p.panelWash)),
                  if (event.imageUrl != null)
                    Opacity(
                      opacity: 0.32,
                      child: DfNetworkImage(url: event.imageUrl),
                    ),
                  const LightBeam(right: 38, width: 16, height: 170, top: -30),
                  Positioned(
                    left: 14,
                    top: 13,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: p.bg.withValues(alpha: 0.6),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        countdown,
                        style: DfText.eyebrow(color: Colors.white, size: 10),
                      ),
                    ),
                  ),
                  Positioned(
                    right: 14,
                    top: 13,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: isGoing
                            ? p.yellow
                            : (event.isFull
                                  ? p.danger.withValues(alpha: 0.85)
                                  : p.bg.withValues(alpha: 0.6)),
                        borderRadius: BorderRadius.circular(7),
                      ),
                      child: Text(
                        statusLabel,
                        style: DfText.eyebrow(
                          size: 9.5,
                          color: isGoing ? p.buttonFg : Colors.white,
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    left: 14,
                    right: 14,
                    bottom: 12,
                    child: Text(
                      event.title.toUpperCase(),
                      style: DfText.h3(color: p.onHero),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 13),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          eventDateLine(event),
                          style: DfText.label(color: p.textSoft, size: 12.5),
                        ),
                        if (venueLine.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            venueLine,
                            style: DfText.meta(color: p.textDim, size: 11.5),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    '${event.rsvpCount} going',
                    style: DfText.label(color: p.yellow, size: 12),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

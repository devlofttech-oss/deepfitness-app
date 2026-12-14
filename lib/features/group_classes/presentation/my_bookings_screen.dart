import 'package:deepfitness/app/v2_theme.dart';
import 'package:deepfitness/core/models/booking.dart';
import 'package:deepfitness/core/models/event.dart';
import 'package:deepfitness/core/repositories/repository_failure.dart';
import 'package:deepfitness/core/utils/ist_time.dart';
import 'package:deepfitness/core/widgets/v2/v2_kit.dart';
import 'package:deepfitness/features/events/presentation/events_controller.dart';
import 'package:deepfitness/features/group_classes/domain/class_copy.dart';
import 'package:deepfitness/features/group_classes/presentation/classes_controller.dart';
import 'package:deepfitness/features/group_classes/presentation/classes_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

const _monthsAbbr = [
  'JAN',
  'FEB',
  'MAR',
  'APR',
  'MAY',
  'JUN',
  'JUL',
  'AUG',
  'SEP',
  'OCT',
  'NOV',
  'DEC',
];

/// My bookings: class spots, waitlist places and club events the member
/// is going to, in date order, with past and cancelled classes under PAST.
class MyBookingsScreen extends ConsumerStatefulWidget {
  const MyBookingsScreen({super.key});

  @override
  ConsumerState<MyBookingsScreen> createState() => _MyBookingsScreenState();
}

class _MyBookingsScreenState extends ConsumerState<MyBookingsScreen> {
  int _segment = 0; // 0 = UPCOMING, 1 = PAST

  @override
  Widget build(BuildContext context) {
    final p = context.df;
    final bookingsAsync = ref.watch(allMyBookingsProvider);
    final events =
        ref.watch(upcomingEventsProvider).asData?.value ?? const <Event>[];
    final myRsvps = ref.watch(myRsvpsProvider).asData?.value ?? const {};
    final now = DateTime.now();

    final goingTo = [
      for (final e in events)
        if (myRsvps.contains(e.base.id) &&
            (e.startsAt == null || e.startsAt!.isAfter(now)))
          e,
    ];

    final all = bookingsAsync.asData?.value ?? const <Booking>[];
    final upcoming = <Booking>[];
    final past = <Booking>[];
    for (final b in all) {
      final started = b.startsAt != null && b.startsAt!.isBefore(now);
      if (b.status == BookingStatus.cancelled || started) {
        past.add(b);
      } else {
        upcoming.add(b);
      }
    }
    final waitlisted = upcoming
        .where((b) => b.status == BookingStatus.waitlisted)
        .length;

    // Classes and events share one list, soonest first; past is newest first.
    final items = <({DateTime? at, Widget card})>[
      if (_segment == 0) ...[
        for (final b in upcoming)
          (at: b.startsAt, card: _BookingCard(booking: b, now: now)),
        for (final e in goingTo) (at: e.startsAt, card: _EventCard(event: e)),
      ] else
        for (final b in past)
          (at: b.startsAt, card: _BookingCard(booking: b, now: now)),
    ];
    final far = DateTime(9999);
    items.sort((a, b) {
      final cmp = (a.at ?? far).compareTo(b.at ?? far);
      return _segment == 0 ? cmp : -cmp;
    });

    return DfScreen(
      header: DfTopBar(
        title: 'MY BOOKINGS',
        subtitle: bookingsSubtitle(
          upcoming: upcoming.length - waitlisted + goingTo.length,
          waitlisted: waitlisted,
        ),
      ),
      body: bookingsAsync.when(
        loading: () => const Padding(
          padding: EdgeInsets.only(top: 48),
          child: Center(child: CircularProgressIndicator()),
        ),
        error: (err, _) => const DfBanner(
          tone: BannerTone.warning,
          message: 'Could not load your bookings. Check your connection.',
        ),
        data: (_) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SegmentedControl(
              items: const ['UPCOMING', 'PAST'],
              selectedIndex: _segment,
              height: 38,
              onChanged: (i) => setState(() => _segment = i),
            ),
            const SizedBox(height: 14),
            if (items.isEmpty)
              DfCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _segment == 0
                          ? 'NO UPCOMING BOOKINGS'
                          : 'NO PAST BOOKINGS',
                      style: DfText.h4(color: p.text),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      _segment == 0
                          ? 'Book a spot from the live schedule or RSVP to a club event.'
                          : 'Classes you have been to or cancelled appear here.',
                      style: DfText.body(color: p.textMuted),
                    ),
                  ],
                ),
              )
            else
              for (final item in items) ...[
                item.card,
                const SizedBox(height: 11),
              ],
            const SizedBox(height: 2),
            const DfBanner(
              message: 'Cancel at least two hours ahead so a waitlisted member can take the slot.',
            ),
            const SizedBox(height: 16),
          ],
        ),
      ),
      footer: PrimaryButton(
        label: 'BOOK ANOTHER CLASS',
        icon: Icons.arrow_forward_rounded,
        onPressed: () {
          ref.read(classesTabProvider.notifier).select(ClassesTab.booking);
          context.go('/classes');
        },
      ),
    );
  }
}

/// The shared frame of a booking card: date block, title, line, badge,
/// then whatever sits underneath.
class _CardFrame extends StatelessWidget {
  const _CardFrame({
    required this.at,
    required this.title,
    required this.meta,
    required this.badge,
    required this.badgeFg,
    required this.badgeBg,
    this.accent,
    this.muted = false,
    this.below = const [],
  });

  final DateTime? at;
  final String title;
  final String meta;
  final String badge;
  final Color badgeFg;
  final Color badgeBg;
  final Color? accent;
  final bool muted;
  final List<Widget> below;

  @override
  Widget build(BuildContext context) {
    final p = context.df;
    final ist = at == null ? null : toIst(at!);
    return DfCard(
      padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 14),
      background: muted ? p.surfaceMuted : p.surface,
      borderColor: muted ? p.borderFaint : null,
      leadingAccent: accent,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 40,
                child: Column(
                  children: [
                    Text(
                      ist == null ? '—' : _monthsAbbr[ist.month - 1],
                      style: DfText.eyebrow(color: p.yellow, size: 9.5),
                    ),
                    Text(
                      ist == null ? '' : ist.day.toString().padLeft(2, '0'),
                      style: DfText.number(
                        26,
                        color: muted ? p.textDim : p.text,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: DfText.h4(color: muted ? p.textDim : p.text)
                          .copyWith(fontSize: 17),
                    ),
                    if (meta.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        meta,
                        style: DfText.meta(color: p.textDim, size: 11.5),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
                decoration: BoxDecoration(
                  color: badgeBg,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  badge,
                  style: DfText.eyebrow(color: badgeFg, size: 9),
                ),
              ),
            ],
          ),
          ...below,
        ],
      ),
    );
  }
}

class _BookingCard extends ConsumerWidget {
  const _BookingCard({required this.booking, required this.now});

  final Booking booking;
  final DateTime now;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.df;
    final startsAt = booking.startsAt;
    final started = startsAt != null && startsAt.isBefore(now);
    final cancelled = booking.status == BookingStatus.cancelled;
    final waitlisted = booking.status == BookingStatus.waitlisted;
    final attended = booking.isAttendedAt(now);
    final isPast = cancelled || started;

    final outcome = cancelled
        ? 'cancelled'
        : attended
        ? 'attended'
        : waitlisted
        ? 'stayed on waitlist'
        : 'missed';
    final meta = [
      if (startsAt != null) formatIstTime12(startsAt),
      if (coachLabel(booking.instructor).isNotEmpty)
        coachLabel(booking.instructor),
      if (isPast)
        outcome
      else if (booking.durationMins > 0)
        '${booking.durationMins} min',
    ].join(' · ');

    final (String badge, Color fg, Color bg) = cancelled
        ? ('CANCELLED', p.danger, p.danger.withValues(alpha: 0.14))
        : isPast
        ? (attended ? 'DONE' : 'PAST', p.textDim, p.borderFaint)
        : waitlisted
        ? (
            'WAITLIST ${booking.position}',
            p.textLilac,
            p.purple.withValues(alpha: 0.22),
          )
        : ('BOOKED', p.yellow, p.yellow.withValues(alpha: 0.16));

    return _CardFrame(
      at: startsAt,
      title: booking.classTitle.isNotEmpty
          ? booking.classTitle.toUpperCase()
          : 'GROUP CLASS',
      meta: meta,
      badge: badge,
      badgeFg: fg,
      badgeBg: bg,
      muted: isPast,
      accent: isPast ? null : (waitlisted ? p.purple : p.yellow),
      below: [
        if (!isPast && waitlisted) ...[
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
            decoration: BoxDecoration(
              color: p.purple.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              waitlistNote(booking.position),
              style: DfText.meta(color: p.textLilac, size: 11.5),
            ),
          ),
        ],
        if (!isPast) ...[
          const SizedBox(height: 12),
          Builder(
            builder: (context) {
              final rsvpOpen =
                  startsAt == null ||
                  !startsAt.difference(now).isNegative &&
                      startsAt.difference(now) > const Duration(minutes: 15);
              return Row(
                children: [
                  Expanded(
                    child: SecondaryButton(
                      label: !rsvpOpen
                          ? 'Cancellation closed'
                          : (waitlisted ? 'Leave waitlist' : 'Cancel booking'),
                      height: 40,
                      onPressed: rsvpOpen
                          ? () => _confirmCancel(context, ref)
                          : null,
                    ),
                  ),
                  if (booking.classId.isNotEmpty) ...[
                    const SizedBox(width: 9),
                    Expanded(
                      child: SecondaryButton(
                        label: 'Details',
                        height: 40,
                        tone: SecondaryTone.purple,
                        onPressed: () =>
                            context.push('/classes/${booking.classId}'),
                      ),
                    ),
                  ],
                ],
              );
            },
          ),
        ],
      ],
    );
  }

  Future<void> _confirmCancel(BuildContext context, WidgetRef ref) async {
    final waitlisted = booking.status == BookingStatus.waitlisted;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(waitlisted ? 'Leave waitlist?' : 'Cancel booking?'),
        content: Text(
          waitlisted
              ? 'Remove yourself from the waitlist for ${booking.classTitle}?'
              : 'Release your spot in ${booking.classTitle} for another member?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Keep'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Confirm'),
          ),
        ],
      ),
    );
    if (confirm != true || !context.mounted) return;
    final ok = await ref
        .read(bookingControllerProvider.notifier)
        .cancel(booking.sessionId);
    if (!context.mounted) return;
    if (!ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Cancellations close 15 minutes before class starts.'),
        ),
      );
    }
  }
}

class _EventCard extends ConsumerWidget {
  const _EventCard({required this.event});

  final Event event;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.df;
    final going = event.rsvpCount;
    final meta = [
      if (event.startsAt != null) formatIstTime12(event.startsAt!),
      'Club event',
      if (going > 0) '$going going',
    ].join(' · ');

    return _CardFrame(
      at: event.startsAt,
      title: event.title.toUpperCase(),
      meta: meta,
      badge: 'GOING',
      badgeFg: p.yellow,
      badgeBg: p.yellow.withValues(alpha: 0.16),
      accent: p.yellow,
      below: [
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: SecondaryButton(
                label: 'Change RSVP',
                height: 40,
                onPressed: () => _confirmUnRsvp(context, ref),
              ),
            ),
            const SizedBox(width: 9),
            Expanded(
              child: SecondaryButton(
                label: 'Details',
                height: 40,
                tone: SecondaryTone.purple,
                onPressed: () => context.push('/events/${event.base.id}'),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Future<void> _confirmUnRsvp(BuildContext context, WidgetRef ref) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Not going any more?'),
        content: Text('Cancel your RSVP for ${event.title}?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Keep'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Cancel RSVP'),
          ),
        ],
      ),
    );
    if (confirm != true || !context.mounted) return;
    final ok = await ref
        .read(rsvpControllerProvider.notifier)
        .toggle(eventId: event.base.id, going: true, startsAt: event.startsAt);
    if (!ok && context.mounted) {
      final err = ref.read(rsvpControllerProvider).error;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            err is RepositoryFailure
                ? err.message
                : 'Could not change your RSVP.',
          ),
        ),
      );
    }
  }
}

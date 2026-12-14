import 'package:deepfitness/app/v2_theme.dart';
import 'package:deepfitness/core/models/booking.dart';
import 'package:deepfitness/core/models/class_session.dart';
import 'package:deepfitness/core/models/event.dart' show RsvpWindowStatus;
import 'package:deepfitness/core/models/group_class.dart';
import 'package:deepfitness/core/repositories/repository_failure.dart';
import 'package:deepfitness/core/utils/ist_time.dart';
import 'package:deepfitness/core/widgets/df_network_image.dart';
import 'package:deepfitness/core/widgets/v2/v2_kit.dart';
import 'package:deepfitness/features/auth/application/auth_controller.dart';
import 'package:deepfitness/features/group_classes/domain/booking_decision.dart';
import 'package:deepfitness/features/group_classes/presentation/classes_controller.dart';
import 'package:deepfitness/features/group_classes/presentation/video_player_view.dart';
import 'package:deepfitness/features/workout_plan/presentation/workout_ui_helpers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// V2 Group Class Detail: embedded video/cover, coach/category/level tags,
/// link to full player view, and live upcoming sessions with booking & waitlist.
class ClassDetailScreen extends ConsumerWidget {
  const ClassDetailScreen({super.key, required this.classId});

  final String classId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.df;
    final classAsync = ref.watch(groupClassProvider(classId));
    final sessionsAsync = ref.watch(classSessionsProvider(classId));
    final bookings = ref.watch(myBookingsProvider).asData?.value ?? const {};
    final isLapsed = ref.watch(authControllerProvider).value?.isLapsed ?? false;

    return DfScreen(
      header: DfTopBar(
        title: (classAsync.asData?.value?.title ?? 'CLASS').toUpperCase(),
        subtitle: classAsync.asData?.value?.instructor,
      ),
      body: classAsync.when(
        loading: () => const Padding(
          padding: EdgeInsets.only(top: 48),
          child: Center(child: CircularProgressIndicator()),
        ),
        error: (err, _) => DfBanner(
          tone: BannerTone.warning,
          message: 'Could not load class: $err',
        ),
        data: (data) {
          if (data == null) {
            return DfCard(
              child: Text(
                'That class is no longer listed.',
                style: DfText.body(color: p.textMuted),
              ),
            );
          }

          final tags = [
            if (data.category.trim().isNotEmpty) data.category.trim(),
            if (data.level.trim().isNotEmpty) data.level.trim(),
            if (data.durationMins > 0) '${data.durationMins} min',
          ];

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (data.hasVideo) ...[
                ClipRRect(
                  borderRadius: BorderRadius.circular(DfSpacing.rPanel),
                  child: VideoPlayerView(groupClass: data),
                ),
                const SizedBox(height: 10),
                SecondaryButton(
                  label: 'OPEN FULL PLAYER & SAVE',
                  tone: SecondaryTone.purple,
                  icon: Icons.ondemand_video_rounded,
                  height: 44,
                  onPressed: () => context.push('/classes/video/${data.id}'),
                ),
              ] else if (data.thumbnailUrl != null)
                ClipRRect(
                  borderRadius: BorderRadius.circular(DfSpacing.rPanel),
                  child: AspectRatio(
                    aspectRatio: 16 / 9,
                    child: DfNetworkImage(url: data.thumbnailUrl),
                  ),
                ),
              if (tags.isNotEmpty) ...[
                const SizedBox(height: DfSpacing.md),
                Wrap(
                  spacing: 7,
                  runSpacing: 7,
                  children: [
                    for (final tag in tags)
                      WorkoutStatusPill(
                        label: tag.toUpperCase(),
                        foreground: p.textLilac,
                        background: p.surfaceRaised,
                        borderColor: p.borderStrong,
                      ),
                  ],
                ),
              ],
              if (data.description.trim().isNotEmpty) ...[
                const SizedBox(height: DfSpacing.md),
                Text(
                  data.description.trim(),
                  style: DfText.body(color: p.textSoft),
                ),
              ],
              const SizedBox(height: DfSpacing.lg),
              const SectionHeader(title: 'UPCOMING SESSIONS'),
              if (isLapsed) ...[
                const DfBanner(
                  icon: Icons.lock_clock_outlined,
                  tone: BannerTone.warning,
                  message: 'Your membership has lapsed. Renew to reserve class spots.',
                ),
                const SizedBox(height: DfSpacing.md),
              ],
              sessionsAsync.when(
                loading: () => const Padding(
                  padding: EdgeInsets.all(20),
                  child: Center(child: CircularProgressIndicator()),
                ),
                error: (err, _) => DfBanner(
                  tone: BannerTone.warning,
                  message: 'Could not load sessions: $err',
                ),
                data: (rawSessions) {
                  final sessions = rawSessions
                      .where((s) => s.published)
                      .toList(growable: false);
                  if (sessions.isEmpty) {
                    return DfCard(
                      child: Text(
                        'No upcoming sessions scheduled for ${data.title} yet.',
                        style: DfText.body(color: p.textMuted),
                      ),
                    );
                  }
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (var i = 0; i < sessions.length; i++) ...[
                        if (i > 0) const SizedBox(height: 10),
                        _SessionBookingCard(
                          session: sessions[i],
                          groupClass: data,
                          booking: bookings[sessions[i].id],
                          isLapsed: isLapsed,
                        ),
                      ],
                    ],
                  );
                },
              ),
              const SizedBox(height: 16),
            ],
          );
        },
      ),
    );
  }
}

class _SessionBookingCard extends ConsumerWidget {
  const _SessionBookingCard({
    required this.session,
    required this.groupClass,
    required this.booking,
    required this.isLapsed,
  });

  final ClassSession session;
  final GroupClass groupClass;
  final Booking? booking;
  final bool isLapsed;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.df;
    final startsAt = session.startsAt;
    final now = DateTime.now();
    final window = classRsvpWindowStatus(startsAt, now);
    final isBooked = booking?.status == BookingStatus.booked;
    final isWaitlisted = booking?.status == BookingStatus.waitlisted;
    final spotsLeft = (session.capacity - session.bookedCount).clamp(
      0,
      session.capacity,
    );

    return SkewCard(
      accentBar: isBooked ? p.yellow : (isWaitlisted ? p.purple : null),
      borderColor: isBooked ? p.yellow.withValues(alpha: 0.5) : null,
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  startsAt == null ? 'TBA' : formatIst(startsAt),
                  style: DfText.h4(color: p.text),
                ),
                const SizedBox(height: 3),
                Text(
                  [
                    if (session.instructor.trim().isNotEmpty)
                      session.instructor.trim(),
                    if (isBooked)
                      'Confirmed seat'
                    else if (isWaitlisted)
                      'Waitlist #${booking!.position}'
                    else if (spotsLeft > 0)
                      '$spotsLeft of ${session.capacity} spots left'
                    else
                      'Full · ${session.waitlistCount} in queue',
                    if (window == RsvpWindowStatus.notOpenYet)
                      'RSVP opens 24h before'
                    else if (window == RsvpWindowStatus.closed)
                      'RSVP closed',
                  ].join(' · '),
                  style: DfText.meta(color: p.textDim, size: 11.5),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          if (isBooked || isWaitlisted)
            SecondaryButton(
              label: window == RsvpWindowStatus.closed
                  ? 'Locked'
                  : (isWaitlisted ? 'Leave queue' : 'Cancel RSVP'),
              expand: false,
              height: 40,
              tone: SecondaryTone.danger,
              onPressed: window == RsvpWindowStatus.open
                  ? () => _cancel(context, ref)
                  : null,
            )
          else
            PrimaryButton(
              label: window == RsvpWindowStatus.notOpenYet
                  ? 'OPENS 24H BEFORE'
                  : window == RsvpWindowStatus.closed
                  ? 'RSVP CLOSED'
                  : (session.isFull ? 'JOIN QUEUE' : 'RSVP'),
              expand: false,
              height: 40,
              onPressed:
                  (isLapsed ||
                      session.isCancelled ||
                      window != RsvpWindowStatus.open)
                  ? null
                  : () => _book(context, ref),
            ),
        ],
      ),
    );
  }

  Future<void> _book(BuildContext context, WidgetRef ref) async {
    final decision = await ref
        .read(bookingControllerProvider.notifier)
        .book(session.id);
    if (!context.mounted) return;
    if (decision == null) {
      final err = ref.read(bookingControllerProvider).error;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            err is RepositoryFailure ? err.message : 'Could not book slot.',
          ),
        ),
      );
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          decision.isWaitlisted
              ? 'Joined waitlist (#${decision.position}).'
              : 'Booked ${groupClass.title}!',
        ),
      ),
    );
  }

  Future<void> _cancel(BuildContext context, WidgetRef ref) async {
    final ok = await ref
        .read(bookingControllerProvider.notifier)
        .cancel(session.id);
    if (!context.mounted) return;
    if (!ok) {
      final err = ref.read(bookingControllerProvider).error;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            err is RepositoryFailure ? err.message : 'Could not cancel booking.',
          ),
        ),
      );
    }
  }
}

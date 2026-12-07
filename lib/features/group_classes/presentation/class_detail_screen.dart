import 'package:deepfitness/core/haptics.dart';
import 'package:deepfitness/app/colors.dart';
import 'package:deepfitness/core/models/booking.dart';
import 'package:deepfitness/core/models/class_session.dart';
import 'package:deepfitness/core/models/group_class.dart';
import 'package:deepfitness/core/repositories/repository_failure.dart';
import 'package:deepfitness/core/services/analytics_events.dart';
import 'package:deepfitness/core/widgets/df_chrome.dart';
import 'package:deepfitness/core/widgets/df_network_image.dart';
import 'package:deepfitness/features/auth/application/auth_controller.dart';
import 'package:deepfitness/features/group_classes/data/group_class_repository.dart';
import 'package:deepfitness/features/group_classes/presentation/classes_controller.dart';
import 'package:deepfitness/features/group_classes/presentation/video_player_view.dart';
import 'package:deepfitness/core/utils/ist_time.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

/// One class: the video, and the sessions a member can book a place in.
class ClassDetailScreen extends ConsumerWidget {
  const ClassDetailScreen({super.key, required this.classId});

  final String classId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final groupClass = ref.watch(groupClassProvider(classId));
    final sessions = ref.watch(classSessionsProvider(classId));
    final bookings = ref.watch(myBookingsProvider).value ?? const {};

    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: AppBar(title: DfBrandTitle(groupClass.value?.title ?? 'Class')),
      body: SafeArea(
        child: groupClass.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (_, _) =>
              const Center(child: Text('Could not load this class.')),
          data: (data) => data == null
              ? const Center(child: Text('That class is no longer listed.'))
              : ListView(
                  padding: EdgeInsets.zero,
                  children: [
                    if (data.hasVideo)
                      VideoPlayerView(groupClass: data)
                    else if (data.thumbnailUrl != null)
                      AspectRatio(
                        aspectRatio: 16 / 9,
                        child: DfNetworkImage(url: data.thumbnailUrl),
                      ),
                    if (data.hasVideo) _VideoActionsRow(groupClass: data),
                    Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (data.instructor.isNotEmpty) ...[
                            Row(
                              children: [
                                Icon(
                                  Icons.person_outline,
                                  size: 16,
                                  color: AppColors.onSurfaceVariant,
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  data.instructor,
                                  style: TextStyle(
                                    color: AppColors.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                          ],
                          if (data.description.isNotEmpty) ...[
                            Text(data.description),
                            const SizedBox(height: 24),
                          ],
                          Text(
                            'LIVE SESSIONS',
                            style: Theme.of(context).textTheme.headlineSmall,
                          ),
                          if (ref
                                  .watch(authControllerProvider)
                                  .value
                                  ?.isLapsed ??
                              false) ...[
                            const SizedBox(height: 12),
                            const DfLapsedBanner(),
                          ],
                          const SizedBox(height: 12),
                          sessions.when(
                            loading: () => const Center(
                              child: Padding(
                                padding: EdgeInsets.all(24),
                                child: CircularProgressIndicator(),
                              ),
                            ),
                            error: (_, _) => Text(
                              'Could not load the timetable.',
                              style: TextStyle(
                                color: AppColors.onSurfaceVariant,
                              ),
                            ),
                            data: (list) => list.isEmpty
                                ? Text(
                                    'Nothing scheduled right now.',
                                    style: TextStyle(
                                      color: AppColors.onSurfaceVariant,
                                    ),
                                  )
                                : Column(
                                    children: [
                                      for (final session in list)
                                        Padding(
                                          padding: const EdgeInsets.only(
                                            bottom: 12,
                                          ),
                                          child: _SessionTile(
                                            session: session,
                                            booking: bookings[session.id],
                                            defaultInstructor: data.instructor,
                                          ),
                                        ),
                                    ],
                                  ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}

class _SessionTile extends ConsumerWidget {
  const _SessionTile({
    required this.session,
    this.booking,
    this.defaultInstructor = '',
  });

  final ClassSession session;
  final Booking? booking;
  final String defaultInstructor;

  String get _instructor =>
      session.instructor.isNotEmpty ? session.instructor : defaultInstructor;

  Future<void> _book(BuildContext context, WidgetRef ref) async {
    final decision = await ref
        .read(bookingControllerProvider.notifier)
        .book(session.id);

    if (!context.mounted) return;
    if (decision != null) Haptics.success();

    final error = ref.read(bookingControllerProvider).error;
    final message = decision == null
        ? (error is RepositoryFailure
              ? error.message
              : 'Could not book that. Try again.')
        : decision.isWaitlisted
        ? "The class is full. You're number ${decision.position} on the waitlist."
        : "You're booked in.";

    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _cancel(BuildContext context, WidgetRef ref) async {
    final ok = await ref
        .read(bookingControllerProvider.notifier)
        .cancel(session.id);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          ok ? 'Your place has been given up.' : 'Could not cancel. Try again.',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final busy = ref.watch(bookingControllerProvider).isLoading;
    final starts = session.startsAt;
    final current = booking;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  starts == null ? 'Time to be confirmed' : formatIst(starts),
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 4),
                Text(
                  _subtitle(current),
                  style: TextStyle(
                    color: current?.status == BookingStatus.waitlisted
                        ? AppColors.primaryContainer
                        : AppColors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          if (busy)
            const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          else if (current != null)
            TextButton(
              onPressed: () => _cancel(context, ref),
              child: const Text('Cancel'),
            )
          else
            FilledButton(
              onPressed: () => _book(context, ref),
              // A full session still books: it joins the waitlist, which
              // the label says plainly rather than leaving a dead button.
              child: Text(session.isFull ? 'Join waitlist' : 'Book'),
            ),
        ],
      ),
    );
  }

  String _subtitle(Booking? current) {
    if (current?.status == BookingStatus.waitlisted) {
      return 'Waitlisted, number ${current!.position}';
    }
    if (current?.status == BookingStatus.booked) {
      return "You're booked in";
    }
    if (_instructor.isNotEmpty && !session.isFull) {
      return '$_instructor · ${session.placesLeft} places left';
    }
    if (session.isFull) {
      return 'Full · ${session.waitlistCount} waiting';
    }
    return '${session.placesLeft} places left';
  }
}

class _VideoActionsRow extends ConsumerWidget {
  const _VideoActionsRow({required this.groupClass});

  final GroupClass groupClass;

  Future<void> _openDriveLink(BuildContext context, WidgetRef ref) async {
    final uri = Uri.tryParse(groupClass.openUrl);
    if (uri == null) return;

    ref.read(analyticsEventsProvider).classVideoPlayed(groupClass.id);
    final launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!launched && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not open the Google Drive link.')),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: SizedBox(
        width: double.infinity,
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (groupClass.videoProvider == VideoProvider.drive)
              TextButton.icon(
                onPressed: () => _openDriveLink(context, ref),
                icon: const Icon(Icons.open_in_new, size: 18),
                label: const Text('Open Drive link'),
              )
            else
              const SizedBox.shrink(),
            _ReportVideoButton(groupClass: groupClass),
          ],
        ),
      ),
    );
  }
}

/// Lets a member say the video will not play, once per class.
class _ReportVideoButton extends ConsumerStatefulWidget {
  const _ReportVideoButton({required this.groupClass});

  final GroupClass groupClass;

  @override
  ConsumerState<_ReportVideoButton> createState() => _ReportVideoButtonState();
}

class _ReportVideoButtonState extends ConsumerState<_ReportVideoButton> {
  bool _busy = false;
  bool _sent = false;

  Future<void> _report() async {
    final memberId = ref.read(authControllerProvider).value?.member?.id;
    if (memberId == null) return;

    setState(() => _busy = true);
    String message;
    try {
      final filed = await ref
          .read(groupClassRepositoryProvider)
          .reportBrokenVideo(groupClass: widget.groupClass, memberId: memberId);
      message = filed
          ? 'Thanks. We will look at the video.'
          : 'You have already reported this video. We are on it.';
      _sent = true;
    } on RepositoryFailure catch (failure) {
      message = failure.message;
    }
    if (!mounted) return;
    setState(() => _busy = false);
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerRight,
      child: TextButton.icon(
        onPressed: _busy || _sent ? null : _report,
        icon: const Icon(Icons.flag_outlined, size: 18),
        label: Text(_sent ? 'Reported' : 'Video not working?'),
      ),
    );
  }
}

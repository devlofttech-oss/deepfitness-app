import 'package:deepfitness/app/colors.dart';
import 'package:deepfitness/core/constants/app_constants.dart';
import 'package:deepfitness/core/repositories/repository_failure.dart';
import 'package:deepfitness/core/widgets/df_card.dart';
import 'package:deepfitness/core/widgets/df_chrome.dart';
import 'package:deepfitness/core/models/event.dart';
import 'package:deepfitness/features/auth/application/auth_controller.dart';
import 'package:deepfitness/features/events/presentation/events_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// Upcoming gym events, with an RSVP on each.
class EventsScreen extends ConsumerStatefulWidget {
  const EventsScreen({super.key});

  @override
  ConsumerState<EventsScreen> createState() => _EventsScreenState();
}

class _EventsScreenState extends ConsumerState<EventsScreen> {
  final _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
  }

  @override
  void dispose() {
    _scrollController
      ..removeListener(_onScroll)
      ..dispose();
    super.dispose();
  }

  /// Asks for the next page a little before the end, so the list does not
  /// visibly stall at the bottom.
  void _onScroll() {
    final position = _scrollController.position;
    if (position.pixels >= position.maxScrollExtent - 400) {
      ref.read(upcomingEventsProvider.notifier).loadMore();
    }
  }

  @override
  Widget build(BuildContext context) {
    final events = ref.watch(upcomingEventsProvider);
    final rsvps = ref.watch(myRsvpsProvider).value ?? const <String>{};
    final isLapsed = ref.watch(authControllerProvider).value?.isLapsed ?? false;
    final capped = ref.read(upcomingEventsProvider.notifier).capped;

    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: AppBar(title: const Text('EVENTS')),
      body: SafeArea(
        child: Column(
          children: [
            if (isLapsed)
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  Insets.margin,
                  Insets.md,
                  Insets.margin,
                  0,
                ),
                child: DfLapsedBanner(onTap: () => context.push('/renew')),
              ),
            Expanded(
              child: events.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (_, _) => const DfMessage(
                  icon: Icons.wifi_off,
                  title: 'Could not load events',
                  body: 'Check your connection and try again.',
                ),
                data: (list) => list.isEmpty
                    ? const DfMessage(
                        icon: Icons.event_busy,
                        title: 'Nothing coming up',
                        body: 'New gym events will show up here.',
                      )
                    : RefreshIndicator(
                        onRefresh: () async =>
                            ref.invalidate(upcomingEventsProvider),
                        child: ListView.separated(
                          controller: _scrollController,
                          padding: const EdgeInsets.fromLTRB(
                            Insets.margin,
                            Insets.md,
                            Insets.margin,
                            Insets.xl,
                          ),
                          itemCount: list.length + (capped ? 1 : 0),
                          separatorBuilder: (_, _) =>
                              const SizedBox(height: Insets.sm),
                          itemBuilder: (context, index) => index == list.length
                              ? Text(
                                  AppConstants.eventsCappedMessage,
                                  style: TextStyle(color: AppColors.outline),
                                )
                              : _EventCard(
                                  event: list[index],
                                  going: rsvps.contains(list[index].id),
                                ),
                        ),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EventCard extends ConsumerWidget {
  const _EventCard({required this.event, required this.going});

  final Event event;
  final bool going;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = DateTime.now();
    final open = event.rsvpOpenAt(now);
    final when = eventWhenLabel(event);

    return Material(
      color: AppColors.surfaceContainerLow,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => context.push('/events/${event.id}'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (event.imageUrl != null)
              Image.network(
                event.imageUrl!,
                height: 150,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => const SizedBox.shrink(),
              ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    event.title.toUpperCase(),
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    [
                      if (event.isInProgressAt(now)) 'Happening now',
                      if (when.isNotEmpty) when,
                      if (event.venue.isNotEmpty) event.venue,
                    ].join(' · '),
                    style: TextStyle(color: AppColors.onSurfaceVariant),
                  ),
                  if (event.description.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Text(
                      event.description,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                  const SizedBox(height: 16),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: FilledButton.tonalIcon(
                      // Closed once the event has started; the rules
                      // refuse a late change as well.
                      onPressed: !open
                          ? null
                          : () async {
                              final ok = await ref
                                  .read(rsvpControllerProvider.notifier)
                                  .toggle(
                                    eventId: event.id,
                                    going: going,
                                    startsAt: event.startsAt,
                                  );
                              if (!context.mounted || ok) return;
                              final error = ref
                                  .read(rsvpControllerProvider)
                                  .error;
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    error is RepositoryFailure
                                        ? error.message
                                        : 'Could not update RSVP. Try again.',
                                  ),
                                ),
                              );
                            },
                      icon: Icon(
                        !open
                            ? Icons.lock_outline
                            : going
                            ? Icons.check_circle
                            : Icons.add_circle_outline,
                      ),
                      label: Text(
                        !open
                            ? (going ? "You're going · closed" : 'RSVPs closed')
                            : going
                            ? "You're going"
                            : 'Count me in',
                      ),
                      style: FilledButton.styleFrom(
                        backgroundColor: going
                            ? AppColors.success.withValues(alpha: 0.18)
                            : AppColors.surfaceContainerHighest,
                        foregroundColor: going
                            ? AppColors.success
                            : AppColors.primaryContainer,
                      ),
                    ),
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

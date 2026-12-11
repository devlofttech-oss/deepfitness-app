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
import 'package:deepfitness/features/group_classes/domain/class_copy.dart';
import 'package:deepfitness/features/group_classes/presentation/classes_controller.dart';
import 'package:deepfitness/features/workout_plan/presentation/workout_ui_helpers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// Which half of the Classes tab is showing.
final classesTabProvider = NotifierProvider<ClassesTabController, ClassesTab>(
  ClassesTabController.new,
);

enum ClassesTab { videos, booking }

class ClassesTabController extends Notifier<ClassesTab> {
  @override
  ClassesTab build() => ClassesTab.booking;

  void select(ClassesTab tab) => state = tab;
}

const _weekdaysShort = ['MON', 'TUE', 'WED', 'THU', 'FRI', 'SAT', 'SUN'];

/// V2 Group Classes screen combining the `ON DEMAND` video library (featured
/// class, resume bars, saved toggle, category filters) and the `LIVE SCHEDULE`
/// timetable with `DayPicker`, waitlist/booking pills, and `My bookings`.
class ClassesScreen extends ConsumerStatefulWidget {
  const ClassesScreen({super.key, this.initialTab});

  final ClassesTab? initialTab;

  @override
  ConsumerState<ClassesScreen> createState() => _ClassesScreenState();
}

class _ClassesScreenState extends ConsumerState<ClassesScreen> {
  String _selectedCategory = 'All';
  bool _savedOnly = false;
  bool _showFilters = false;

  @override
  void initState() {
    super.initState();
    final initial = widget.initialTab;
    if (initial != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        ref.read(classesTabProvider.notifier).select(initial);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final tab = ref.watch(classesTabProvider);
    final rawSessions =
        ref.watch(upcomingSessionsProvider).asData?.value ?? const [];
    final rawClasses =
        ref.watch(watchClassesProvider).asData?.value ?? const [];
    final hiddenClassIds = {
      for (final c in rawClasses)
        if (!c.published) c.id,
    };
    final sessionsCount = rawSessions
        .where((s) => s.published && !hiddenClassIds.contains(s.classId))
        .length;

    return DfScreen(
      header: DfTopBar(
        showBack: false,
        title: 'GROUP CLASSES',
        subtitle: tab == ClassesTab.videos
            ? 'Watch any time · RSVP for upcoming classes'
            : 'Deep Fitness Mysore · $sessionsCount '
                  'upcoming class${sessionsCount == 1 ? '' : 'es'}',
        action: IconSquareButton(
          icon: _showFilters ? Icons.close_rounded : Icons.tune_rounded,
          semanticLabel: 'Filter classes',
          onPressed: () => setState(() => _showFilters = !_showFilters),
        ),
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SegmentedControl(
            items: const ['ON DEMAND', 'UPCOMING CLASSES'],
            selectedIndex: tab == ClassesTab.videos ? 0 : 1,
            onChanged: (idx) => ref
                .read(classesTabProvider.notifier)
                .select(idx == 0 ? ClassesTab.videos : ClassesTab.booking),
          ),
          const SizedBox(height: DfSpacing.lg),
          if (tab == ClassesTab.videos)
            _OnDemandBody(
              showFilters: _showFilters,
              selectedCategory: _selectedCategory,
              savedOnly: _savedOnly,
              onCategoryChanged: (c) => setState(() => _selectedCategory = c),
              onSavedOnlyChanged: (v) => setState(() => _savedOnly = v),
            )
          else
            _LiveScheduleBody(
              showFilters: _showFilters,
              selectedCategory: _selectedCategory,
              onCategoryChanged: (c) => setState(() => _selectedCategory = c),
            ),
          const SizedBox(height: 16),
        ],
      ),
    );
  }
}

class _OnDemandBody extends ConsumerWidget {
  const _OnDemandBody({
    required this.showFilters,
    required this.selectedCategory,
    required this.savedOnly,
    required this.onCategoryChanged,
    required this.onSavedOnlyChanged,
  });

  final bool showFilters;
  final String selectedCategory;
  final bool savedOnly;
  final ValueChanged<String> onCategoryChanged;
  final ValueChanged<bool> onSavedOnlyChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.df;
    final classesAsync = ref.watch(watchClassesProvider);
    final savedIds = ref.watch(savedVideoIdsProvider).asData?.value ?? const {};
    final progressMap =
        ref.watch(videoProgressMapProvider).asData?.value ?? const {};

    return classesAsync.when(
      loading: () => const Padding(
        padding: EdgeInsets.only(top: 40),
        child: Center(child: CircularProgressIndicator()),
      ),
      error: (err, _) => DfBanner(
        tone: BannerTone.warning,
        message: 'Could not load class library: $err',
      ),
      data: (allClasses) {
        final videos = allClasses
            .where((c) => c.published && c.hasVideo)
            .toList();
        if (videos.isEmpty) {
          return DfCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('NO VIDEOS YET', style: DfText.h4(color: p.text)),
                const SizedBox(height: 5),
                Text(
                  'On-demand workout videos published by Deep Fitness Mysore will appear here.',
                  style: DfText.body(color: p.textMuted),
                ),
              ],
            ),
          );
        }

        final categories = <String>{
          'All',
          for (final v in videos)
            if (v.category.trim().isNotEmpty) v.category.trim(),
        }.toList();

        final filtered = videos.where((v) {
          if (savedOnly && !savedIds.contains(v.id)) return false;
          if (selectedCategory != 'All' &&
              v.category.trim() != selectedCategory) {
            return false;
          }
          return true;
        }).toList();

        final featured = videos.first;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (showFilters || savedOnly || selectedCategory != 'All') ...[
              _CategoryFilterStrip(
                categories: categories,
                selectedCategory: selectedCategory,
                savedOnly: savedOnly,
                showSavedToggle: true,
                onCategoryChanged: onCategoryChanged,
                onSavedChanged: onSavedOnlyChanged,
              ),
              const SizedBox(height: DfSpacing.lg),
            ],
            _FeaturedVideoCard(
              groupClass: featured,
              onTap: () => context.push('/classes/video/${featured.id}'),
            ),
            const SizedBox(height: DfSpacing.lg),
            SectionHeader(
              title: savedOnly ? 'SAVED VIDEOS' : 'ALL VIDEOS',
              trailingText: 'Free for members',
            ),
            if (filtered.isEmpty)
              DfCard(
                child: Text(
                  savedOnly
                      ? 'Tap Save on any class video to pin it here.'
                      : 'No videos match this category.',
                  style: DfText.body(color: p.textMuted),
                ),
              )
            else
              for (var i = 0; i < filtered.length; i++) ...[
                if (i > 0) const SizedBox(height: 10),
                _VideoListRow(
                  groupClass: filtered[i],
                  isSaved: savedIds.contains(filtered[i].id),
                  progress: progressMap[filtered[i].id],
                  onTap: () => context.push('/classes/video/${filtered[i].id}'),
                ),
              ],
          ],
        );
      },
    );
  }
}

class _LiveScheduleBody extends ConsumerWidget {
  const _LiveScheduleBody({
    required this.showFilters,
    required this.selectedCategory,
    required this.onCategoryChanged,
  });

  final bool showFilters;
  final String selectedCategory;
  final ValueChanged<String> onCategoryChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.df;
    final auth = ref.watch(authControllerProvider).value;
    final isLapsed = auth?.isLapsed ?? false;
    final sessionsAsync = ref.watch(upcomingSessionsProvider);
    final selectedDay = ref.watch(selectedSessionDayProvider);
    final bookings = ref.watch(myBookingsProvider).asData?.value ?? const {};
    final classes = ref.watch(watchClassesProvider).asData?.value ?? const [];
    final byClassId = {for (final c in classes) c.id: c};

    return sessionsAsync.when(
      loading: () => const Padding(
        padding: EdgeInsets.only(top: 40),
        child: Center(child: CircularProgressIndicator()),
      ),
      error: (err, _) => DfBanner(
        tone: BannerTone.warning,
        message: 'Could not load timetable: $err',
      ),
      data: (rawSessions) {
        final hiddenClassIds = {
          for (final c in classes)
            if (!c.published) c.id,
        };
        final allSessions = rawSessions
            .where((s) => s.published && !hiddenClassIds.contains(s.classId))
            .toList(growable: false);
        if (allSessions.isEmpty) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Spacer(),
                  TextButton(
                    onPressed: () => context.push('/classes/bookings'),
                    child: Text(
                      'My bookings',
                      style: DfText.label(color: p.yellow, size: 12),
                    ),
                  ),
                ],
              ),
              DfCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('NO UPCOMING CLASSES', style: DfText.h4(color: p.text)),
                    const SizedBox(height: 5),
                    Text(
                      'New upcoming classes will appear here when published by the gym.',
                      style: DfText.body(color: p.textMuted),
                    ),
                  ],
                ),
              ),
            ],
          );
        }

        final days = <DateTime>{
          for (final s in allSessions)
            if (s.startsAt != null) _istDayKey(s.startsAt!),
        }.toList()..sort();

        final activeDay = (selectedDay != null && days.contains(selectedDay))
            ? selectedDay
            : days.firstOrNull;

        final categories = <String>{
          'All',
          for (final s in allSessions)
            if (s.category.trim().isNotEmpty) s.category.trim(),
        }.toList();

        final visibleSessions = allSessions.where((s) {
          if (activeDay != null && s.startsAt != null) {
            if (_istDayKey(s.startsAt!) != activeDay) return false;
          }
          if (selectedCategory != 'All' &&
              s.category.trim() != selectedCategory) {
            return false;
          }
          return true;
        }).toList();

        final visibleDays = days.take(7).toList();
        final selectedDayIndex = activeDay == null
            ? 0
            : visibleDays.indexOf(activeDay).clamp(0, visibleDays.length - 1);

        final dayHeading = activeDay == null
            ? 'UPCOMING SESSIONS'
            : scheduleDayHeading(activeDay);

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (isLapsed) ...[
              DfBanner(
                icon: Icons.lock_clock_outlined,
                tone: BannerTone.warning,
                message: 'Your membership has lapsed. Visit the gym or open Renew to restore bookings.',
              ),
              const SizedBox(height: DfSpacing.gap),
            ],
            if (showFilters || selectedCategory != 'All') ...[
              _CategoryFilterStrip(
                categories: categories,
                selectedCategory: selectedCategory,
                savedOnly: false,
                showSavedToggle: false,
                onCategoryChanged: onCategoryChanged,
                onSavedChanged: (_) {},
              ),
              const SizedBox(height: DfSpacing.gap),
            ],
            if (visibleDays.isNotEmpty) ...[
              DayPicker(
                days: [
                  for (final d in visibleDays)
                    (dow: _weekdaysShort[d.weekday - 1], num: '${d.day}'),
                ],
                selectedIndex: selectedDayIndex,
                onChanged: (idx) => ref
                    .read(selectedSessionDayProvider.notifier)
                    .select(visibleDays[idx]),
              ),
              const SizedBox(height: DfSpacing.lg),
            ],
            Row(
              children: [
                Expanded(
                  child: Text(
                    dayHeading,
                    style: DfText.eyebrow(color: p.yellow, size: 11),
                  ),
                ),
                GestureDetector(
                  onTap: () => context.push('/classes/bookings'),
                  behavior: HitTestBehavior.opaque,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Text(
                      'My bookings',
                      style: DfText.label(color: p.yellow, size: 12),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            for (var i = 0; i < visibleSessions.length; i++) ...[
              if (i > 0) const SizedBox(height: 10),
              _ScheduleSessionTile(
                session: visibleSessions[i],
                groupClass: byClassId[visibleSessions[i].classId],
                booking: bookings[visibleSessions[i].id],
                isLapsed: isLapsed,
              ),
            ],
          ],
        );
      },
    );
  }

  DateTime _istDayKey(DateTime dt) {
    final ist = toIst(dt);
    return DateTime(ist.year, ist.month, ist.day);
  }
}

class _FeaturedVideoCard extends StatelessWidget {
  const _FeaturedVideoCard({required this.groupClass, required this.onTap});

  final GroupClass groupClass;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.df;
    final meta = [
      if (groupClass.instructor.trim().isNotEmpty)
        coachLabel(groupClass.instructor),
      '${groupClass.durationMins} min',
      if (groupClass.level.trim().isNotEmpty) groupClass.level.trim(),
    ].join(' · ');

    return GestureDetector(
      onTap: onTap,
      child: GradientPanel(
        height: 160,
        padding: EdgeInsets.zero,
        beamRight: 44,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (groupClass.thumbnailUrl != null)
              Opacity(
                opacity: 0.28,
                child: DfNetworkImage(url: groupClass.thumbnailUrl),
              ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  WorkoutStatusPill(
                    label: featuredTag(
                      groupClass.base.createdAt,
                      DateTime.now(),
                    ),
                    foreground: p.buttonFg,
                    background: p.yellow,
                  ),
                  const Spacer(),
                  Text(
                    groupClass.title.toUpperCase(),
                    style: DfText.h3(color: p.onHero),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 3),
                  Text(
                    meta,
                    style: DfText.meta(color: p.onHeroMuted, size: 11.5),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            Center(
              child: Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: p.bg.withValues(alpha: 0.55),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.55),
                    width: 1.5,
                  ),
                ),
                child: const Icon(
                  Icons.play_arrow_rounded,
                  size: 28,
                  color: Colors.white,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _VideoListRow extends StatelessWidget {
  const _VideoListRow({
    required this.groupClass,
    required this.isSaved,
    required this.progress,
    required this.onTap,
  });

  final GroupClass groupClass;
  final bool isSaved;
  final VideoProgress? progress;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.df;
    final meta = [
      if (groupClass.instructor.trim().isNotEmpty)
        coachLabel(groupClass.instructor),
      if (groupClass.category.trim().isNotEmpty)
        groupClass.category.trim().toLowerCase(),
    ].join(' · ');

    return DfCard(
      onTap: onTap,
      padding: const EdgeInsets.all(11),
      child: Row(
        children: [
          Container(
            width: 84,
            height: 58,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: p.purpleDark,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (groupClass.thumbnailUrl != null)
                  DfNetworkImage(url: groupClass.thumbnailUrl),
                Center(
                  child: Container(
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.55),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.play_arrow_rounded,
                      size: 18,
                      color: Colors.white,
                    ),
                  ),
                ),
                Positioned(
                  right: 5,
                  bottom: 4,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 5,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.72),
                      borderRadius: BorderRadius.circular(5),
                    ),
                    child: Text(
                      '${groupClass.durationMins}m',
                      style: DfText.eyebrow(color: Colors.white, size: 8.5),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        groupClass.title.toUpperCase(),
                        style: DfText.h4(color: p.yellow)
                            .copyWith(fontSize: 16),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (isSaved)
                      Icon(Icons.bookmark_rounded, size: 17, color: p.yellow),
                  ],
                ),
                if (meta.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    meta,
                    style: DfText.meta(color: p.textDim, size: 11.5),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
                if (progress?.hasProgress ?? false) ...[
                  const SizedBox(height: 6),
                  DfProgressBar(value: progress!.fraction, height: 3),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ScheduleSessionTile extends ConsumerWidget {
  const _ScheduleSessionTile({
    required this.session,
    required this.groupClass,
    required this.booking,
    required this.isLapsed,
  });

  final ClassSession session;
  final GroupClass? groupClass;
  final Booking? booking;
  final bool isLapsed;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.df;
    final now = DateTime.now();
    final startsAt = session.startsAt;
    final isPast = startsAt != null && startsAt.isBefore(now);
    final isAttended = booking?.isAttendedAt(now) ?? false;
    final isBooked = booking?.status == BookingStatus.booked && !isPast;
    final isWaitlisted = booking?.status == BookingStatus.waitlisted && !isPast;
    final rsvpWindow = classRsvpWindowStatus(startsAt, now);

    final meta = sessionRowMeta(
      session,
      booking,
      now,
      fallbackCategory: groupClass?.category ?? '',
    );

    final (String actionLabel, bool filledYellow) = isAttended
        ? ('DONE', false)
        : isPast
        ? ('ENDED', false)
        : session.isCancelled
        ? ('CANCELLED', false)
        : isBooked
        ? ('BOOKED', false)
        : isWaitlisted
        ? ('WAITLIST ${booking!.position}', false)
        : rsvpWindow == RsvpWindowStatus.notOpenYet
        ? ('OPENS 24H BEFORE', false)
        : rsvpWindow == RsvpWindowStatus.closed
        ? ('RSVP CLOSED', false)
        : session.isFull
        ? ('JOIN QUEUE', false)
        : ('RSVP', !isLapsed);

    return SkewCard(
      onTap: () => context.push('/classes/${session.classId}'),
      accentBar: isBooked
          ? p.yellow
          : (isWaitlisted
                ? p.purple
                : (isPast ? p.borderStrong : p.purpleDeep)),
      borderColor: isBooked
          ? p.yellow.withValues(alpha: 0.5)
          : (isPast ? p.borderFaint : null),
      background: isPast ? p.surfaceMuted : null,
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: isBooked
                  ? p.yellow
                  : (isPast ? p.surfaceMuted : p.iconTileBg),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              Icons.fitness_center_rounded,
              size: 20,
              color: isBooked
                  ? p.buttonFg
                  : (isPast ? p.textFaint : p.iconTileFg),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  session.classTitle.toUpperCase(),
                  style: DfText.h4(color: isPast ? p.textDim : p.text)
                      .copyWith(fontSize: 19),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  meta,
                  style: DfText.meta(color: p.textDim, size: 11),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              _ClockTime(at: startsAt, dim: isPast),
              const SizedBox(height: 5),
              GestureDetector(
                onTap:
                    (!isPast &&
                        !session.isCancelled &&
                        !isLapsed &&
                        !isBooked &&
                        !isWaitlisted &&
                        rsvpWindow == RsvpWindowStatus.open)
                    ? () => _bookQuick(context, ref)
                    : null,
                child: Container(
                  height: 28,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  decoration: BoxDecoration(
                    color: filledYellow
                        ? p.yellow
                        : p.purple.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: filledYellow ? p.yellow : p.purple,
                    ),
                  ),
                  child: Center(
                    child: Text(
                      actionLabel,
                      style: DfText.eyebrow(
                        size: 9.5,
                        color: filledYellow ? p.buttonFg : p.textSoft,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _bookQuick(BuildContext context, WidgetRef ref) async {
    final decision = await ref
        .read(bookingControllerProvider.notifier)
        .book(session.id);
    if (!context.mounted) return;
    if (decision == null) {
      final err = ref.read(bookingControllerProvider).error;
      final msg = err is RepositoryFailure
          ? err.message
          : 'Could not book this class.';
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          decision.isWaitlisted
              ? 'Added to waitlist (#${decision.position}).'
              : 'Spot booked for ${session.classTitle}!',
        ),
      ),
    );
  }
}

/// `6:30` large with a small `PM`, in India time.
class _ClockTime extends StatelessWidget {
  const _ClockTime({required this.at, required this.dim});

  final DateTime? at;
  final bool dim;

  @override
  Widget build(BuildContext context) {
    final p = context.df;
    final color = dim ? p.textDim : p.text;
    final value = at;
    if (value == null) return Text('—', style: DfText.number(15, color: color));
    final parts = formatIstTime12(value).split(' ');
    return Text.rich(
      TextSpan(
        text: parts.first,
        style: DfText.number(15, color: color),
        children: [
          if (parts.length > 1)
            TextSpan(
              text: ' ${parts.last}',
              style: DfText.eyebrow(color: p.textDim, size: 9),
            ),
        ],
      ),
    );
  }
}

class _CategoryFilterStrip extends StatelessWidget {
  const _CategoryFilterStrip({
    required this.categories,
    required this.selectedCategory,
    required this.savedOnly,
    required this.showSavedToggle,
    required this.onCategoryChanged,
    required this.onSavedChanged,
  });

  final List<String> categories;
  final String selectedCategory;
  final bool savedOnly;
  final bool showSavedToggle;
  final ValueChanged<String> onCategoryChanged;
  final ValueChanged<bool> onSavedChanged;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          if (showSavedToggle) ...[
            ChoiceChipButton(
              label: 'Saved',
              selected: savedOnly,
              onPressed: () => onSavedChanged(!savedOnly),
            ),
            const SizedBox(width: 8),
          ],
          for (var i = 0; i < categories.length; i++) ...[
            if (i > 0) const SizedBox(width: 8),
            ChoiceChipButton(
              label: categories[i],
              selected: selectedCategory == categories[i],
              onPressed: () => onCategoryChanged(categories[i]),
            ),
          ],
        ],
      ),
    );
  }
}

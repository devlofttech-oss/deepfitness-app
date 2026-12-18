import 'package:deepfitness/app/v2_theme.dart';
import 'package:deepfitness/core/models/assigned_plan.dart';
import 'package:deepfitness/core/models/booking.dart';
import 'package:deepfitness/core/models/class_session.dart';
import 'package:deepfitness/core/models/event.dart';
import 'package:deepfitness/features/group_classes/domain/booking_decision.dart';
import 'package:deepfitness/core/models/member.dart';
import 'package:deepfitness/core/utils/ist_time.dart';
import 'package:deepfitness/core/widgets/df_chrome.dart';
import 'package:deepfitness/core/widgets/df_network_image.dart';
import 'package:deepfitness/features/info/application/info_providers.dart';
import 'package:deepfitness/core/widgets/v2/v2_kit.dart';
import 'package:deepfitness/features/auth/application/auth_controller.dart';
import 'package:deepfitness/features/events/presentation/events_controller.dart';
import 'package:deepfitness/features/group_classes/presentation/classes_controller.dart';
import 'package:deepfitness/features/notifications/presentation/announcements_controller.dart';
import 'package:deepfitness/features/workout_plan/application/active_workout_controller.dart';
import 'package:deepfitness/features/workout_plan/application/assigned_plan_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';

/// Member Home dashboard matching `phase1.png`, wired to live Firestore state.
class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final member = ref.watch(authControllerProvider).value?.member;
    final unread = ref.watch(unreadNotificationsProvider);
    final activePlans = ref.watch(activePlansProvider);
    final latestPlan = ref.watch(latestPlanProvider);
    final sessions = ref.watch(upcomingSessionsProvider).value ?? const [];
    final bookings = ref.watch(myBookingsProvider).value ?? const {};
    final events = ref.watch(upcomingEventsProvider).value ?? const [];
    final myRsvps = ref.watch(myRsvpsProvider).value ?? const <String>{};

    final planToShow = switch (activePlans) {
      AsyncData(:final value) when value.isNotEmpty => value.first,
      _ => latestPlan.value,
    };

    return DfScreen(
      header: _HomeHeader(member: member, unread: unread),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const PosterHero(),
          const SizedBox(height: 18),
          const _SpecializationsSection(),
          if (member?.isLapsed ?? false) ...[
            const SizedBox(height: 12),
            DfCard(
              leadingAccent: context.df.warning,
              onTap: () => context.push('/renew'),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'MEMBERSHIP LAPSED',
                          style: DfText.eyebrow(
                            color: context.df.warning,
                            size: 10,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Renew at the front desk to unlock booking and plan check-offs.',
                          style: DfText.meta(color: context.df.textSoft),
                        ),
                      ],
                    ),
                  ),
                  Icon(Icons.chevron_right_rounded, color: context.df.textDim),
                ],
              ),
            ),
          ],
          const SizedBox(height: 15),
          _TodayWorkoutSection(
            loading: activePlans.isLoading && planToShow == null,
            error: planToShow == null
                ? (activePlans.error ?? latestPlan.error)
                : null,
            plan: planToShow,
            memberTrainerName: member?.trainerName,
            lapsed: member?.isLapsed ?? false,
          ),
          const SizedBox(height: 15),
          _TodaysClassesSection(sessions: sessions, bookings: bookings),
          const SizedBox(height: 7),
          _EventsPreviewSection(events: events, myRsvps: myRsvps),
          const SizedBox(height: 6),
        ],
      ),
    );
  }
}

class _SpecializationsSection extends StatelessWidget {
  const _SpecializationsSection();

  static const _row1 = [
    _SpecializationItem(
      'Weight Training',
      icon: Icons.fitness_center_rounded,
      accent: Color(0xFFF5B800),
    ),
    _SpecializationItem(
      'Cardio',
      icon: Icons.monitor_heart_rounded,
      accent: Color(0xFFFF6B6B),
    ),
    _SpecializationItem(
      'Cross Fit',
      customType: _CustomSpecIcon.kettlebell,
      accent: Color(0xFFFF9F1C),
    ),
    _SpecializationItem(
      'HIIT',
      icon: Icons.bolt_rounded,
      accent: Color(0xFFFFD166),
    ),
    _SpecializationItem(
      'Group Workout',
      icon: Icons.groups_rounded,
      accent: Color(0xFFB388FF),
    ),
  ];

  static const _row2 = [
    _SpecializationItem(
      'Dance Fitness',
      icon: Icons.music_note_rounded,
      accent: Color(0xFFF472B6),
    ),
    _SpecializationItem(
      'Kids Dance Floor',
      icon: Icons.celebration_rounded,
      accent: Color(0xFF38BDF8),
    ),
    _SpecializationItem(
      'Full Body Stretching',
      icon: Icons.self_improvement_rounded,
      accent: Color(0xFF34D399),
    ),
    _SpecializationItem(
      'Trekking',
      icon: Icons.terrain_rounded,
      accent: Color(0xFF4ADE80),
    ),
    _SpecializationItem(
      'Food & Nutrition',
      icon: Icons.restaurant_rounded,
      accent: Color(0xFFFB923C),
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final p = context.df;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Specializations',
          style: DfText.h3(color: p.text).copyWith(
            fontSize: 19,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 14),
        _buildRow(context, _row1),
        const SizedBox(height: 14),
        _buildRow(context, _row2),
      ],
    );
  }

  Widget _buildRow(BuildContext context, List<_SpecializationItem> items) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (int i = 0; i < items.length; i++) ...[
          if (i > 0) const SizedBox(width: 9),
          Expanded(child: _SpecializationTile(item: items[i])),
        ],
      ],
    );
  }
}

enum _CustomSpecIcon { kettlebell }

class _SpecializationItem {
  const _SpecializationItem(
    this.label, {
    this.icon,
    this.customType,
    required this.accent,
  });

  final String label;
  final IconData? icon;
  final _CustomSpecIcon? customType;
  final Color accent;
}

class _SpecializationTile extends StatelessWidget {
  const _SpecializationTile({required this.item});

  final _SpecializationItem item;

  @override
  Widget build(BuildContext context) {
    final p = context.df;
    final accent = p.isDark ? item.accent : p.purple;
    final tileTop = p.isDark
        ? Color.alphaBlend(accent.withValues(alpha: 0.14), const Color(0xFF21133B))
        : Color.alphaBlend(accent.withValues(alpha: 0.08), p.iconTileBg);
    final tileBottom = p.isDark ? const Color(0xFF160D29) : p.surface;
    final tileBorder = p.isDark
        ? accent.withValues(alpha: 0.28)
        : accent.withValues(alpha: 0.18);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        AspectRatio(
          aspectRatio: 1,
          child: Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [tileTop, tileBottom],
              ),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: tileBorder, width: 1.1),
              boxShadow: [
                BoxShadow(
                  color: accent.withValues(alpha: p.isDark ? 0.10 : 0.06),
                  blurRadius: 10,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Center(
              child: Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: accent.withValues(alpha: p.isDark ? 0.14 : 0.10),
                ),
                child: Center(
                  child: item.icon != null
                      ? Icon(item.icon, color: accent, size: 22)
                      : CustomPaint(
                          size: const Size(22, 22),
                          painter: _SpecIconPainter(
                            type: item.customType!,
                            color: accent,
                          ),
                        ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 7),
        Text(
          item.label,
          textAlign: TextAlign.center,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: DfText.meta(color: p.textSoft, size: 10.5).copyWith(
            height: 1.22,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

class _SpecIconPainter extends CustomPainter {
  const _SpecIconPainter({required this.type, required this.color});

  final _CustomSpecIcon type;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    if (type == _CustomSpecIcon.kettlebell) {
      final stroke = Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;

      final fill = Paint()
        ..color = color
        ..style = PaintingStyle.fill;

      // Top handle
      canvas.drawArc(
        Rect.fromCenter(
          center: Offset(w * 0.5, h * 0.28),
          width: w * 0.38,
          height: h * 0.28,
        ),
        3.14159,
        3.14159,
        false,
        stroke,
      );
      // Solid kettlebell body for clear silhouette
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: Offset(w * 0.5, h * 0.63),
            width: w * 0.62,
            height: h * 0.50,
          ),
          Radius.circular(w * 0.24),
        ),
        fill,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _SpecIconPainter oldDelegate) =>
      oldDelegate.type != type || oldDelegate.color != color;
}

class _HomeHeader extends StatelessWidget {
  const _HomeHeader({required this.member, required this.unread});

  final Member? member;
  final int unread;

  String _greeting() {
    final hour = toIst(DateTime.now()).hour;
    if (hour < 12) return 'GOOD MORNING';
    if (hour < 17) return 'GOOD AFTERNOON';
    return 'GOOD EVENING';
  }

  @override
  Widget build(BuildContext context) {
    final p = context.df;
    final rawName = (member?.name ?? '').trim();
    final firstName = rawName.isEmpty
        ? 'MEMBER'
        : rawName.split(RegExp(r'\s+')).first.toUpperCase();

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        DfSpacing.screen,
        18,
        DfSpacing.screen,
        16,
      ),
      child: Row(
        children: [
          const DfAppLogo(
            size: 44,
            radius: 12,
            highQuality: true,
            semanticLabel: 'Deep Fitness Mysore',
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  _greeting(),
                  style: DfText.eyebrow(
                    color: p.isDark ? p.yellow : p.purple,
                    size: 11,
                  ).copyWith(letterSpacing: 1.6),
                ),
                Text(
                  firstName,
                  style: DfText.h2(color: p.text).copyWith(fontSize: 25),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          IconSquareButton(
            icon: Icons.notifications_none_rounded,
            semanticLabel: unread > 0
                ? 'Notifications, $unread unread'
                : 'Notifications',
            badge: unread > 0,
            onPressed: () => context.push('/notifications'),
          ),
          const SizedBox(width: 8),
          IconSquareButton(
            icon: Icons.qr_code_2_rounded,
            semanticLabel: 'Check-in QR code',
            onPressed: member == null
                ? null
                : () => _showCheckinQrDialog(context, member!),
          ),
        ],
      ),
    );
  }
}

void _showCheckinQrDialog(BuildContext context, Member member) {
  final p = context.df;
  final erpId = member.erpMemberId?.trim() ?? '';
  final qrData = erpId.isNotEmpty ? erpId : member.id;
  final idLabel = member.memberNumber != null
      ? 'ID ${member.memberNumber}'
      : qrData;

  showDialog<void>(
    context: context,
    builder: (dialogContext) => Dialog(
      backgroundColor: p.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
        side: BorderSide(color: p.borderStrong),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(22, 22, 22, 18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'GYM CHECK-IN QR',
              style: DfText.eyebrow(
                color: p.isDark ? p.yellow : p.purple,
                size: 11,
              ).copyWith(letterSpacing: 1.6),
            ),
            const SizedBox(height: 6),
            Text(
              member.name.trim().isEmpty
                  ? 'MEMBER'
                  : member.name.trim().toUpperCase(),
              style: DfText.h3(color: p.text),
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(18),
              ),
              child: QrImageView(
                data: qrData,
                version: QrVersions.auto,
                size: 200,
                backgroundColor: Colors.white,
                eyeStyle: const QrEyeStyle(
                  eyeShape: QrEyeShape.square,
                  color: Color(0xFF1E1B4B),
                ),
                dataModuleStyle: const QrDataModuleStyle(
                  dataModuleShape: QrDataModuleShape.square,
                  color: Color(0xFF1E1B4B),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              idLabel,
              style: DfText.meta(color: p.textMuted, size: 12),
            ),
            const SizedBox(height: 4),
            Text(
              'Show this QR at the reception scanner to check in.',
              style: DfText.meta(color: p.textDim, size: 11.5),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            PrimaryButton(
              label: 'DONE',
              onPressed: () => Navigator.of(dialogContext).pop(),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Poster banner card displayed on Home.
///
/// An admin upload replaces the built-in card. No upload keeps it.
class PosterHero extends ConsumerWidget {
  const PosterHero({super.key, this.height = 158});

  final double height;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final banner = ref.watch(homeBannerProvider).asData?.value;
    if (banner != null) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(22),
        child: SizedBox(
          height: height,
          width: double.infinity,
          child: DfNetworkImage(
            url: banner,
            height: height,
            width: double.infinity,
            fit: BoxFit.cover,
          ),
        ),
      );
    }
    return _builtInCard(context);
  }

  Widget _builtInCard(BuildContext context) {
    final p = context.df;
    return Container(
      height: height,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        gradient: p.heroWash,
        borderRadius: BorderRadius.circular(22),
      ),
      child: Stack(
        children: [
          const LightBeam(
            right: 104,
            width: 30,
            height: 290,
            top: -60,
            color: Color(0x99FFC800),
          ),
          const LightBeam(
            right: 148,
            width: 10,
            height: 290,
            top: -60,
            color: Color(0x59FFC800),
          ),
          Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                RichText(
                  text: TextSpan(
                    style: DfText.h1(color: p.onHero)
                        .copyWith(fontSize: 35, height: 0.92),
                    children: [
                      const TextSpan(text: 'BETTER HEALTH\n'),
                      TextSpan(
                        text: 'BIGGER GOALS',
                        style: TextStyle(color: p.yellow),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  'DEEP FITNESS MYSORE',
                  style: DfText.eyebrow(
                    color: p.onHeroMuted,
                    size: 11,
                  ).copyWith(letterSpacing: 2.2),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _TodayWorkoutSection extends ConsumerWidget {
  const _TodayWorkoutSection({
    required this.loading,
    this.error,
    required this.plan,
    required this.memberTrainerName,
    required this.lapsed,
  });

  final bool loading;
  final Object? error;
  final AssignedPlan? plan;
  final String? memberTrainerName;
  final bool lapsed;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.df;
    if (loading) {
      return const DfCard(
        padding: EdgeInsets.all(20),
        child: Center(child: CircularProgressIndicator()),
      );
    }

    if (plan == null && error != null) {
      return DfCard(
        leadingAccent: p.danger,
        borderColor: p.borderStrong,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'COULD NOT LOAD WORKOUT PLAN',
              style: DfText.h4(color: p.text),
            ),
            const SizedBox(height: 3),
            Text(
              '$error',
              style: DfText.meta(color: p.textMuted),
            ),
          ],
        ),
      );
    }

    final current = plan;
    if (current == null || current.isEmpty) {
      return DfCard(
        leadingAccent: p.purple,
        borderColor: p.borderStrong,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'NO ACTIVE WORKOUT PLAN',
                    style: DfText.h4(color: p.text),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    'Your trainer will assign your programme here, or jump into a group class today.',
                    style: DfText.meta(color: p.textMuted),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            SecondaryButton(
              label: 'CLASSES',
              expand: false,
              height: 44,
              tone: SecondaryTone.purple,
              onPressed: () => context.go('/classes'),
            ),
          ],
        ),
      );
    }

    final currentDay = current.currentDay;
    final currentWeek = current.currentWeek;
    final dayTitle = current.currentDayTitle.trim();
    final todayGroup = current.dayGroups
        .where((g) => g.week == currentWeek && g.day == currentDay)
        .firstOrNull;
    final exerciseCount =
        todayGroup?.exercises.length ?? current.exercises.length;
    final minutes = todayGroup?.estimatedMinutes ?? 0;
    final coach = (current.assignedByName ?? '').trim().isNotEmpty
        ? current.assignedByName!.trim()
        : (memberTrainerName ?? '').trim();

    final schedule = current.schedule;
    final doneToday = current.isCompletedOn();
    final scheduledToday = current.isScheduledToday();
    final upcomingDates = current.nextScheduledDates(limit: 4);

    final eyebrow = current.isComplete
        ? 'PLAN FINISHED · ${current.exercises.length} EXERCISES'
        : schedule != null
        ? [
            if (doneToday)
              'DONE TODAY'
            else if (scheduledToday)
              'SCHEDULED TODAY'
            else if (upcomingDates.isNotEmpty)
              'NEXT · ${formatIstDate(upcomingDates.first).toUpperCase()}'
            else
              'SCHEDULED',
            '$exerciseCount EXERCISE${exerciseCount == 1 ? '' : 'S'}',
            if (current.category.isNotEmpty) current.category.toUpperCase(),
          ].join(' · ')
        : [
            'TODAY',
            '$exerciseCount EXERCISE${exerciseCount == 1 ? '' : 'S'}',
            if (minutes > 0) '$minutes MIN',
          ].join(' · ');
    final heading = dayTitle.isNotEmpty
        ? (schedule != null
              ? current.title.toUpperCase()
              : 'DAY $currentDay · ${dayTitle.toUpperCase()}')
        : current.title.toUpperCase();
    final subline = schedule != null
        ? [
            schedule.summaryLabel,
            if (upcomingDates.isNotEmpty)
              'Next: ${upcomingDates.take(3).map(formatIstDate).join(', ')}',
            if (coach.isNotEmpty) coach,
          ].join(' · ')
        : [
            if (current.weeks > 1) 'Week $currentWeek' else current.title,
            if (coach.isNotEmpty) coach,
          ].join(' · ');

    void openPlan() {
      ref.read(selectedPlanIdProvider.notifier).select(current.id);
      context.go('/plan');
    }

    // START drops straight into today's workout, as on the plan screen. A
    // finished plan or a lapsed membership opens the plan instead, which
    // explains why there is nothing to start.
    void start() {
      if (current.isComplete || lapsed || doneToday) return openPlan();
      ref.read(selectedPlanIdProvider.notifier).select(current.id);
      ref
          .read(activeWorkoutSessionProvider.notifier)
          .ensureStarted(planId: current.id, dayLabel: 'Day $currentDay');
      context.push('/plan/active');
    }

    return DfCard(
      leadingAccent: p.yellow,
      borderColor: p.borderStrong,
      onTap: openPlan,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  eyebrow,
                  style: DfText.eyebrow(
                    color: p.isDark ? p.yellow : p.purple,
                    size: 10,
                  ).copyWith(letterSpacing: 1.5),
                ),
                const SizedBox(height: 2),
                Text(
                  heading,
                  style: DfText.h3(color: p.text).copyWith(fontSize: 20),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  subline,
                  style: DfText.meta(color: p.textMuted, size: 11.5),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          PrimaryButton(
            label: current.isComplete ? 'VIEW' : 'START',
            expand: false,
            height: 44,
            icon: Icons.arrow_forward_rounded,
            onPressed: start,
          ),
        ],
      ),
    );
  }
}

class _TodaysClassesSection extends StatelessWidget {
  const _TodaysClassesSection({required this.sessions, required this.bookings});

  final List<ClassSession> sessions;
  final Map<String, Booking> bookings;

  @override
  Widget build(BuildContext context) {
    final p = context.df;
    final now = DateTime.now();
    final published = sessions.where((s) => s.published).toList(growable: false);
    final todayList = published
        .where((s) => s.startsAt != null && sameIstDay(s.startsAt!, now))
        .take(3)
        .toList(growable: false);
    final shown = todayList.isNotEmpty
        ? todayList
        : published.take(2).toList(growable: false);
    const title = 'UPCOMING CLASSES';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(
          title: title,
          actionLabel: 'VIEW ALL',
          onAction: () => context.go('/classes'),
        ),
        if (shown.isEmpty)
          DfCard(
            child: Text(
              'No upcoming classes scheduled just now.',
              style: DfText.body(color: p.textMuted),
            ),
          )
        else
          for (final s in shown) ...[
            _ClassPreviewRow(session: s, booking: bookings[s.id]),
            const SizedBox(height: 8),
          ],
      ],
    );
  }
}

class _ClassPreviewRow extends StatelessWidget {
  const _ClassPreviewRow({required this.session, required this.booking});

  final ClassSession session;
  final Booking? booking;

  @override
  Widget build(BuildContext context) {
    final p = context.df;
    final time = session.startsAt != null
        ? formatIstTime12(session.startsAt!)
        : '';
    final metaParts = [
      if (time.isNotEmpty) time,
      if (session.instructor.isNotEmpty) session.instructor,
    ];
    final window = classRsvpWindowStatus(session.startsAt, DateTime.now());
    final rightText = switch (booking?.status) {
      BookingStatus.booked => 'BOOKED',
      BookingStatus.waitlisted => 'WAITLIST ${booking!.position}',
      _ => switch (window) {
        RsvpWindowStatus.notOpenYet => 'OPENS 24H BEFORE',
        RsvpWindowStatus.closed => 'RSVP CLOSED',
        RsvpWindowStatus.open =>
          session.isFull ? 'FULL' : '${session.placesLeft} LEFT',
      },
    };

    return SkewCard(
      onTap: () => context.go('/classes'),
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
      angleDegrees: -7,
      child: Row(
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: p.yellow,
              borderRadius: BorderRadius.circular(9),
            ),
            child: Icon(
              Icons.fitness_center_rounded,
              size: 17,
              color: p.buttonFg,
            ),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  (session.classTitle.isNotEmpty
                          ? session.classTitle
                          : 'GROUP CLASS')
                      .toUpperCase(),
                  style: DfText.h4(color: p.text).copyWith(fontSize: 16),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  metaParts.isEmpty ? 'Upcoming class' : metaParts.join(' · '),
                  style: DfText.meta(color: p.textMuted, size: 11),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          Text(
            rightText,
            style: DfText.eyebrow(
              color: p.isDark ? p.yellow : p.purple,
              size: 10.5,
            ).copyWith(letterSpacing: 0.6),
          ),
        ],
      ),
    );
  }
}

class _EventsPreviewSection extends StatelessWidget {
  const _EventsPreviewSection({required this.events, required this.myRsvps});

  final List<Event> events;
  final Set<String> myRsvps;

  static const _months = [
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

  static const _weekdays = [
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ];

  @override
  Widget build(BuildContext context) {
    final p = context.df;
    final next = events.isEmpty ? null : events.first;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(
          title: 'UPCOMING EVENTS',
          actionLabel: 'VIEW ALL',
          onAction: () => context.go('/events'),
        ),
        if (next == null)
          DfCard(
            child: Text(
              'Nothing coming up just now.',
              style: DfText.body(color: p.textMuted),
            ),
          )
        else
          Builder(
            builder: (context) {
              final ist = next.startsAt != null ? toIst(next.startsAt!) : null;
              final month = ist != null ? _months[ist.month - 1] : '';
              final day = ist != null ? '${ist.day}' : '--';
              final going = myRsvps.contains(next.id);
              final metaParts = [
                if (ist != null) _weekdays[ist.weekday - 1],
                if (next.startsAt != null) formatIstTime12(next.startsAt!),
                '${next.rsvpCount} going',
              ];
              return DfCard(
                leadingAccent: p.purple,
                radius: 15,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                onTap: () => context.push('/events/${next.id}'),
                child: Row(
                  children: [
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          month,
                          style: DfText.eyebrow(
                            color: p.isDark ? p.yellow : p.purple,
                            size: 9.5,
                          ),
                        ),
                        Text(day, style: DfText.number(25, color: p.text)),
                      ],
                    ),
                    const SizedBox(width: 13),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            next.title.toUpperCase(),
                            style: DfText.h4(color: p.text)
                                .copyWith(fontSize: 16),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 1),
                          Text(
                            metaParts.join(' · '),
                            style: DfText.meta(color: p.textMuted, size: 11),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: going ? p.yellow : p.surfaceRaised,
                        borderRadius: BorderRadius.circular(7),
                        border: going
                            ? null
                            : Border.all(color: p.borderStrong),
                      ),
                      child: Text(
                        going ? 'GOING' : 'RSVP',
                        style: DfText.eyebrow(
                          color: going ? p.buttonFg : p.textChipMuted,
                          size: 10.5,
                        ).copyWith(letterSpacing: 0.6),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
      ],
    );
  }
}

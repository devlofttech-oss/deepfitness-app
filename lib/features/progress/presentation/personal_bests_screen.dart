import 'package:deepfitness/app/v2_theme.dart';
import 'package:deepfitness/core/models/member.dart';
import 'package:deepfitness/core/models/member_stats.dart';
import 'package:deepfitness/core/widgets/v2/v2_kit.dart';
import 'package:deepfitness/features/auth/application/auth_controller.dart';
import 'package:deepfitness/features/progress/application/progress_providers.dart';
import 'package:deepfitness/features/progress/domain/progress_copy.dart';
import 'package:deepfitness/features/progress/presentation/progress_nav.dart';
import 'package:deepfitness/features/workout_plan/presentation/workout_ui_helpers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// Personal bests, newest first: every lift's best set, with this month's
/// marked NEW. Filter to this month or to one muscle group.
class PersonalBestsScreen extends ConsumerStatefulWidget {
  const PersonalBestsScreen({super.key});

  @override
  ConsumerState<PersonalBestsScreen> createState() =>
      _PersonalBestsScreenState();
}

class _PersonalBestsScreenState extends ConsumerState<PersonalBestsScreen> {
  int _tab = 0; // 0 = All, 1 = This month
  String _selectedMuscle = 'All';

  @override
  Widget build(BuildContext context) {
    final p = context.df;
    final auth = ref.watch(authControllerProvider).value;
    final unit = auth?.member?.preferredUnit ?? WeightUnit.kg;
    final statsAsync = ref.watch(memberStatsProvider);
    final stats = statsAsync.asData?.value;

    final all = (stats?.personalBests.values.toList() ?? <PersonalBestRecord>[])
      ..sort((a, b) {
        final atA = a.achievedAt ?? DateTime(1970);
        final atB = b.achievedAt ?? DateTime(1970);
        final cmp = atB.compareTo(atA);
        return cmp != 0 ? cmp : b.weightKg.compareTo(a.weightKg);
      });
    final newCount = all.where((e) => e.isNewThisMonth()).length;
    final subtitle = all.isEmpty
        ? 'Tracked from your logged sets'
        : '${all.length} lift${all.length == 1 ? '' : 's'} tracked · '
              '$newCount beaten this month';

    return DfScreen(
      header: DfTopBar(
        title: 'PERSONAL BESTS',
        subtitle: subtitle,
        onBack: () => backToProgress(context),
      ),
      body: statsAsync.when(
        loading: () => const Padding(
          padding: EdgeInsets.only(top: 48),
          child: Center(child: CircularProgressIndicator()),
        ),
        error: (err, _) => const DfBanner(
          tone: BannerTone.warning,
          message: 'Could not load your personal bests. Check your connection.',
        ),
        data: (_) {
          final muscles = <String>{
            'All',
            for (final pb in all)
              if (pb.muscleGroup.trim().isNotEmpty) pb.muscleGroup.trim(),
          }.toList();

          final filtered = all.where((pb) {
            if (_tab == 1 && !pb.isNewThisMonth()) return false;
            if (_selectedMuscle != 'All' &&
                pb.muscleGroup.trim() != _selectedMuscle) {
              return false;
            }
            return true;
          }).toList();

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SegmentedControl(
                items: const ['ALL', 'THIS MONTH'],
                selectedIndex: _tab,
                height: 38,
                onChanged: (i) => setState(() => _tab = i),
              ),
              if (muscles.length > 2) ...[
                const SizedBox(height: 10),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (var i = 0; i < muscles.length; i++) ...[
                        if (i > 0) const SizedBox(width: 8),
                        ChoiceChipButton(
                          label: muscles[i],
                          selected: _selectedMuscle == muscles[i],
                          onPressed: () =>
                              setState(() => _selectedMuscle = muscles[i]),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 14),
              if (filtered.isEmpty)
                DfCard(
                  child: Text(
                    all.isEmpty
                        ? 'Log sets in your plan and your best lifts appear here.'
                        : 'No bests match this filter.',
                    style: DfText.body(color: p.textMuted),
                  ),
                )
              else
                for (final record in filtered) ...[
                  _BestRow(record: record, unit: unit),
                  const SizedBox(height: 9),
                ],
              const SizedBox(height: 8),
            ],
          );
        },
      ),
    );
  }
}

class _BestRow extends StatelessWidget {
  const _BestRow({required this.record, required this.unit});

  final PersonalBestRecord record;
  final WeightUnit unit;

  @override
  Widget build(BuildContext context) {
    final p = context.df;
    final fresh = record.isNewThisMonth();

    return SkewCard(
      angleDegrees: -7,
      padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 13),
      background: fresh ? p.yellow.withValues(alpha: 0.09) : p.surface,
      borderColor: fresh ? p.yellow.withValues(alpha: 0.42) : p.border,
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: fresh ? p.yellow : p.iconTileBg,
              borderRadius: BorderRadius.circular(11),
            ),
            child: Icon(
              Icons.emoji_events_outlined,
              size: 19,
              color: fresh ? p.buttonFg : p.iconTileFg,
            ),
          ),
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  record.name.toUpperCase(),
                  style: DfText.h4(color: p.text).copyWith(fontSize: 16),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 1),
                Text(
                  personalBestWhen(record.achievedAt),
                  style: DfText.meta(color: p.textDim, size: 11),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                personalBestValue(record, unit),
                style: DfText.number(17, color: fresh ? p.yellow : p.text),
              ),
              if (fresh) ...[
                const SizedBox(height: 3),
                WorkoutStatusPill(
                  label: 'NEW',
                  foreground: p.buttonFg,
                  background: p.yellow,
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

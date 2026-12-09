import 'package:deepfitness/app/v2_theme.dart';
import 'package:deepfitness/core/models/assigned_plan.dart';
import 'package:deepfitness/core/widgets/v2/v2_kit.dart';
import 'package:deepfitness/features/workout_plan/application/assigned_plan_controller.dart';
import 'package:deepfitness/features/workout_plan/presentation/workout_ui_helpers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// V2 Plan History list: past and current assignments ordered newest first.
class PlanHistoryV2Screen extends ConsumerWidget {
  const PlanHistoryV2Screen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.df;
    final plansAsync = ref.watch(planHistoryProvider);
    final selectedId = ref.watch(selectedPlanIdProvider);
    final onScreenId = ref.watch(planOnScreenProvider).asData?.value?.base.id;

    return DfScreen(
      header: const DfTopBar(
        title: 'PLAN HISTORY',
        subtitle: 'Assigned & completed splits',
      ),
      body: plansAsync.when(
        loading: () => const Padding(
          padding: EdgeInsets.only(top: 48),
          child: Center(child: CircularProgressIndicator()),
        ),
        error: (err, _) => DfBanner(
          tone: BannerTone.warning,
          message: 'Could not load plan history: $err',
        ),
        data: (plans) {
          if (plans.isEmpty) {
            return DfCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('NO PLANS YET', style: DfText.h4(color: p.text)),
                  const SizedBox(height: 6),
                  Text(
                    'When your trainer assigns a program, every cycle stays saved here.',
                    style: DfText.body(color: p.textMuted),
                  ),
                ],
              ),
            );
          }

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < plans.length; i++) ...[
                if (i > 0) const SizedBox(height: 11),
                _HistoryPlanTile(
                  plan: plans[i],
                  isViewing: (selectedId ?? onScreenId) == plans[i].base.id,
                  onTap: () {
                    ref
                        .read(selectedPlanIdProvider.notifier)
                        .select(plans[i].base.id);
                    context.go('/plan');
                  },
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}

class _HistoryPlanTile extends StatelessWidget {
  const _HistoryPlanTile({
    required this.plan,
    required this.isViewing,
    required this.onTap,
  });

  final AssignedPlan plan;
  final bool isViewing;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.df;
    final assigned = plan.base.createdAt;
    final done = plan.currentIndex.clamp(0, plan.exercises.length);

    return SkewCard(
      onTap: onTap,
      accentBar: isViewing ? p.yellow : (plan.isComplete ? p.success : null),
      borderColor: isViewing ? p.yellow.withValues(alpha: 0.5) : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  plan.title.toUpperCase(),
                  style: DfText.h4(color: p.text),
                ),
              ),
              if (isViewing)
                WorkoutStatusPill(
                  label: 'OPEN',
                  foreground: p.buttonFg,
                  background: p.yellow,
                )
              else if (plan.isComplete)
                WorkoutStatusPill(
                  label: 'COMPLETE',
                  foreground: p.success,
                  background: p.success.withValues(alpha: 0.14),
                ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            [
              if (assigned != null) 'Assigned ${formatShortMonthDay(assigned)}',
              '$done of ${plan.exercises.length} done',
              if (plan.weeks > 1) '${plan.weeks} weeks',
            ].join(' · '),
            style: DfText.meta(color: p.textDim, size: 11.5),
          ),
          const SizedBox(height: 10),
          DfProgressBar(
            value: plan.progress,
            height: 6,
            fill: plan.isComplete ? p.success : p.yellow,
          ),
        ],
      ),
    );
  }
}

import 'package:deepfitness/app/v2_theme.dart';
import 'package:deepfitness/core/models/member.dart';
import 'package:deepfitness/core/repositories/repository_failure.dart';
import 'package:deepfitness/core/utils/units.dart';
import 'package:deepfitness/core/widgets/v2/v2_kit.dart';
import 'package:deepfitness/features/auth/application/auth_controller.dart';
import 'package:deepfitness/features/auth/data/member_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// Post-login body metrics and goal completion step (`Step 2 of 2` after
/// first-login password change when height or weight is missing).
class BodyGoalScreen extends ConsumerStatefulWidget {
  const BodyGoalScreen({super.key});

  @override
  ConsumerState<BodyGoalScreen> createState() => _BodyGoalScreenState();
}

class _BodyGoalScreenState extends ConsumerState<BodyGoalScreen> {
  final _formKey = GlobalKey<FormState>();
  final _heightController = TextEditingController();
  final _weightController = TextEditingController();

  WeightUnit _unit = WeightUnit.kg;
  String _goal = MemberGoal.buildMuscle;
  bool _busy = false;
  String? _error;
  bool _seeded = false;

  @override
  void initState() {
    super.initState();
    _heightController.addListener(() => setState(() {}));
    _weightController.addListener(() => setState(() {}));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_seeded) return;
    _seeded = true;
    final member = ref.read(authControllerProvider).value?.member;
    if (member != null) {
      _unit = member.preferredUnit;
      if (MemberGoal.all.contains(member.goal)) {
        _goal = member.goal;
      }
      if (member.heightCm > 0) {
        _heightController.text = member.heightCm.round().toString();
      }
      if (member.currentWeight > 0) {
        _weightController.text =
            formatWeightNumber(member.currentWeight, _unit);
      }
    }
  }

  @override
  void dispose() {
    _heightController.dispose();
    _weightController.dispose();
    super.dispose();
  }

  double? get _parsedHeightCm {
    final val = double.tryParse(_heightController.text.trim());
    if (val == null || val <= 0) return null;
    return val;
  }

  double? get _parsedWeightKg {
    final raw = double.tryParse(_weightController.text.trim());
    if (raw == null || raw <= 0) return null;
    return displayToKg(raw, _unit);
  }

  double? get _liveBmi {
    final h = _parsedHeightCm;
    final w = _parsedWeightKg;
    if (h == null || w == null) return null;
    return computeBmi(heightCm: h, weightKg: w);
  }

  void _switchUnit(int index) {
    final next = index == 1 ? WeightUnit.lb : WeightUnit.kg;
    if (next == _unit) return;
    final currentKg = _parsedWeightKg;
    setState(() {
      _unit = next;
      if (currentKg != null) {
        _weightController.text = formatWeightNumber(currentKg, _unit);
      }
    });
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final session = ref.read(authControllerProvider).value;
    final uid = session?.member?.id ?? session?.user?.uid;
    if (uid == null || uid.isEmpty) return;

    final heightCm = _parsedHeightCm;
    final weightKg = _parsedWeightKg;
    if (heightCm == null || weightKg == null) return;

    setState(() {
      _busy = true;
      _error = null;
    });

    try {
      await ref.read(memberRepositoryProvider).completeBodyProfile(
            uid: uid,
            goal: _goal,
            heightCm: heightCm,
            currentWeight: weightKg,
            preferredUnit: _unit,
          );
      if (!mounted) return;
      final router = GoRouter.maybeOf(context);
      router?.go('/');
    } on RepositoryFailure catch (failure) {
      if (mounted) setState(() => _error = failure.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.df;
    final bmi = _liveBmi;

    return DfScreen(
      header: DfTopBar(
        title: 'BODY & GOAL',
        subtitle: 'So we can track progress properly',
        showBack: false,
        action: IconSquareButton(
          icon: Icons.logout_rounded,
          semanticLabel: 'Sign out',
          onPressed: _busy
              ? null
              : () => ref.read(authControllerProvider.notifier).signOut(),
        ),
      ),
      body: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Step 2 of 2 · This sets your BMI and the goal shown on your '
              'home screen.',
              style: DfText.body(color: p.textMuted, size: 13),
            ),
            const SizedBox(height: 18),
            SegmentedControl(
              items: const ['KG', 'LB'],
              selectedIndex: _unit == WeightUnit.lb ? 1 : 0,
              inset: true,
              height: 40,
              onChanged: _switchUnit,
            ),
            const SizedBox(height: 18),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: DfTextField(
                    fieldKey: const ValueKey('body-goal-height'),
                    label: 'HEIGHT',
                    hint: '172',
                    helper: 'centimetres',
                    controller: _heightController,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    validator: (value) {
                      final n = double.tryParse((value ?? '').trim());
                      if (n == null || n < 80 || n > 250) {
                        return '80–250 cm';
                      }
                      return null;
                    },
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: DfTextField(
                    fieldKey: const ValueKey('body-goal-weight'),
                    label: 'WEIGHT',
                    hint: _unit == WeightUnit.lb ? '152' : '69',
                    helper: _unit == WeightUnit.lb ? 'pounds' : 'kilograms',
                    controller: _weightController,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    validator: (value) {
                      final n = double.tryParse((value ?? '').trim());
                      if (n == null || n <= 0) return 'Enter weight';
                      final kg = displayToKg(n, _unit);
                      if (kg < 25 || kg > 300) {
                        return _unit == WeightUnit.lb
                            ? '55–660 lb'
                            : '25–300 kg';
                      }
                      return null;
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            GradientPanel(
              radius: 18,
              beamRight: 26,
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'YOUR BMI',
                          style: DfText.eyebrow(color: p.yellow).copyWith(
                            letterSpacing: 1.6,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          bmi == null ? '--' : bmi.toStringAsFixed(1),
                          style: DfText.number(38, color: p.onHero),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          bmiRangeDescription(bmi),
                          style: DfText.meta(color: p.onHeroMuted, size: 12),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: p.yellow,
                      borderRadius: BorderRadius.circular(9),
                    ),
                    child: Text(
                      bmiCategoryLabel(bmi),
                      style: DfText.eyebrow(color: p.buttonFg, size: 11)
                          .copyWith(letterSpacing: 0.6),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            Text(
              'WHAT ARE YOU HERE FOR?',
              style: DfText.eyebrow(color: p.textMuted, size: 10.5).copyWith(
                letterSpacing: 1.3,
              ),
            ),
            const SizedBox(height: 11),
            Wrap(
              spacing: 9,
              runSpacing: 9,
              children: [
                for (final goal in MemberGoal.all)
                  ChoiceChipButton(
                    label: MemberGoal.labelFor(goal),
                    selected: goal == _goal,
                    onPressed: () => setState(() => _goal = goal),
                  ),
              ],
            ),
            if (_error != null) ...[
              const SizedBox(height: 14),
              DfBanner(
                message: _error!,
                icon: Icons.error_outline_rounded,
                tone: BannerTone.warning,
              ),
            ],
          ],
        ),
      ),
      footer: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              for (var i = 1; i <= 2; i++) ...[
                if (i > 1) const SizedBox(width: 6),
                Expanded(
                  child: Container(
                    height: 4,
                    decoration: BoxDecoration(
                      color: p.yellow,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 14),
          PrimaryButton(
            label: 'FINISH SETUP',
            height: 54,
            icon: Icons.arrow_forward_rounded,
            isLoading: _busy,
            onPressed: _submit,
          ),
        ],
      ),
    );
  }
}

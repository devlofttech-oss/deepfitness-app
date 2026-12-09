import 'package:deepfitness/app/v2_theme.dart';
import 'package:deepfitness/core/models/member.dart';
import 'package:deepfitness/core/models/progress_items.dart';
import 'package:deepfitness/core/utils/units.dart';
import 'package:deepfitness/core/widgets/v2/v2_kit.dart';
import 'package:deepfitness/features/auth/application/auth_controller.dart';
import 'package:deepfitness/features/progress/application/progress_providers.dart';
import 'package:deepfitness/features/progress/data/progress_repository.dart';
import 'package:deepfitness/features/progress/domain/progress_copy.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// Weight log: the latest weigh-in with BMI, a monthly trend over three
/// months, six months or all time, and the entries behind it. Tap an entry
/// to delete it.
class WeightLogScreen extends ConsumerStatefulWidget {
  const WeightLogScreen({super.key});

  @override
  ConsumerState<WeightLogScreen> createState() => _WeightLogScreenState();
}

class _WeightLogScreenState extends ConsumerState<WeightLogScreen> {
  WeightRange _range = WeightRange.sixMonths;

  @override
  Widget build(BuildContext context) {
    final p = context.df;
    final auth = ref.watch(authControllerProvider).value;
    final member = auth?.member;
    final unit = member?.preferredUnit ?? WeightUnit.kg;
    final unitLabel = weightUnitLabel(unit);
    final isLapsed = auth?.isLapsed ?? false;
    final entriesAsync = ref.watch(measurementsProvider);

    return DfScreen(
      header: DfTopBar(
        title: 'WEIGHT LOG',
        subtitle: 'Recorded by you · $unitLabel',
        action: IconSquareButton(
          icon: Icons.settings_outlined,
          semanticLabel: 'Unit settings',
          onPressed: () => context.push('/settings'),
        ),
      ),
      body: entriesAsync.when(
        loading: () => const Padding(
          padding: EdgeInsets.only(top: 48),
          child: Center(child: CircularProgressIndicator()),
        ),
        error: (err, _) => const DfBanner(
          tone: BannerTone.warning,
          message: 'Could not load your weigh-ins. Check your connection.',
        ),
        data: (allEntries) {
          final entries = measurementsIn(allEntries, _range);
          final latest = allEntries.isEmpty ? null : allEntries.first;
          final latestKg =
              latest?.weightKg ??
              ((member?.currentWeight ?? 0) > 0 ? member!.currentWeight : null);
          final changeKg = entries.length >= 2
              ? entries.first.weightKg - entries.last.weightKg
              : null;
          final heightCm = member?.heightCm;
          final bmi = (heightCm != null && latestKg != null)
              ? computeBmi(heightCm: heightCm, weightKg: latestKg)
              : null;
          final bars = weightBars(entries, unit);

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _CurrentPanel(
                latestKg: latestKg,
                loggedAt: latest?.measuredAt,
                bmi: bmi,
                changeKg: changeKg,
                unit: unit,
              ),
              const SizedBox(height: 14),
              SegmentedControl(
                items: const ['3 MONTHS', '6 MONTHS', 'ALL TIME'],
                selectedIndex: _range.index,
                height: 38,
                onChanged: (i) =>
                    setState(() => _range = WeightRange.values[i]),
              ),
              const SizedBox(height: 14),
              if (bars.length >= 2) ...[
                DfCard(
                  radius: 20,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SectionHeader(
                        title: 'TREND',
                        trailingText:
                            '${bodyWeight(entries.last.weightKg, unit)} → '
                            '${bodyWeight(entries.first.weightKg, unit)} $unitLabel',
                      ),
                      SimpleBarChart(
                        bars: bars,
                        height: 112,
                        showValues: true,
                        highlightIndex: bars.length - 1,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
              ],
              Text(
                'RECENT ENTRIES',
                style: DfText.h4(color: p.text).copyWith(fontSize: 17),
              ),
              const SizedBox(height: 10),
              if (entries.isEmpty)
                DfCard(
                  child: Text(
                    allEntries.isEmpty
                        ? 'Log your first weigh-in to start a trend.'
                        : 'No weigh-ins in this period.',
                    style: DfText.body(color: p.textMuted),
                  ),
                )
              else
                for (var i = 0; i < entries.length; i++) ...[
                  _EntryRow(
                    entry: entries[i],
                    previous: i + 1 < entries.length ? entries[i + 1] : null,
                    unit: unit,
                    onDelete: isLapsed ? null : () => _deleteEntry(entries[i]),
                  ),
                  const SizedBox(height: 8),
                ],
              const SizedBox(height: 8),
            ],
          );
        },
      ),
      footer: (member != null && !isLapsed)
          ? PrimaryButton(
              label: "LOG TODAY'S WEIGHT",
              icon: Icons.add_rounded,
              onPressed: () => _openAddSheet(member.id, unit),
            )
          : null,
    );
  }

  Future<void> _openAddSheet(String uid, WeightUnit unit) async {
    final result = await showModalBottomSheet<({double kg, String? notes})>(
      context: context,
      isScrollControlled: true,
      backgroundColor: context.df.surface,
      shape: RoundedRectangleBorder(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        side: BorderSide(color: context.df.border),
      ),
      builder: (_) => _AddWeightSheet(unit: unit),
    );
    if (result == null || !mounted) return;
    await ref
        .read(progressRepositoryProvider)
        .addMeasurement(uid: uid, weightKg: result.kg, notes: result.notes);
  }

  Future<void> _deleteEntry(Measurement entry) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete entry?'),
        content: const Text('Remove this weight record from your log?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await ref.read(progressRepositoryProvider).deleteMeasurement(entry.id);
  }
}

class _CurrentPanel extends StatelessWidget {
  const _CurrentPanel({
    required this.latestKg,
    required this.loggedAt,
    required this.bmi,
    required this.changeKg,
    required this.unit,
  });

  final double? latestKg;
  final DateTime? loggedAt;
  final double? bmi;
  final double? changeKg;
  final WeightUnit unit;

  @override
  Widget build(BuildContext context) {
    final p = context.df;
    final meta = [
      loggedAt == null ? 'No weigh-ins yet' : loggedWhen(loggedAt!),
      if (bmi != null) 'BMI ${bmi!.toStringAsFixed(1)}',
    ].join(' · ');
    final change = changeKg;
    final down = change != null && change < 0;
    final changeColor = down ? p.success : p.warning;

    return GradientPanel(
      beamRight: 28,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'CURRENT WEIGHT',
                  style: DfText.eyebrow(color: p.yellow)
                      .copyWith(letterSpacing: 1.6),
                ),
                const SizedBox(height: 5),
                RichText(
                  text: TextSpan(
                    text: latestKg == null ? '—' : bodyWeight(latestKg!, unit),
                    style: DfText.number(46, color: p.onHero),
                    children: [
                      if (latestKg != null)
                        TextSpan(
                          text: ' ${weightUnitLabel(unit)}',
                          style: DfText.number(22, color: p.onHero),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 5),
                Text(meta, style: DfText.meta(color: p.onHeroMuted, size: 12)),
              ],
            ),
          ),
          if (change != null && weightDelta(change, unit) != '0.0')
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.4),
                borderRadius: BorderRadius.circular(9),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    down
                        ? Icons.trending_down_rounded
                        : Icons.trending_up_rounded,
                    size: 15,
                    color: changeColor,
                  ),
                  const SizedBox(width: 5),
                  Text(
                    '${kgToDisplay(change.abs(), unit).toStringAsFixed(1)} ${weightUnitLabel(unit)}',
                    style: DfText.label(color: changeColor, size: 12),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _EntryRow extends StatelessWidget {
  const _EntryRow({
    required this.entry,
    required this.previous,
    required this.unit,
    this.onDelete,
  });

  final Measurement entry;
  final Measurement? previous;
  final WeightUnit unit;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final p = context.df;
    final diffKg = previous == null
        ? null
        : entry.weightKg - previous!.weightKg;
    final note = entry.notes?.trim() ?? '';

    return Semantics(
      hint: onDelete == null ? null : 'Tap to delete',
      child: DfCard(
        radius: 13,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        onTap: onDelete,
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    weighInDayLabel(entry.measuredAt),
                    style: DfText.label(color: p.textSoft, size: 13),
                  ),
                  if (note.isNotEmpty)
                    Text(
                      note,
                      style: DfText.meta(color: p.textDim, size: 11),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                ],
              ),
            ),
            Text(
              '${bodyWeight(entry.weightKg, unit)} ${weightUnitLabel(unit)}',
              style: DfText.number(17, color: p.text),
            ),
            const SizedBox(width: 12),
            SizedBox(
              width: 44,
              child: Text(
                diffKg == null ? '' : weightDelta(diffKg, unit),
                textAlign: TextAlign.right,
                style: DfText.label(
                  color: (diffKg ?? 0) <= 0 ? p.success : p.warning,
                  size: 11.5,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AddWeightSheet extends StatefulWidget {
  const _AddWeightSheet({required this.unit});

  final WeightUnit unit;

  @override
  State<_AddWeightSheet> createState() => _AddWeightSheetState();
}

class _AddWeightSheetState extends State<_AddWeightSheet> {
  final _formKey = GlobalKey<FormState>();
  final _weightController = TextEditingController();
  final _noteController = TextEditingController();

  @override
  void dispose() {
    _weightController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.df;
    final unitSuffix = weightUnitLabel(widget.unit);
    return Padding(
      padding: EdgeInsets.fromLTRB(
        DfSpacing.screen,
        18,
        DfSpacing.screen,
        MediaQuery.viewInsetsOf(context).bottom + 20,
      ),
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text("LOG TODAY'S WEIGHT", style: DfText.h3(color: p.text)),
            const SizedBox(height: 14),
            DfTextField(
              label: 'WEIGHT ($unitSuffix)',
              hint: widget.unit == WeightUnit.kg ? 'e.g. 69.5' : 'e.g. 153.2',
              controller: _weightController,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              validator: (v) {
                final parsed = double.tryParse((v ?? '').trim());
                if (parsed == null || parsed <= 0) {
                  return 'Enter a valid weight above 0';
                }
                final kg = displayToKg(parsed, widget.unit);
                if (kg < 20 || kg > 350) {
                  return 'Weight seems out of range';
                }
                return null;
              },
            ),
            const SizedBox(height: 12),
            DfTextField(
              label: 'NOTE (OPTIONAL)',
              hint: 'Morning fasted weigh-in',
              controller: _noteController,
            ),
            const SizedBox(height: 18),
            PrimaryButton(
              label: 'SAVE WEIGHT',
              onPressed: () {
                if (!(_formKey.currentState?.validate() ?? false)) return;
                final parsed = double.parse(_weightController.text.trim());
                final kg = displayToKg(parsed, widget.unit);
                final note = _noteController.text.trim();
                Navigator.of(context)
                    .pop((kg: kg, notes: note.isEmpty ? null : note));
              },
            ),
          ],
        ),
      ),
    );
  }
}

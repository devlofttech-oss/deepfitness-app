import 'package:deepfitness/app/v2_theme.dart';
import 'package:material_ui/material_ui.dart';

/// Row of equal-width segments (Week/Month/Custom, kg/lb, All/Unread).
class SegmentedControl extends StatelessWidget {
  const SegmentedControl({
    super.key,
    required this.items,
    required this.selectedIndex,
    required this.onChanged,
    this.height = 42,
    this.inset = false,
  });

  final List<String> items;
  final int selectedIndex;
  final ValueChanged<int> onChanged;
  final double height;
  final bool inset;

  @override
  Widget build(BuildContext context) {
    final p = context.df;
    final row = Row(
      children: [
        for (var i = 0; i < items.length; i++) ...[
          if (i > 0) const SizedBox(width: 7),
          Expanded(child: _segment(context, i)),
        ],
      ],
    );

    if (!inset) return row;

    return Container(
      padding: const EdgeInsets.all(5),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: p.borderStrong),
      ),
      child: row,
    );
  }

  Widget _segment(BuildContext context, int i) {
    final p = context.df;
    final selected = i == selectedIndex;
    return Semantics(
      selected: selected,
      button: true,
      child: SizedBox(
        height: height,
        child: Material(
          color: selected
              ? p.yellow
              : (inset ? Colors.transparent : p.surface),
          borderRadius: BorderRadius.circular(inset ? 10 : 12),
          child: InkWell(
            onTap: () => onChanged(i),
            borderRadius: BorderRadius.circular(inset ? 10 : 12),
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(inset ? 10 : 12),
                border: inset
                    ? null
                    : Border.all(
                        color: selected ? p.yellow : p.border,
                      ),
              ),
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: Text(
                    items[i],
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: DfText.label(
                      color: selected ? p.buttonFg : p.textChipMuted,
                      size: 12.5,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 7-day picker strip on the Live Schedule screen.
class DayPicker extends StatelessWidget {
  const DayPicker({
    super.key,
    required this.days,
    required this.selectedIndex,
    required this.onChanged,
  });

  final List<({String dow, String num})> days;
  final int selectedIndex;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final p = context.df;
    return Row(
      children: [
        for (var i = 0; i < days.length; i++) ...[
          if (i > 0) const SizedBox(width: 8),
          Expanded(
            child: Semantics(
              selected: i == selectedIndex,
              button: true,
              child: GestureDetector(
                onTap: () => onChanged(i),
                child: Container(
                  height: 52,
                  decoration: BoxDecoration(
                    color: i == selectedIndex ? p.yellow : p.surface,
                    borderRadius: BorderRadius.circular(13),
                    border: Border.all(
                      color: i == selectedIndex ? p.yellow : p.border,
                    ),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        days[i].dow,
                        style: DfText.eyebrow(
                          size: 9.5,
                          color: i == selectedIndex ? p.buttonFg : p.textChipMuted,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        days[i].num,
                        style: DfText.number(
                          17,
                          color: i == selectedIndex ? p.buttonFg : p.textChipMuted,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

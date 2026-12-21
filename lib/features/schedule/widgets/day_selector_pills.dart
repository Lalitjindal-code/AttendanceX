import 'package:flutter/material.dart';
import '../../../core/constants/app_spacing.dart';
import '../../../core/enums/day_of_week.dart';

class DaySelectorPills extends StatefulWidget {
  final List<DayOfWeek> days;
  final int selectedDayIndex;
  final ValueChanged<int> onDaySelected;

  const DaySelectorPills({
    super.key,
    required this.days,
    required this.selectedDayIndex,
    required this.onDaySelected,
  });

  @override
  State<DaySelectorPills> createState() => _DaySelectorPillsState();
}

class _DaySelectorPillsState extends State<DaySelectorPills> {
  final keys = List.generate(7, (_) => GlobalKey());
  void reveal() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final chip = keys[widget.selectedDayIndex].currentContext;
      if (chip != null)
        Scrollable.of(chip).position.ensureVisible(chip.findRenderObject()!,
            alignment: .5,
            duration: MediaQuery.disableAnimationsOf(context)
                ? Duration.zero
                : const Duration(milliseconds: 200),
            curve: Curves.easeOutCubic);
    });
  }

  @override
  void initState() {
    super.initState();
    reveal();
  }

  @override
  void didUpdateWidget(DaySelectorPills oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selectedDayIndex != widget.selectedDayIndex) reveal();
  }

  @override
  Widget build(BuildContext context) {
    final days = widget.days;
    final selectedDayIndex = widget.selectedDayIndex;
    final onDaySelected = widget.onDaySelected;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md, vertical: AppSpacing.sm),
      child: Row(
        children: List.generate(days.length, (index) {
          final isSelected = index == selectedDayIndex;
          final day = days[index];

          return Padding(
            padding: const EdgeInsets.only(right: AppSpacing.sm),
            child: ChoiceChip(
              key: keys[index],
              label: Text(day.shortLabel),
              selected: isSelected,
              onSelected: (selected) {
                if (selected) {
                  onDaySelected(index);
                }
              },
              showCheckmark: false,
              labelStyle: TextStyle(
                color: isSelected
                    ? Theme.of(context).colorScheme.onPrimary
                    : Theme.of(context)
                        .colorScheme
                        .onSurface
                        .withValues(alpha: 0.6),
                fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
              ),
              selectedColor: Theme.of(context).colorScheme.primary,
              backgroundColor: Theme.of(context).colorScheme.surfaceContainer,
              side: isSelected
                  ? BorderSide.none
                  : BorderSide(
                      color: Theme.of(context).colorScheme.outlineVariant),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(24),
              ),
            ),
          );
        }),
      ),
    );
  }
}

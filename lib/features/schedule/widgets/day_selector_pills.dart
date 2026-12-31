import 'package:flutter/material.dart';
import 'package:attendify/core/constants/app_colors.dart';
import '../../../core/constants/app_durations.dart';
import '../../../core/widgets/scene_card.dart';
import '../../../core/enums/day_of_week.dart';
import '../../../core/widgets/motion.dart';

class DaySelectorPills extends StatelessWidget {
  const DaySelectorPills({
    super.key,
    required this.counts,
    required this.selectedDayIndex,
    required this.onDaySelected,
    required this.today,
  });
  final List<int> counts;
  final int selectedDayIndex, today;
  final ValueChanged<int> onDaySelected;
  @override
  Widget build(BuildContext context) {
    final total = counts.reduce((a, b) => a + b);
    final max = counts.reduce((a, b) => a > b ? a : b);
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : AppDurations.medium;
    return SwipeSteps(
      onStep: (d) => onDaySelected(selectedDayIndex + d),
      child: SceneCard(
        placement: SkyPlacement.week,
        scene: CardScene.summit,
        margin: const EdgeInsets.fromLTRB(16, 6, 16, 12),
        padding: const EdgeInsets.fromLTRB(10, 16, 10, 12),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          gradient: const LinearGradient(
            colors: [AppColors.heroGradientStart, AppColors.heroGradientEnd],
          ),
        ),
        child: DefaultTextStyle(
          style: const TextStyle(
            fontFamily: 'PlusJakartaSans',
            fontWeight: FontWeight.w600,
            color: Colors.white,
          ),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        '$total ${total == 1 ? 'class' : 'classes'} per week',
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    TextButton(
                      style: TextButton.styleFrom(
                        foregroundColor: const Color(0xffd8e4ff),
                      ),
                      onPressed: () => onDaySelected(today),
                      child: const Text(
                        'Today',
                        style: TextStyle(
                          fontFamily: 'PlusJakartaSans',
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Row(
                children: [
                  for (int i = 0; i < 7; i++)
                    Expanded(
                      child: Builder(
                        builder: (context) {
                          final selected = i == selectedDayIndex;
                          final day = DayOfWeek.values[i];
                          final ink = selected
                              ? const Color(0xff162454)
                              : Colors.white;
                          return Semantics(
                            button: true,
                            selected: selected,
                            label:
                                '${day.label}, ${counts[i]} classes${i == today ? ', today' : ''}',
                            excludeSemantics: true,
                            onTap: () => onDaySelected(i),
                            child: GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: () => onDaySelected(i),
                              child: AnimatedContainer(
                                duration: duration,
                                curve: Curves.easeOutCubic,
                                margin: const EdgeInsets.symmetric(
                                  horizontal: 2,
                                ),
                                padding: const EdgeInsets.symmetric(
                                  vertical: 10,
                                  horizontal: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: selected
                                      ? Colors.white
                                      : Colors.transparent,
                                  borderRadius: BorderRadius.circular(15),
                                  border: Border.all(
                                    color: i == today && !selected
                                        ? Colors.white.withValues(alpha: 0.55)
                                        : Colors.transparent,
                                  ),
                                ),
                                child: Column(
                                  children: [
                                    FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: Text(
                                        day.shortLabel,
                                        style: TextStyle(
                                          color: ink,
                                          fontSize: 12,
                                        ),
                                      ),
                                    ),
                                    SizedBox(
                                      height: 38,
                                      child: Align(
                                        alignment: Alignment.bottomCenter,
                                        child: TweenAnimationBuilder<double>(
                                          tween: Tween(
                                            begin: 0,
                                            end: max == 0 ? 0 : counts[i] / max,
                                          ),
                                          duration: duration,
                                          curve: Curves.easeOutCubic,
                                          builder: (_, v, child) => Container(
                                            width: 9,
                                            height: 3 + 27 * v,
                                            decoration: BoxDecoration(
                                              color: selected
                                                  ? Theme.of(
                                                      context,
                                                    ).colorScheme.primary
                                                  : counts[i] == 0
                                                  ? Colors.white.withValues(
                                                      alpha: 0.28,
                                                    )
                                                  : Colors.white.withValues(
                                                      alpha: 0.82,
                                                    ),
                                              borderRadius:
                                                  BorderRadius.circular(6),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      '${counts[i]}',
                                      style: TextStyle(
                                        color: ink,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

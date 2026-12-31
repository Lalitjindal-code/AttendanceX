import 'package:flutter/material.dart';
import '../models/dashboard_state.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_durations.dart';
import '../../../core/constants/app_radius.dart';
import '../../../core/utils/percent_format.dart';

class TodayHeading extends StatelessWidget {
  const TodayHeading({
    super.key,
    required this.marked,
    required this.total,
    required this.edit,
  });
  final int marked, total;
  final VoidCallback edit;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 12, 0),
      child: Row(
        children: [
          Expanded(
            child: Text(
              "Today's classes",
              style: theme.textTheme.titleLarge?.copyWith(
                fontSize: 20,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          if (total > 0) ...[
            Semantics(
              label: '$marked of $total classes marked',
              excludeSemantics: true,
              child: Text(
                '$marked/$total',
                style: theme.textTheme.labelLarge?.copyWith(
                  color: theme.colorScheme.primary,
                ),
              ),
            ),
            IconButton(
              tooltip: 'Mark full day',
              onPressed: edit,
              icon: const Icon(Icons.edit_calendar_rounded, size: 21),
            ),
          ],
        ],
      ),
    );
  }
}

class QuickStatsRow extends StatelessWidget {
  const QuickStatsRow({
    super.key,
    required this.quickStats,
    required this.goal,
  });
  final QuickStats quickStats;

  /// The user's configured attendance goal; bar colour and the displayed
  /// percentage must not assume a hardcoded 75%.
  final double goal;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    final stats = quickStats;
    final items = [
      ('Today', stats.attendedToday, stats.totalToday),
      ('This week', stats.attendedThisWeek, stats.totalThisWeek),
      ('This month', stats.attendedThisMonth, stats.totalThisMonth),
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Attendance breakdown',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 12),
          Material(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppRadius.card),
              side: BorderSide(color: c.outlineVariant.withValues(alpha: .55)),
            ),
            clipBehavior: Clip.antiAlias,
            color: theme.cardTheme.color,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  for (final (label, n, d) in items) ...[
                    if (label != 'Today') const SizedBox(height: 16),
                    Builder(
                      builder: (context) {
                        final pct = d == 0 ? 0.0 : (n / d) * 100;
                        final isDark = theme.brightness == Brightness.dark;
                        final barColor = d == 0
                            ? c.primary
                            : pct >= goal
                            ? (isDark
                                  ? AppColors.presentDark
                                  : AppColors.present)
                            : (isDark
                                  ? AppColors.absentDark
                                  : AppColors.absent);
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            LayoutBuilder(
                              builder: (context, box) {
                                final valueText = Text(
                                  d == 0
                                      ? '—'
                                      : '$n / $d  ·  ${formatPercentForGoal(pct, goal, fractionDigits: 0)}%',
                                  style: theme.textTheme.labelLarge?.copyWith(
                                    color: d == 0
                                        ? c.onSurfaceVariant
                                        : barColor,
                                    fontWeight: FontWeight.w700,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                );
                                final labelText = Text(
                                  label,
                                  style: theme.textTheme.bodyMedium,
                                );
                                if (box.maxWidth < 260 ||
                                    MediaQuery.textScalerOf(context).scale(14) >
                                        20) {
                                  return Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      labelText,
                                      const SizedBox(height: 2),
                                      valueText,
                                    ],
                                  );
                                }
                                return Row(
                                  children: [
                                    Expanded(child: labelText),
                                    const SizedBox(width: 8),
                                    valueText,
                                  ],
                                );
                              },
                            ),
                            const SizedBox(height: 7),
                            TweenAnimationBuilder<double>(
                              duration: MediaQuery.disableAnimationsOf(context)
                                  ? Duration.zero
                                  : AppDurations.attendance,
                              curve: Curves.easeOutCubic,
                              tween: Tween(begin: 0, end: d == 0 ? 0 : n / d),
                              builder: (context, v, _) =>
                                  LinearProgressIndicator(
                                    value: v,
                                    minHeight: 6,
                                    borderRadius: BorderRadius.circular(
                                      AppRadius.circular,
                                    ),
                                    color: c.primary,
                                    backgroundColor: c.surfaceContainerHighest,
                                    semanticsLabel: d == 0
                                        ? 'No records'
                                        : '$n of $d attended',
                                  ),
                            ),
                          ],
                        );
                      },
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

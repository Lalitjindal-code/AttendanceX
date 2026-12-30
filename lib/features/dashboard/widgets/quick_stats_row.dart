import 'package:flutter/material.dart';
import '../models/dashboard_state.dart';
import '../../../core/constants/app_durations.dart';
import '../../../core/constants/app_radius.dart';

class TodayHeading extends StatelessWidget {
  const TodayHeading(
      {super.key,
      required this.marked,
      required this.total,
      required this.edit});
  final int marked, total;
  final VoidCallback edit;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 12, 0),
        child: Row(children: [
          Expanded(
              child: Text("Today's classes",
                  style: theme.textTheme.titleLarge
                      ?.copyWith(fontSize: 20, fontWeight: FontWeight.w800))),
          if (total > 0) ...[
            Semantics(
                label: '$marked of $total classes marked',
                excludeSemantics: true,
                child: Text('$marked/$total',
                    style: theme.textTheme.labelLarge
                        ?.copyWith(color: theme.colorScheme.primary))),
            IconButton(
                tooltip: 'Mark full day',
                onPressed: edit,
                icon: const Icon(Icons.edit_calendar_rounded, size: 21))
          ]
        ]));
  }
}

class QuickStatsRow extends StatelessWidget {
  const QuickStatsRow({super.key, required this.quickStats});
  final QuickStats quickStats;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    final stats = quickStats;
    final items = [
      ('Today', stats.attendedToday, stats.totalToday),
      ('This week', stats.attendedThisWeek, stats.totalThisWeek),
      ('This month', stats.attendedThisMonth, stats.totalThisMonth)
    ];
    return Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Attendance breakdown',
              style: theme.textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 12),
          Material(
              borderRadius: BorderRadius.circular(AppRadius.card),
              color: theme.cardTheme.color,
              child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(children: [
                    for (final (label, n, d) in items) ...[
                      if (label != 'Today') const SizedBox(height: 16),
                      Row(children: [
                        Expanded(
                            child:
                                Text(label, style: theme.textTheme.bodyMedium)),
                        Text(d == 0 ? '—' : '$n / $d',
                            style: theme.textTheme.labelLarge?.copyWith(
                              fontFeatures: const [
                                FontFeature.tabularFigures()
                              ],
                            ))
                      ]),
                      const SizedBox(height: 7),
                      TweenAnimationBuilder<double>(
                          duration: MediaQuery.disableAnimationsOf(context)
                              ? Duration.zero
                              : AppDurations.attendance,
                          curve: Curves.easeOutCubic,
                          tween: Tween(begin: 0, end: d == 0 ? 0 : n / d),
                          builder: (context, v, _) => LinearProgressIndicator(
                              value: v,
                              minHeight: 6,
                              borderRadius:
                                  BorderRadius.circular(AppRadius.circular),
                              color: c.primary,
                              backgroundColor: c.surfaceContainerHighest,
                              semanticsLabel:
                                  d == 0 ? 'No records' : '$n of $d attended'))
                    ]
                  ])))
        ]));
  }
}

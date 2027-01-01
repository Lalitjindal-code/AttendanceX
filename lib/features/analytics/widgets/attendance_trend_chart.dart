import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../../core/models/app_settings.dart';
import '../../../database/collections/attendance_collection.dart';
import '../../../database/collections/semester_collection.dart';
import '../../../engines/attendance_engine.dart';
import '../models/subject_statistics.dart';

/// A single weekly cumulative attendance point computed by [AttendanceEngine].
class WeeklyTrendPoint {
  const WeeklyTrendPoint({
    required this.weekStart,
    required this.percentage,
    required this.effectivePresent,
    required this.effectiveTotal,
  });

  final DateTime weekStart;
  final double percentage;
  final int effectivePresent;
  final int effectiveTotal;
}

/// Computes weekly cumulative overall % points using [AttendanceEngine] so
/// Medical / GT policy rules are never duplicated.
List<WeeklyTrendPoint> computeWeeklyTrendPoints({
  required List<Attendance> attendances,
  required AppSettings settings,
  required Semester semester,
  DateTime? today,
}) {
  final scoped =
      attendances
          .where((a) => AttendanceEngine.isWithinSemester(a.date, semester))
          .toList()
        ..sort((a, b) => a.date.compareTo(b.date));
  if (scoped.isEmpty) return const [];

  DateTime mondayOf(DateTime d) {
    final day = DateTime(d.year, d.month, d.day);
    return day.subtract(Duration(days: day.weekday - 1));
  }

  final byWeek = <DateTime, List<Attendance>>{};
  for (final record in scoped) {
    final week = mondayOf(record.date);
    (byWeek[week] ??= []).add(record);
  }
  final weeks = byWeek.keys.toList()..sort();
  if (weeks.length < 2) return const [];

  final cumulative = <Attendance>[];
  final points = <WeeklyTrendPoint>[];
  for (final week in weeks) {
    cumulative.addAll(byWeek[week]!);
    final summary = AttendanceEngine.calculateOverallSummary(
      cumulative,
      settings,
      semester,
      today: today,
    );
    if (summary.effectiveTotal == 0) continue;
    points.add(
      WeeklyTrendPoint(
        weekStart: week,
        percentage: summary.attendancePercentage,
        effectivePresent: summary.effectivePresent,
        effectiveTotal: summary.effectiveTotal,
      ),
    );
  }
  return points.length < 2 ? const [] : points;
}

/// Weekly overall % line chart + per-subject current % bar chart with a
/// 75% reference line. Uses `fl_chart`.
class AttendanceTrendCard extends StatelessWidget {
  const AttendanceTrendCard({
    super.key,
    required this.weeklyPoints,
    required this.subjectStats,
    this.referencePercent = 75.0,
  });

  final List<WeeklyTrendPoint> weeklyPoints;
  final List<SubjectStatistics> subjectStats;
  final double referencePercent;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final hasTrend = weeklyPoints.length >= 2;
    final activeSubjects = subjectStats
        .where((s) => s.summary.effectiveTotal > 0)
        .toList();

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Attendance Trend',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Weekly overall % · ${referencePercent.round()}% target line',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 16),
            if (!hasTrend)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 20),
                child: Center(
                  child: Text(
                    'Need at least 2 weeks of attendance data to show the trend.',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ),
              )
            else
              SizedBox(
                height: 180,
                child: LineChart(
                  LineChartData(
                    minY: 0,
                    maxY: 100,
                    extraLinesData: ExtraLinesData(
                      horizontalLines: [
                        HorizontalLine(
                          y: referencePercent,
                          color: colors.error.withValues(alpha: 0.7),
                          strokeWidth: 1.5,
                          dashArray: [6, 4],
                          label: HorizontalLineLabel(
                            show: true,
                            alignment: Alignment.topRight,
                            style: TextStyle(
                              fontSize: 10,
                              color: colors.error,
                              fontWeight: FontWeight.w700,
                            ),
                            labelResolver: (_) =>
                                '${referencePercent.round()}%',
                          ),
                        ),
                      ],
                    ),
                    gridData: const FlGridData(show: true),
                    borderData: FlBorderData(show: false),
                    titlesData: FlTitlesData(
                      topTitles: const AxisTitles(
                        sideTitles: SideTitles(showTitles: false),
                      ),
                      rightTitles: const AxisTitles(
                        sideTitles: SideTitles(showTitles: false),
                      ),
                      leftTitles: AxisTitles(
                        sideTitles: SideTitles(
                          showTitles: true,
                          reservedSize: 34,
                          interval: 25,
                          getTitlesWidget: (v, _) => Text(
                            '${v.toInt()}%',
                            style: theme.textTheme.labelSmall,
                          ),
                        ),
                      ),
                      bottomTitles: AxisTitles(
                        sideTitles: SideTitles(
                          showTitles: true,
                          interval: (weeklyPoints.length / 4).ceilToDouble(),
                          getTitlesWidget: (v, _) {
                            final i = v.toInt();
                            if (i < 0 || i >= weeklyPoints.length) {
                              return const SizedBox.shrink();
                            }
                            return Padding(
                              padding: const EdgeInsets.only(top: 4),
                              child: Text(
                                DateFormat(
                                  'd MMM',
                                ).format(weeklyPoints[i].weekStart),
                                style: theme.textTheme.labelSmall,
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                    lineBarsData: [
                      LineChartBarData(
                        isCurved: true,
                        color: colors.primary,
                        barWidth: 3,
                        dotData: const FlDotData(show: true),
                        belowBarData: BarAreaData(
                          show: true,
                          color: colors.primary.withValues(alpha: 0.14),
                        ),
                        spots: [
                          for (var i = 0; i < weeklyPoints.length; i++)
                            FlSpot(i.toDouble(), weeklyPoints[i].percentage),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            if (activeSubjects.isNotEmpty) ...[
              const SizedBox(height: 20),
              Text(
                'By subject',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                height: 180,
                child: BarChart(
                  BarChartData(
                    minY: 0,
                    maxY: 100,
                    extraLinesData: ExtraLinesData(
                      horizontalLines: [
                        HorizontalLine(
                          y: referencePercent,
                          color: colors.error.withValues(alpha: 0.7),
                          strokeWidth: 1.5,
                          dashArray: [6, 4],
                        ),
                      ],
                    ),
                    borderData: FlBorderData(show: false),
                    gridData: const FlGridData(show: true),
                    titlesData: FlTitlesData(
                      topTitles: const AxisTitles(
                        sideTitles: SideTitles(showTitles: false),
                      ),
                      rightTitles: const AxisTitles(
                        sideTitles: SideTitles(showTitles: false),
                      ),
                      leftTitles: AxisTitles(
                        sideTitles: SideTitles(
                          showTitles: true,
                          reservedSize: 34,
                          interval: 25,
                          getTitlesWidget: (v, _) => Text(
                            '${v.toInt()}%',
                            style: theme.textTheme.labelSmall,
                          ),
                        ),
                      ),
                      bottomTitles: AxisTitles(
                        sideTitles: SideTitles(
                          showTitles: true,
                          getTitlesWidget: (v, _) {
                            final i = v.toInt();
                            if (i < 0 || i >= activeSubjects.length) {
                              return const SizedBox.shrink();
                            }
                            final name = activeSubjects[i].subject.name;
                            final short = name.length > 6
                                ? name.substring(0, 6)
                                : name;
                            return Padding(
                              padding: const EdgeInsets.only(top: 4),
                              child: Text(
                                short,
                                style: theme.textTheme.labelSmall,
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                    barGroups: [
                      for (var i = 0; i < activeSubjects.length; i++)
                        BarChartGroupData(
                          x: i,
                          barRods: [
                            BarChartRodData(
                              toY: activeSubjects[i]
                                  .summary
                                  .attendancePercentage,
                              width: 16,
                              borderRadius: const BorderRadius.vertical(
                                top: Radius.circular(6),
                              ),
                              color:
                                  activeSubjects[i]
                                          .summary
                                          .attendancePercentage >=
                                      referencePercent
                                  ? colors.primary
                                  : colors.error,
                            ),
                          ],
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

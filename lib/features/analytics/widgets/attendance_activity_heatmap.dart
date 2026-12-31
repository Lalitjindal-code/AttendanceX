import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/enums/attendance_status.dart';
import '../../../core/enums/gt_mode.dart';
import '../../../database/collections/attendance_collection.dart';
import 'package:attendify/core/models/app_settings.dart';

class DayAttendanceStats {
  final int present;
  final int absent;
  final int other;

  const DayAttendanceStats({this.present = 0, this.absent = 0, this.other = 0});

  int get effectiveTotal => present + absent;
  int get totalRecords => present + absent + other;
  double get rate => effectiveTotal == 0 ? 0.0 : present / effectiveTotal;
}

class AttendanceActivityHeatmap extends StatefulWidget {
  const AttendanceActivityHeatmap({
    super.key,
    required this.attendances,
    this.settings = const AppSettings(),
    this.weeks = 16,
    this.today,
  });

  final List<Attendance> attendances;
  final AppSettings settings;
  final int weeks;
  final DateTime? today;

  /// Aggregates attendance records by normalized local calendar date.
  static Map<DateTime, DayAttendanceStats> buildDailyStats(
    List<Attendance> attendances, {
    AppSettings settings = const AppSettings(),
  }) {
    final map = <DateTime, DayAttendanceStats>{};
    for (final a in attendances) {
      final day = DateTime(a.date.year, a.date.month, a.date.day);
      final prev = map[day] ?? const DayAttendanceStats();
      switch (a.status) {
        case AttendanceStatus.present:
          map[day] = DayAttendanceStats(
            present: prev.present + 1,
            absent: prev.absent,
            other: prev.other,
          );
          break;
        case AttendanceStatus.medical:
          map[day] = settings.medicalCountsAsPresent
              ? DayAttendanceStats(
                  present: prev.present + 1,
                  absent: prev.absent,
                  other: prev.other,
                )
              : DayAttendanceStats(
                  present: prev.present,
                  absent: prev.absent,
                  other: prev.other + 1,
                );
          break;
        case AttendanceStatus.absent:
          map[day] = DayAttendanceStats(
            present: prev.present,
            absent: prev.absent + 1,
            other: prev.other,
          );
          break;
        case AttendanceStatus.gt:
          map[day] = switch (settings.gtMode) {
            GtMode.countAsPresent => DayAttendanceStats(
              present: prev.present + 1,
              absent: prev.absent,
              other: prev.other,
            ),
            GtMode.countAsAbsent => DayAttendanceStats(
              present: prev.present,
              absent: prev.absent + 1,
              other: prev.other,
            ),
            GtMode.exclude => DayAttendanceStats(
              present: prev.present,
              absent: prev.absent,
              other: prev.other + 1,
            ),
          };
          break;
        case AttendanceStatus.holiday:
        case AttendanceStatus.exam:
          map[day] = DayAttendanceStats(
            present: prev.present,
            absent: prev.absent,
            other: prev.other + 1,
          );
          break;
        case AttendanceStatus.pending:
          break;
      }
    }
    return map;
  }

  @override
  State<AttendanceActivityHeatmap> createState() =>
      _AttendanceActivityHeatmapState();
}

class _AttendanceActivityHeatmapState extends State<AttendanceActivityHeatmap> {
  final ScrollController _scrollController = ScrollController();
  DateTime? _selectedDate;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.jumpTo(_scrollController.position.maxScrollExtent);
      }
    });
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  Color _cellColor(DayAttendanceStats? stats, ColorScheme c, bool dark) {
    if (stats == null || stats.effectiveTotal == 0) {
      return c.surfaceContainerHighest.withValues(alpha: dark ? 0.55 : 0.75);
    }
    final success = dark ? AppColors.presentDark : AppColors.present;
    final warning = dark ? AppColors.medicalDark : AppColors.medical;
    if (stats.present == 0) {
      return c.error.withValues(alpha: stats.absent >= 2 ? 0.85 : 0.45);
    }
    if (stats.absent == 0) {
      return success.withValues(alpha: stats.present >= 3 ? 1.0 : 0.72);
    }
    if (stats.rate >= 0.75) {
      return success.withValues(alpha: 0.45);
    }
    return warning.withValues(alpha: 0.65);
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final c = t.colorScheme;
    final dark = t.brightness == Brightness.dark;
    final nowRaw = widget.today ?? DateTime.now();
    final today = DateTime(nowRaw.year, nowRaw.month, nowRaw.day);
    final dailyStats = AttendanceActivityHeatmap.buildDailyStats(
      widget.attendances,
      settings: widget.settings,
    );

    // Align grid start to Monday of (weeks - 1) weeks ago
    final currentWeekMonday = today.subtract(
      Duration(days: today.weekday - DateTime.monday),
    );
    final gridStart = currentWeekMonday.subtract(
      Duration(days: (widget.weeks - 1) * 7),
    );

    final selectedStats = _selectedDate == null
        ? null
        : dailyStats[_selectedDate];
    final totalAttended = dailyStats.values.fold<int>(
      0,
      (sum, s) => sum + s.present,
    );
    final totalDaysActive = dailyStats.values
        .where((s) => s.effectiveTotal > 0)
        .length;

    const cellSize = 15.0;
    const cellGap = 4.0;

    return Material(
      color: t.cardTheme.color,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: BorderSide(color: c.outlineVariant.withValues(alpha: 0.5)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    '$totalAttended attended across $totalDaysActive active days',
                    style: t.textTheme.labelLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Text(
                  'Last ${widget.weeks} wks',
                  style: t.textTheme.labelSmall?.copyWith(
                    color: c.onSurfaceVariant,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Weekday axis labels (Mon, Wed, Fri)
                Padding(
                  padding: const EdgeInsets.only(top: 18, right: 8),
                  child: Column(
                    children: [
                      for (int row = 0; row < 7; row++)
                        SizedBox(
                          height: cellSize + cellGap,
                          child: Center(
                            child: Text(
                              row == 0
                                  ? 'M'
                                  : row == 2
                                  ? 'W'
                                  : row == 4
                                  ? 'F'
                                  : '',
                              style: t.textTheme.labelSmall?.copyWith(
                                fontSize: 11,
                                color: c.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                Expanded(
                  child: SingleChildScrollView(
                    controller: _scrollController,
                    scrollDirection: Axis.horizontal,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Month labels row
                        Row(
                          children: [
                            for (int w = 0; w < widget.weeks; w++)
                              Builder(
                                builder: (_) {
                                  final weekDate = gridStart.add(
                                    Duration(days: w * 7),
                                  );
                                  final prevWeekDate = w == 0
                                      ? null
                                      : gridStart.add(
                                          Duration(days: (w - 1) * 7),
                                        );
                                  final showMonth =
                                      w == 0 ||
                                      weekDate.month != prevWeekDate!.month;
                                  return SizedBox(
                                    width: cellSize + cellGap,
                                    height: 18,
                                    child: showMonth
                                        ? Text(
                                            DateFormat('MMM').format(weekDate),
                                            overflow: TextOverflow.visible,
                                            softWrap: false,
                                            style: t.textTheme.labelSmall
                                                ?.copyWith(
                                                  fontSize: 11,
                                                  color: c.onSurfaceVariant,
                                                ),
                                          )
                                        : null,
                                  );
                                },
                              ),
                          ],
                        ),
                        // 7xN contribution matrix
                        for (int dayRow = 0; dayRow < 7; dayRow++)
                          Row(
                            children: [
                              for (int w = 0; w < widget.weeks; w++)
                                Builder(
                                  builder: (_) {
                                    final date = gridStart.add(
                                      Duration(days: w * 7 + dayRow),
                                    );
                                    if (date.isAfter(today)) {
                                      return const SizedBox(
                                        width: cellSize + cellGap,
                                        height: cellSize + cellGap,
                                      );
                                    }
                                    final stats = dailyStats[date];
                                    final isSelected = _selectedDate == date;
                                    final semLabel =
                                        stats == null ||
                                            stats.effectiveTotal == 0
                                        ? '${DateFormat.yMMMd().format(date)}, no classes recorded'
                                        : '${DateFormat.yMMMd().format(date)}, ${stats.present} of ${stats.effectiveTotal} attended';
                                    return Semantics(
                                      button: true,
                                      selected: isSelected,
                                      label: semLabel,
                                      child: GestureDetector(
                                        onTap: () => setState(
                                          () => _selectedDate = isSelected
                                              ? null
                                              : date,
                                        ),
                                        child: Container(
                                          width: cellSize,
                                          height: cellSize,
                                          margin: const EdgeInsets.only(
                                            right: cellGap,
                                            bottom: cellGap,
                                          ),
                                          decoration: BoxDecoration(
                                            color: _cellColor(stats, c, dark),
                                            borderRadius: BorderRadius.circular(
                                              4,
                                            ),
                                            border: isSelected
                                                ? Border.all(
                                                    color: c.primary,
                                                    width: 1.8,
                                                  )
                                                : null,
                                          ),
                                        ),
                                      ),
                                    );
                                  },
                                ),
                            ],
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: Text(
                    _selectedDate == null
                        ? 'Tap any square to inspect daily attendance'
                        : '${DateFormat('EEE, d MMM').format(_selectedDate!)}  ·  ${selectedStats == null || selectedStats.effectiveTotal == 0 ? 'No classes recorded' : '${selectedStats.present}/${selectedStats.effectiveTotal} attended'}',
                    style: t.textTheme.bodySmall?.copyWith(
                      color: _selectedDate == null
                          ? c.onSurfaceVariant
                          : c.onSurface,
                      fontWeight: _selectedDate == null
                          ? FontWeight.normal
                          : FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  'Missed',
                  style: t.textTheme.labelSmall?.copyWith(
                    fontSize: 11,
                    color: c.onSurfaceVariant,
                  ),
                ),
                const SizedBox(width: 4),
                _legendBox(c.error.withValues(alpha: 0.6)),
                _legendBox(c.surfaceContainerHighest),
                _legendBox(
                  (dark ? AppColors.presentDark : AppColors.present).withValues(
                    alpha: 0.55,
                  ),
                ),
                _legendBox(dark ? AppColors.presentDark : AppColors.present),
                const SizedBox(width: 4),
                Text(
                  '100%',
                  style: t.textTheme.labelSmall?.copyWith(
                    fontSize: 11,
                    color: c.onSurfaceVariant,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _legendBox(Color color) {
    return Container(
      width: 10,
      height: 10,
      margin: const EdgeInsets.symmetric(horizontal: 1.5),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(2.5),
      ),
    );
  }
}

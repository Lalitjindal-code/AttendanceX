import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../../core/constants/app_durations.dart';

class BunkHeatmapChart extends StatefulWidget {
  const BunkHeatmapChart({super.key, required this.heatmapData, this.today});
  final Map<DateTime, int> heatmapData;
  final DateTime? today;
  @override
  State<BunkHeatmapChart> createState() => _HeatmapState();
}

class _HeatmapState extends State<BunkHeatmapChart> {
  static const int _fixedRowCount = 6;
  static const double _cellHeight = 38.0;
  static const double _cellGap = 2.0;

  late DateTime _month;
  DateTime? _selected;
  int _direction = 1;

  late Map<DateTime, int> _normalizedCounts;
  late Map<int, int> _monthlyTotals;

  static final DateFormat _monthFormat = DateFormat('MMMM yyyy');
  static final DateFormat _selectedDayFormat = DateFormat('d MMM');
  static final DateFormat _semanticsFormat = DateFormat.yMMMd();

  static int _monthKey(DateTime d) => d.year * 12 + d.month;

  @override
  void initState() {
    super.initState();
    final now = widget.today ?? DateTime.now();
    _month = DateTime(now.year, now.month);
    _rebuildCache();
  }

  @override
  void didUpdateWidget(covariant BunkHeatmapChart oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.heatmapData, widget.heatmapData)) {
      _rebuildCache();
      if (_selected != null && !_normalizedCounts.containsKey(_selected)) {
        // Keep selection valid even if count dropped to zero
        _selected = DateTime(_selected!.year, _selected!.month, _selected!.day);
      }
    }
  }

  void _rebuildCache() {
    final counts = <DateTime, int>{};
    final totals = <int, int>{};
    widget.heatmapData.forEach((rawKey, value) {
      if (value <= 0) return;
      final key = DateTime(rawKey.year, rawKey.month, rawKey.day);
      counts[key] = (counts[key] ?? 0) + value;
      final mKey = _monthKey(key);
      totals[mKey] = (totals[mKey] ?? 0) + value;
    });
    _normalizedCounts = counts;
    _monthlyTotals = totals;
  }

  void _move(int by) {
    setState(() {
      _direction = by >= 0 ? 1 : -1;
      _month = DateTime(_month.year, _month.month + by);
      _selected = null;
    });
  }

  void _selectDay(DateTime d) {
    setState(() {
      _selected = _selected == d ? null : d;
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final c = t.colorScheme;
    final reduced = MediaQuery.disableAnimationsOf(context);
    final duration = reduced ? Duration.zero : AppDurations.normal;

    final daysInMonth = DateTime(_month.year, _month.month + 1, 0).day;
    final startOffset = _month.weekday - 1;
    final monthMissed = _monthlyTotals[_monthKey(_month)] ?? 0;
    final detail = _selected == null
        ? monthMissed
        : (_normalizedCounts[_selected!] ?? 0);
    final monthLabel = _monthFormat.format(_month);

    return Material(
      color: t.cardTheme.color,
      borderRadius: BorderRadius.circular(22),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                IconButton(
                  tooltip: 'Previous month',
                  onPressed: () => _move(-1),
                  icon: const Icon(Icons.chevron_left_rounded),
                ),
                Expanded(
                  child: SizedBox(
                    height: 28,
                    child: Center(
                      child: AnimatedSwitcher(
                        duration: duration,
                        transitionBuilder: (child, animation) {
                          if (reduced) return child;
                          return FadeTransition(
                            opacity: animation,
                            child: child,
                          );
                        },
                        child: Text(
                          monthLabel,
                          key: ValueKey(monthLabel),
                          textAlign: TextAlign.center,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: t.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Next month',
                  onPressed: () => _move(1),
                  icon: const Icon(Icons.chevron_right_rounded),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                for (final d in const ['M', 'T', 'W', 'T', 'F', 'S', 'S'])
                  Expanded(
                    child: Center(
                      child: Text(
                        d,
                        style: t.textTheme.labelSmall?.copyWith(
                          color: c.onSurfaceVariant,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            RepaintBoundary(
              child: SizedBox(
                height: _fixedRowCount * (_cellHeight + _cellGap * 2),
                child: AnimatedSwitcher(
                  duration: duration,
                  switchInCurve: Curves.easeOutCubic,
                  switchOutCurve: Curves.easeInCubic,
                  layoutBuilder: (currentChild, previousChildren) {
                    return Stack(
                      alignment: Alignment.topCenter,
                      children: [
                        ...previousChildren,
                        if (currentChild != null) currentChild,
                      ],
                    );
                  },
                  transitionBuilder: (child, animation) {
                    if (reduced) return child;
                    final isIncoming = child.key == ValueKey(_monthKey(_month));
                    final beginX = isIncoming
                        ? 0.06 * _direction
                        : -0.06 * _direction;
                    return FadeTransition(
                      opacity: animation,
                      child: SlideTransition(
                        position: Tween<Offset>(
                          begin: Offset(beginX, 0),
                          end: Offset.zero,
                        ).animate(animation),
                        child: child,
                      ),
                    );
                  },
                  child: Column(
                    key: ValueKey(_monthKey(_month)),
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (int r = 0; r < _fixedRowCount; r++)
                        Row(
                          children: [
                            for (int col = 0; col < 7; col++)
                              Expanded(
                                child: _buildCell(
                                  row: r,
                                  col: col,
                                  offset: startOffset,
                                  daysInMonth: daysInMonth,
                                  colorScheme: c,
                                  textTheme: t.textTheme,
                                ),
                              ),
                          ],
                        ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 10),
            Text(
              '${_selected == null ? 'This month' : _selectedDayFormat.format(_selected!)}  ·  $detail missed ${detail == 1 ? 'class' : 'classes'}',
              style: t.textTheme.labelLarge?.copyWith(
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Darker cells show more absences. Tap a date for its count.',
              textAlign: TextAlign.center,
              style: t.textTheme.bodySmall?.copyWith(color: c.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCell({
    required int row,
    required int col,
    required int offset,
    required int daysInMonth,
    required ColorScheme colorScheme,
    required TextTheme textTheme,
  }) {
    final dayNumber = row * 7 + col - offset + 1;
    if (dayNumber < 1 || dayNumber > daysInMonth) {
      return const SizedBox(height: _cellHeight + _cellGap * 2);
    }
    final d = DateTime(_month.year, _month.month, dayNumber);
    final value = _normalizedCounts[d] ?? 0;
    final isSelected = _selected == d;
    return _HeatmapDayCell(
      dayNumber: dayNumber,
      value: value,
      isSelected: isSelected,
      height: _cellHeight,
      gap: _cellGap,
      semanticsLabel: '${_semanticsFormat.format(d)}, $value missed',
      colorScheme: colorScheme,
      textTheme: textTheme,
      onTap: () => _selectDay(d),
    );
  }
}

class _HeatmapDayCell extends StatelessWidget {
  const _HeatmapDayCell({
    required this.dayNumber,
    required this.value,
    required this.isSelected,
    required this.height,
    required this.gap,
    required this.semanticsLabel,
    required this.colorScheme,
    required this.textTheme,
    required this.onTap,
  });

  final int dayNumber;
  final int value;
  final bool isSelected;
  final double height;
  final double gap;
  final String semanticsLabel;
  final ColorScheme colorScheme;
  final TextTheme textTheme;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final bgColor = value == 0
        ? colorScheme.surfaceContainer
        : value >= 3
        ? colorScheme.error
        : colorScheme.error.withValues(alpha: value == 1 ? 0.16 : 0.34);
    final fgColor = value >= 3 ? colorScheme.onError : colorScheme.onSurface;

    return Padding(
      padding: EdgeInsets.all(gap),
      child: Semantics(
        button: true,
        selected: isSelected,
        label: semanticsLabel,
        child: Material(
          color: bgColor,
          borderRadius: BorderRadius.circular(10),
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(10),
            child: Container(
              height: height,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: isSelected ? colorScheme.primary : Colors.transparent,
                  width: 2,
                ),
              ),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  '$dayNumber',
                  style: textTheme.labelMedium?.copyWith(
                    color: fgColor,
                    fontWeight: value > 0 || isSelected
                        ? FontWeight.w700
                        : FontWeight.w500,
                    fontFeatures: const [FontFeature.tabularFigures()],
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

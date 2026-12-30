import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../../core/enums/day_of_week.dart';
import '../models/analytics_state.dart';

typedef _Point = ({String label, String name, int present, int total});

class AttendancePatterns extends StatefulWidget {
  const AttendancePatterns({super.key, required this.data, required this.goal});
  final AnalyticsState data;
  final double goal;
  @override
  State<AttendancePatterns> createState() => _PatternsState();
}

class _PatternsState extends State<AttendancePatterns> {
  bool weekly = false;
  int? selection;
  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context), c = t.colorScheme;
    final points = <_Point>[];
    if (weekly) {
      for (final e in widget.data.dayOfWeekTrends) {
        final day = DayOfWeek.fromInt(e.weekday);
        points.add((
          label: day.shortLabel,
          name: day.label,
          present: e.presentCount,
          total: e.totalCount,
        ));
      }
    } else {
      for (final e in widget.data.monthlyTrends) {
        final date = DateTime(e.year, e.month);
        points.add((
          label: DateFormat('MMM').format(date),
          name: DateFormat('MMMM yyyy').format(date),
          present: e.presentCount,
          total: e.totalCount,
        ));
      }
    }
    final last = points.lastIndexWhere((p) => p.total > 0);
    final index = selection != null && selection! < points.length
        ? selection!
        : last < 0
        ? 0
        : last;
    final selected = points.isEmpty ? null : points[index];
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 350);
    String percent(_Point p) => p.total == 0
        ? '—'
        : '${(p.present * 100 / p.total).toStringAsFixed(1)}%';
    return Material(
      color: t.cardTheme.color,
      borderRadius: BorderRadius.circular(22),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 8,
              children: [
                for (final mode in [false, true])
                  ChoiceChip(
                    showCheckmark: false,
                    label: Text(
                      mode ? 'Weekday' : 'Monthly',
                      style: const TextStyle(
                        fontFamily: 'PlusJakartaSans',
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    selected: weekly == mode,
                    onSelected: (_) => setState(() {
                      weekly = mode;
                      selection = null;
                    }),
                  ),
              ],
            ),
            if (selected == null || last < 0)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 18),
                child: Text('Mark a class to see your trends.'),
              )
            else ...[
              const SizedBox(height: 10),
              Text(
                '${selected.name}  ·  ${percent(selected)}',
                style: t.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              Text(
                selected.total == 0
                    ? 'No counted classes'
                    : '${selected.present} of ${selected.total} attended',
                style: t.textTheme.bodySmall,
              ),
              const SizedBox(height: 18),
              LayoutBuilder(
                builder: (context, box) {
                  final w = (box.maxWidth / points.length).clamp(44.0, 76.0);
                  return SingleChildScrollView(
                    key: ValueKey(weekly),
                    scrollDirection: Axis.horizontal,
                    reverse: !weekly,
                    child: Row(
                      children: [
                        for (int i = 0; i < points.length; i++)
                          Builder(
                            builder: (_) {
                              final p = points[i];
                              final ratio = p.total == 0
                                  ? 0.0
                                  : p.present / p.total;
                              final color = i == index
                                  ? c.primary
                                  : c.primary.withValues(alpha: .4);
                              return Semantics(
                                button: true,
                                selected: i == index,
                                label:
                                    '${p.name}, ${p.total == 0 ? 'No records' : percent(p)}',
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(9),
                                  onTap: () => setState(() => selection = i),
                                  child: SizedBox(
                                    width: w,
                                    child: Column(
                                      children: [
                                        SizedBox(
                                          height: 112,
                                          child: Stack(
                                            alignment: Alignment.bottomCenter,
                                            children: [
                                              Container(
                                                width: 19,
                                                decoration: BoxDecoration(
                                                  color:
                                                      c.surfaceContainerHighest,
                                                  borderRadius:
                                                      BorderRadius.circular(7),
                                                ),
                                              ),
                                              TweenAnimationBuilder<double>(
                                                tween: Tween(
                                                  begin: 0,
                                                  end: ratio,
                                                ),
                                                duration: duration,
                                                curve: Curves.easeOutCubic,
                                                builder: (_, v, child) =>
                                                    Container(
                                                      width: 19,
                                                      height: p.total == 0
                                                          ? 0
                                                          : 3 + 109 * v,
                                                      decoration: BoxDecoration(
                                                        color: color,
                                                        borderRadius:
                                                            BorderRadius.circular(
                                                              7,
                                                            ),
                                                      ),
                                                    ),
                                              ),
                                              Positioned(
                                                bottom:
                                                    widget.goal.clamp(0, 100) *
                                                    1.09,
                                                left: 0,
                                                right: 0,
                                                child: Container(
                                                  height: 1,
                                                  color: c.onSurfaceVariant
                                                      .withValues(alpha: .5),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        const SizedBox(height: 8),
                                        FittedBox(
                                          fit: BoxFit.scaleDown,
                                          child: Text(
                                            p.label,
                                            style: t.textTheme.labelMedium
                                                ?.copyWith(
                                                  color: i == index
                                                      ? c.primary
                                                      : c.onSurfaceVariant,
                                                ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
                      ],
                    ),
                  );
                },
              ),
              const SizedBox(height: 12),
              Text(
                'Line shows your ${NumberFormat('0.##').format(widget.goal)}% goal. Tap a bar for details.',
                style: t.textTheme.bodySmall?.copyWith(
                  color: c.onSurfaceVariant,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

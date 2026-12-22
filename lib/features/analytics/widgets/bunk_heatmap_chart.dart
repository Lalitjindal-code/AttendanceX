import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

class BunkHeatmapChart extends StatefulWidget {
  const BunkHeatmapChart({super.key, required this.heatmapData, this.today});
  final Map<DateTime, int> heatmapData;
  final DateTime? today;
  @override
  State<BunkHeatmapChart> createState() => _HeatmapState();
}

class _HeatmapState extends State<BunkHeatmapChart> {
  late DateTime month;
  DateTime? selected;
  @override
  void initState() {
    super.initState();
    final now = widget.today ?? DateTime.now();
    month = DateTime(now.year, now.month);
  }

  void move(int by) => setState(() {
        month = DateTime(month.year, month.month + by);
        selected = null;
      });
  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context), c = t.colorScheme;
    final count = DateTime(month.year, month.month + 1, 0).day;
    final offset = month.weekday - 1;
    final missed = widget.heatmapData.entries
        .where((e) => DateUtils.isSameMonth(e.key, month))
        .fold<int>(0, (n, e) => n + e.value);
    final detail =
        selected == null ? missed : widget.heatmapData[selected] ?? 0;
    return Material(
        color: t.cardTheme.color,
        borderRadius: BorderRadius.circular(22),
        child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(children: [
              Row(children: [
                IconButton(
                    tooltip: 'Previous month',
                    onPressed: () => move(-1),
                    icon: const Icon(Icons.chevron_left)),
                Expanded(
                    child: Text(DateFormat('MMMM yyyy').format(month),
                        textAlign: TextAlign.center,
                        style: t.textTheme.titleMedium)),
                IconButton(
                    tooltip: 'Next month',
                    onPressed: () => move(1),
                    icon: const Icon(Icons.chevron_right))
              ]),
              Row(children: [
                for (final d in 'MTWTFSS'.split(''))
                  Expanded(
                      child:
                          Center(child: Text(d, style: t.textTheme.labelSmall)))
              ]),
              for (int r = 0; r * 7 < count + offset; r++)
                Row(children: [
                  for (int col = 0; col < 7; col++)
                    Expanded(child: Builder(builder: (_) {
                      final n = r * 7 + col - offset + 1;
                      if (n < 1 || n > count) return const SizedBox.shrink();
                      final d = DateTime(month.year, month.month, n);
                      final value = widget.heatmapData[d] ?? 0;
                      return Padding(
                          padding: const EdgeInsets.all(2),
                          child: Semantics(
                              button: true,
                              selected: selected == d,
                              label:
                                  '${DateFormat.yMMMd().format(d)}, $value missed',
                              child: GestureDetector(
                                  onTap: () => setState(() =>
                                      selected = selected == d ? null : d),
                                  child: AnimatedContainer(
                                      duration: MediaQuery.disableAnimationsOf(
                                              context)
                                          ? Duration.zero
                                          : const Duration(milliseconds: 180),
                                      alignment: Alignment.center,
                                      height: 38,
                                      decoration: BoxDecoration(
                                          borderRadius:
                                              BorderRadius.circular(10),
                                          border: Border.all(
                                              color: d == selected
                                                  ? c.primary
                                                  : Colors.transparent,
                                              width: 2),
                                          color: value == 0
                                              ? c.surfaceContainer
                                              : value >= 3
                                                  ? c.error
                                                  : c.error.withValues(
                                                      alpha: value == 1
                                                          ? 0.15
                                                          : 0.32)),
                                      child: FittedBox(
                                          fit: BoxFit.scaleDown,
                                          child: Text('$n',
                                              style: t.textTheme.labelMedium
                                                  ?.copyWith(
                                                      color: value >= 3
                                                          ? c.onError
                                                          : c.onSurface)))))));
                    }))
                ]),
              const SizedBox(height: 10),
              Text(
                  '${selected == null ? 'This month' : DateFormat('d MMM').format(selected!)}  ·  $detail missed ${detail == 1 ? 'class' : 'classes'}',
                  style: t.textTheme.labelLarge),
              const SizedBox(height: 6),
              Text('Darker cells show more absences. Tap a date for its count.',
                  style: t.textTheme.bodySmall
                      ?.copyWith(color: c.onSurfaceVariant))
            ])));
  }
}

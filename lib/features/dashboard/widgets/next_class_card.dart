import 'dart:async';
import 'package:flutter/material.dart';
import '../../../core/enums/attendance_status.dart';
import 'attendance_swipe.dart';
import '../models/dashboard_state.dart';
import 'lecture_card.dart';
import 'timeline_connector.dart';

int? _minute(String time) {
  final parts = time.split(':');
  if (parts.length != 2) return null;
  final h = int.tryParse(parts.first), m = int.tryParse(parts.last);
  if (h == null || m == null || h < 0 || h > 23 || m < 0 || m > 59) return null;
  return h * 60 + m;
}

typedef ClassSlot = ({int index, String label, bool live});

/// Prefer a class in progress, then the nearest upcoming slot. Preserve
/// chronological order for all remaining unmarked classes.
ClassSlot featuredClass(List<LectureCardModel> classes, DateTime now) {
  final minute = now.hour * 60 + now.minute;
  int? next;
  int wait = 1441;
  for (var i = 0; i < classes.length; i++) {
    final s = classes[i].schedule;
    final start = _minute(s.startTime), end = _minute(s.endTime);
    if (start == null || end == null || end <= start) continue;
    if (start <= minute && minute < end) {
      return (
        index: i,
        label: 'Live now · ${end - minute} min left',
        live: true
      );
    }
    if (start > minute && start - minute < wait) {
      next = i;
      wait = start - minute;
    }
  }
  if (next == null) return (index: 0, label: 'Needs marking', live: false);
  final time = wait < 60
      ? '$wait min'
      : '${wait ~/ 60}h${wait % 60 == 0 ? "" : " ${wait % 60}m"}';
  return (index: next, label: 'Starts in $time', live: false);
}

class PendingClasses extends StatefulWidget {
  const PendingClasses(
      {super.key,
      this.now,
      required this.classes,
      required this.hasMarked,
      required this.onMore,
      required this.onMark});
  final DateTime? now;
  final List<LectureCardModel> classes;
  final bool hasMarked;
  final ValueChanged<LectureCardModel> onMore;
  final Future<void> Function(LectureCardModel, AttendanceStatus) onMark;
  @override
  State<PendingClasses> createState() => _PendingClassesState();
}

class _PendingClassesState extends State<PendingClasses>
    with WidgetsBindingObserver {
  Timer? _timer;
  bool _saving = false;
  bool _active = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _schedule();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _active = state == AppLifecycleState.resumed;
    if (_active) setState(() {});
    _schedule();
  }

  void _schedule() {
    _timer?.cancel();
    if (widget.now != null ||
        !_active ||
        !TickerMode.valuesOf(context).enabled) {
      return;
    }
    final now = DateTime.now();
    _timer = Timer(
        Duration(milliseconds: 60000 - now.second * 1000 - now.millisecond),
        () {
      if (mounted) {
        setState(() {});
        _schedule();
      }
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _mark(LectureCardModel item, AttendanceStatus status) async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await widget.onMark(item, status);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.classes.isEmpty) return const SizedBox.shrink();
    final slot = featuredClass(widget.classes, widget.now ?? DateTime.now());
    final item = widget.classes[slot.index];
    final s = item.schedule;
    final room = s.room?.trim() ?? '';
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    final remaining = widget.classes.where((l) => l != item).toList();
    final shape = BorderRadius.circular(20);
    final summary = item.summary;
    return Column(children: [
      Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: AttendanceSwipe(
            key: ValueKey('featured_${s.id}'),
            enabled: !_saving,
            onMark: (status) => _mark(item, status),
            child: Material(
                color: slot.live
                    ? Color.alphaBlend(c.primary.withValues(alpha: .055),
                        theme.cardTheme.color ?? c.surface)
                    : theme.cardTheme.color,
                shape: RoundedRectangleBorder(
                    borderRadius: shape,
                    side: BorderSide(
                        color: slot.live
                            ? c.primary.withValues(alpha: .45)
                            : c.outlineVariant)),
                child: InkWell(
                    borderRadius: shape,
                    onTap: _saving ? null : () => widget.onMore(item),
                    child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(children: [
                                Icon(
                                    slot.live
                                        ? Icons.sensors_rounded
                                        : Icons.schedule_rounded,
                                    size: 18,
                                    color: c.primary),
                                const SizedBox(width: 8),
                                Expanded(
                                    child: AnimatedSwitcher(
                                        duration: MediaQuery
                                                .disableAnimationsOf(context)
                                            ? Duration.zero
                                            : const Duration(milliseconds: 220),
                                        child: Align(
                                            alignment: Alignment.centerLeft,
                                            key: ValueKey(slot.label),
                                            child: Text(slot.label,
                                                style: theme
                                                    .textTheme.labelLarge
                                                    ?.copyWith(
                                                        color: c.primary))))),
                                IconButton(
                                    tooltip: 'More attendance options',
                                    onPressed: _saving
                                        ? null
                                        : () => widget.onMore(item),
                                    icon: const Icon(Icons.more_horiz_rounded)),
                              ]),
                              Text(item.subject.name,
                                  style: theme.textTheme.titleLarge),
                              const SizedBox(height: 6),
                              Text(
                                  [
                                    '${s.startTime} – ${s.endTime}',
                                    if (room.isNotEmpty) room,
                                    if (summary.effectiveTotal > 0)
                                      '${summary.attendancePercentage.toStringAsFixed(1)}% attended'
                                  ].join('  ·  '),
                                  style: theme.textTheme.bodyMedium
                                      ?.copyWith(color: c.onSurfaceVariant)),
                              const SizedBox(height: 16),
                              LayoutBuilder(builder: (context, box) {
                                final stacked = box.maxWidth < 265 ||
                                    MediaQuery.textScalerOf(context).scale(14) >
                                        17;
                                final width = stacked
                                    ? box.maxWidth
                                    : (box.maxWidth - 10) / 2;
                                return Wrap(
                                    spacing: 10,
                                    runSpacing: 8,
                                    children: [
                                      SizedBox(
                                          width: width,
                                          child: OutlinedButton(
                                              onPressed: _saving
                                                  ? null
                                                  : () => _mark(item,
                                                      AttendanceStatus.absent),
                                              style: OutlinedButton.styleFrom(
                                                  foregroundColor: c.error),
                                              child: const Text('Absent',
                                                  style: TextStyle(
                                                      fontFamily:
                                                          'PlusJakartaSans',
                                                      fontWeight:
                                                          FontWeight.w700)))),
                                      SizedBox(
                                          width: width,
                                          child: FilledButton(
                                              onPressed: _saving
                                                  ? null
                                                  : () => _mark(item,
                                                      AttendanceStatus.present),
                                              child: const Text('Present',
                                                  style: TextStyle(
                                                      fontFamily:
                                                          'PlusJakartaSans',
                                                      fontWeight:
                                                          FontWeight.w700)))),
                                    ]);
                              }),
                            ])))),
          )),
      for (var i = 0; i < remaining.length; i++)
        TimelineConnector(
            key: ValueKey(remaining[i].schedule.id),
            isLast: i == remaining.length - 1 && !widget.hasMarked,
            child: LectureCard(
                model: remaining[i],
                onMarkAttendance: (status) =>
                    widget.onMark(remaining[i], status))),
    ]);
  }
}

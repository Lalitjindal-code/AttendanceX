import 'package:intl/intl.dart';
import '../../../engines/attendance_engine.dart';
import 'package:flutter/material.dart';
import '../../../core/widgets/scene_card.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:table_calendar/table_calendar.dart';

import '../../../core/enums/attendance_status.dart';
import '../../../database/collections/attendance_collection.dart';
import '../../../database/collections/subject_collection.dart';
import '../../attendance/providers/attendance_providers.dart';
import '../../settings/providers/semester_provider.dart';
import '../models/calendar_state.dart';
import '../providers/calendar_provider.dart';

class CalendarWidget extends ConsumerStatefulWidget {
  final CalendarState state;

  const CalendarWidget({super.key, required this.state});

  @override
  ConsumerState<CalendarWidget> createState() => _CalendarWidgetState();
}

class _CalendarWidgetState extends ConsumerState<CalendarWidget> {
  CalendarFormat _calendarFormat = CalendarFormat.month;
  late DateTime _focusedDay;

  @override
  void initState() {
    super.initState();
    _focusedDay = widget.state.focusedDate;
  }

  @override
  void didUpdateWidget(CalendarWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.state.focusedDate != oldWidget.state.focusedDate) {
      // Only update if it was changed externally
      _focusedDay = widget.state.focusedDate;
    }
  }

  void _select(DateTime day) {
    setState(() => _focusedDay = day);
    ref.read(calendarSelectedDateProvider.notifier).setDate(day);
    ref.read(calendarFocusedDateProvider.notifier).setDate(day);
    ref.read(calendarVisibleMonthProvider.notifier).setMonth(day);
  }

  void _add(DateTime day) {
    final date = DateUtils.dateOnly(day);
    if (date.isAfter(DateUtils.dateOnly(DateTime.now()))) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Cannot mark attendance for future dates')));
      return;
    }
    final semester = ref.read(semesterStateProvider);
    if (semester == null ||
        !AttendanceEngine.isWithinSemester(date, semester)) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Select a date within the active semester.')));
      return;
    }
    _select(date);
    _showAddManualAttendanceDialog(context, ref, widget.state, date);
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final c = t.colorScheme;
    final state = widget.state;
    final date = state.selectedDate;
    final classes = state.selectedDayDetails.items.length;
    final tasks = state.selectedDayTasks.length;
    final reduced = MediaQuery.disableAnimationsOf(context);
    final present = t.brightness == Brightness.dark
        ? const Color(0xff52dfbe)
        : const Color(0xff00856f);
    final colors = {
      'Present': present,
      'Absent': c.error,
      'Other': Colors.orange.shade700,
      'Task': c.primary
    };
    final duration =
        reduced ? Duration.zero : const Duration(milliseconds: 240);
    return Padding(
        padding: const EdgeInsets.fromLTRB(14, 6, 14, 0),
        child: Column(children: [
          SceneCard(
              scene: CardScene.coast,
              padding: const EdgeInsets.fromLTRB(18, 16, 12, 16),
              decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(24),
                  gradient: const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [Color(0xff182957), Color(0xff494698)])),
              child: Row(children: [
                Expanded(
                    child: AnimatedSwitcher(
                        duration: duration,
                        transitionBuilder: (child, a) => FadeTransition(
                            opacity: a,
                            child: SlideTransition(
                                position: Tween(
                                        begin: const Offset(0, .08),
                                        end: Offset.zero)
                                    .animate(a),
                                child: child)),
                        child: Column(
                            key: ValueKey(date),
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(
                                  DateFormat('EEEE').format(date).toUpperCase(),
                                  style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: 1.6,
                                      color: Color(0xff7bf3d4))),
                              Text(DateFormat('d MMMM yyyy').format(date),
                                  style: t.textTheme.headlineSmall?.copyWith(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w800)),
                              const SizedBox(height: 6),
                              Text(
                                  '$classes ${classes == 1 ? 'class' : 'classes'}   ·   $tasks ${tasks == 1 ? 'task' : 'tasks'}',
                                  style: const TextStyle(
                                      color: Color(0xffe0e7ff),
                                      fontWeight: FontWeight.w600))
                            ]))),
                if (!date.isAfter(DateUtils.dateOnly(DateTime.now())))
                  IconButton.filled(
                      style: IconButton.styleFrom(
                          backgroundColor: const Color(0xff79f2d6),
                          foregroundColor: const Color(0xff142650),
                          minimumSize: const Size.square(48)),
                      tooltip: 'Add manual attendance',
                      onPressed: () => _add(date),
                      icon: const Icon(Icons.add_rounded))
              ])),
          const SizedBox(height: 12),
          Material(
              color: c.surface,
              borderRadius: BorderRadius.circular(24),
              clipBehavior: Clip.antiAlias,
              child: Column(children: [
                Padding(
                    padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
                    child: Row(children: [
                      Expanded(
                          child: TextButton(
                              onPressed: () => _select(DateTime.now()),
                              child: const Text('Today',
                                  style: TextStyle(fontFamily: 'Inter')))),
                      Flexible(
                          flex: 2,
                          child: DropdownButtonHideUnderline(
                              child: DropdownButton<CalendarFormat>(
                                  isExpanded: true,
                                  alignment: Alignment.centerRight,
                                  value: _calendarFormat,
                                  items: [
                                    for (final e in const {
                                      CalendarFormat.month: 'Month',
                                      CalendarFormat.twoWeeks: '2 Weeks',
                                      CalendarFormat.week: 'Week'
                                    }.entries)
                                      DropdownMenuItem(
                                          value: e.key,
                                          alignment: Alignment.centerRight,
                                          child: Text(e.value,
                                              overflow: TextOverflow.ellipsis,
                                              style: t.textTheme.labelLarge))
                                  ],
                                  onChanged: (v) {
                                    if (v != null) {
                                      setState(() => _calendarFormat = v);
                                    }
                                  })))
                    ])),
                TableCalendar<Object>(
                  firstDay: DateTime.utc(1900),
                  lastDay: DateTime.utc(2200, 12, 31),
                  focusedDay: _focusedDay,
                  startingDayOfWeek: StartingDayOfWeek.monday,
                  availableGestures: AvailableGestures.horizontalSwipe,
                  calendarFormat: _calendarFormat,
                  rowHeight: 48,
                  daysOfWeekHeight: 28,
                  pageAnimationEnabled: !reduced,
                  formatAnimationDuration: duration,
                  headerStyle: HeaderStyle(
                      headerPadding: EdgeInsets.zero,
                      formatButtonVisible: false,
                      titleCentered: true,
                      titleTextStyle: t.textTheme.titleMedium!
                          .copyWith(fontWeight: FontWeight.w800),
                      leftChevronIcon:
                          Icon(Icons.chevron_left_rounded, color: c.onSurface),
                      rightChevronIcon: Icon(Icons.chevron_right_rounded,
                          color: c.onSurface)),
                  onHeaderTapped: (day) async {
                    final picked = await showDatePicker(
                        context: context,
                        initialDate: day,
                        firstDate: DateTime(1900),
                        lastDate: DateTime(2200, 12, 31));
                    if (mounted && picked != null) {
                      _select(picked);
                    }
                  },
                  selectedDayPredicate: (d) => isSameDay(date, d),
                  onDaySelected: (d, _) => _select(d),
                  onDayLongPressed: (d, _) => _add(d),
                  onPageChanged: (d) {
                    if (!isSameDay(d, _focusedDay)) {
                      _select(d);
                    }
                  },
                  calendarStyle: CalendarStyle(
                      cellMargin: const EdgeInsets.fromLTRB(2, 1, 2, 9),
                      selectedDecoration: BoxDecoration(
                          color: c.primary,
                          borderRadius: BorderRadius.circular(13)),
                      selectedTextStyle: TextStyle(
                          color: c.onPrimary, fontWeight: FontWeight.bold),
                      todayDecoration: BoxDecoration(
                          border: Border.all(color: c.primary),
                          borderRadius: BorderRadius.circular(13)),
                      todayTextStyle: TextStyle(
                          color: c.primary, fontWeight: FontWeight.bold),
                      weekendTextStyle: TextStyle(color: c.onSurfaceVariant),
                      outsideTextStyle: TextStyle(color: c.outline)),
                  eventLoader: (d) {
                    final key = DateUtils.dateOnly(d);
                    return <String>{
                      for (final status in state.attendanceMarkers[key] ??
                          const <AttendanceStatus>[])
                        switch (status) {
                          AttendanceStatus.present => 'Present',
                          AttendanceStatus.absent => 'Absent',
                          _ => 'Other'
                        },
                      if (state.taskMarkers[key]?.isNotEmpty == true) 'Task'
                    }.toList();
                  },
                  calendarBuilders: CalendarBuilders<Object>(
                      markerBuilder: (context, d, events) => events.isEmpty
                          ? const SizedBox.shrink()
                          : Positioned(
                              bottom: 2,
                              child: Semantics(
                                  label: events.join(', '),
                                  child: Row(children: [
                                    for (final e in events) _dot(colors[e]!)
                                  ])))),
                ),
                Padding(
                    padding: const EdgeInsets.fromLTRB(8, 12, 8, 16),
                    child: Wrap(
                        spacing: 10,
                        runSpacing: 5,
                        alignment: WrapAlignment.center,
                        children: [
                          for (final e in colors.entries)
                            Row(mainAxisSize: MainAxisSize.min, children: [
                              _dot(e.value),
                              const SizedBox(width: 3),
                              Text(e.key, style: t.textTheme.labelSmall)
                            ])
                        ]))
              ]))
        ]));
  }

  Widget _dot(Color color) => Container(
      width: 5,
      height: 5,
      margin: const EdgeInsets.symmetric(horizontal: 1),
      decoration: BoxDecoration(shape: BoxShape.circle, color: color));
}

void _showAddManualAttendanceDialog(
    BuildContext context, WidgetRef ref, CalendarState state, DateTime date) {
  if (state.allSubjects.isEmpty) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
          content: Text('No subjects available. Please add a subject first.')),
    );
    return;
  }

  final originalSemester = ref.read(semesterStateProvider)?.id;
  bool saving = false;
  String? error;
  Subject? selectedSubject =
      state.allSubjects.length == 1 ? state.allSubjects.single : null;
  AttendanceStatus? selectedStatus;

  showDialog(
    context: context,
    builder: (context) {
      return StatefulBuilder(
        builder: (context, setState) {
          return AlertDialog(
            scrollable: true,
            backgroundColor: Theme.of(context).colorScheme.surfaceContainerHigh,
            title: Text('Add Manual Attendance',
                style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurface,
                    fontWeight: FontWeight.bold)),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (error != null)
                  Text(error!,
                      style: TextStyle(
                          color: Theme.of(context).colorScheme.error)),
                DropdownButtonFormField<Subject>(
                  isExpanded: true,
                  key: const Key('subject_dropdown'),
                  decoration: const InputDecoration(labelText: 'Subject'),
                  dropdownColor:
                      Theme.of(context).colorScheme.surfaceContainerHigh,
                  initialValue: selectedSubject,
                  items: state.allSubjects.map((s) {
                    return DropdownMenuItem(
                      value: s,
                      child: Text(s.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              color: Theme.of(context).colorScheme.onSurface)),
                    );
                  }).toList(),
                  onChanged: (val) => setState(() => selectedSubject = val),
                ),
                const SizedBox(height: 16),
                DropdownButtonFormField<AttendanceStatus>(
                  isExpanded: true,
                  key: const Key('status_dropdown'),
                  decoration: const InputDecoration(labelText: 'Status'),
                  dropdownColor:
                      Theme.of(context).colorScheme.surfaceContainerHigh,
                  initialValue: selectedStatus,
                  items: AttendanceStatus.values.map((status) {
                    return DropdownMenuItem(
                      value: status,
                      child: Text(status.name.toUpperCase(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              color: Theme.of(context).colorScheme.onSurface)),
                    );
                  }).toList(),
                  onChanged: (val) => setState(() => selectedStatus = val),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text('Cancel',
                    style: TextStyle(
                        color: Theme.of(context)
                            .colorScheme
                            .onSurface
                            .withValues(alpha: 0.7))),
              ),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: Theme.of(context).colorScheme.primary,
                  foregroundColor: Theme.of(context).colorScheme.onPrimary,
                ),
                onPressed: !saving &&
                        selectedSubject != null &&
                        selectedStatus != null
                    ? () async {
                        final semester = ref.read(semesterStateProvider);
                        if (semester == null ||
                            semester.id != originalSemester ||
                            !AttendanceEngine.isWithinSemester(
                                date, semester)) {
                          Navigator.pop(context);
                          return;
                        }

                        final att = Attendance()
                          ..semesterId = semester.id
                          ..subjectId = selectedSubject!.id
                          ..scheduleId = null
                          ..date = DateTime(date.year, date.month, date.day)
                          ..status = selectedStatus!;

                        final repo = ref.read(attendanceRepositoryProvider);
                        setState(() => saving = true);
                        try {
                          await repo.upsertAttendance(att);
                          if (context.mounted) {
                            Navigator.pop(context);
                          }
                        } catch (_) {
                          if (context.mounted) {
                            setState(() {
                              saving = false;
                              error = 'Could not save attendance. Try again.';
                            });
                          }
                        }
                      }
                    : null,
                child: const Text('Save'),
              ),
            ],
          );
        },
      );
    },
  );
}

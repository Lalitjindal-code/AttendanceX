import 'package:flutter/material.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_durations.dart';
import '../../../core/constants/app_radius.dart';
import '../../../core/widgets/app_dialog.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:table_calendar/table_calendar.dart';

import '../../../core/enums/attendance_status.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/widgets/scene_card.dart';
import '../../../database/collections/attendance_collection.dart';
import '../../../database/collections/subject_collection.dart';
import '../../../database/repositories/attendance_repository.dart';
import '../../../engines/attendance_engine.dart';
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
  // table_calendar identifies days by UTC-normalized dates internally;
  // selection is converted back to a local calendar day in _select, and
  // attendance identity is the local yyyy-MM-dd dateKey. UTC here never
  // reaches storage.
  static final DateTime _firstDay = DateTime.utc(1900, 1, 1);
  static final DateTime _lastDay = DateTime.utc(2200, 12, 31);
  static final DateFormat _weekdayFormat = DateFormat('EEEE');
  static final DateFormat _heroDateFormat = DateFormat('d MMMM yyyy');
  static final DateFormat _monthYearFormat = DateFormat('MMMM yyyy');

  CalendarFormat _calendarFormat = CalendarFormat.month;
  late DateTime _focusedDay;
  late Map<DateTime, List<String>> _markerCache;

  @override
  void initState() {
    super.initState();
    _focusedDay = _clampDay(widget.state.focusedDate);
    _markerCache = _buildMarkerCache(widget.state);
  }

  @override
  void didUpdateWidget(CalendarWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!isSameDay(widget.state.focusedDate, oldWidget.state.focusedDate) &&
        !isSameDay(widget.state.focusedDate, _focusedDay)) {
      _focusedDay = _clampDay(widget.state.focusedDate);
    }
    if (!identical(
          widget.state.attendanceMarkers,
          oldWidget.state.attendanceMarkers,
        ) ||
        !identical(widget.state.taskMarkers, oldWidget.state.taskMarkers)) {
      _markerCache = _buildMarkerCache(widget.state);
    }
  }

  static DateTime _localDateOnly(DateTime d) =>
      DateTime(d.year, d.month, d.day);

  static DateTime _clampDay(DateTime day) {
    final normalized = DateTime.utc(day.year, day.month, day.day);
    if (normalized.isBefore(_firstDay)) return _firstDay;
    if (normalized.isAfter(_lastDay)) return _lastDay;
    return normalized;
  }

  static Map<DateTime, List<String>> _buildMarkerCache(CalendarState state) {
    final cache = <DateTime, List<String>>{};
    final keys = <DateTime>{
      ...state.attendanceMarkers.keys,
      ...state.taskMarkers.keys,
    };
    for (final rawKey in keys) {
      final key = _localDateOnly(rawKey);
      final tags = <String>{};
      final statuses = state.attendanceMarkers[rawKey];
      if (statuses != null) {
        for (final status in statuses) {
          switch (status) {
            case AttendanceStatus.present:
              tags.add('Present');
            case AttendanceStatus.absent:
              tags.add('Absent');
            default:
              tags.add('Other');
          }
        }
      }
      if (state.taskMarkers[rawKey]?.isNotEmpty == true) {
        tags.add('Task');
      }
      if (tags.isNotEmpty) {
        cache[key] = tags.toList(growable: false);
      }
    }
    return cache;
  }

  void _select(DateTime day) {
    final normalized = _localDateOnly(day);
    final clamped = _clampDay(normalized);
    if (!isSameDay(_focusedDay, clamped)) {
      setState(() => _focusedDay = clamped);
    }
    ref.read(calendarSelectedDateProvider.notifier).setDate(normalized);
    ref.read(calendarFocusedDateProvider.notifier).setDate(normalized);
    ref.read(calendarVisibleMonthProvider.notifier).setMonth(normalized);
  }

  void _onMonthChanged(DateTime pageFocusedDay) {
    final clamped = _clampDay(pageFocusedDay);
    if (_focusedDay.year == clamped.year &&
        _focusedDay.month == clamped.month) {
      return;
    }
    // Keep the selected day-of-month when possible, clamped to the new month.
    final preferredDay = widget.state.selectedDate.day;
    final maxDay = DateTime(clamped.year, clamped.month + 1, 0).day;
    final targetDay = preferredDay > maxDay ? maxDay : preferredDay;
    final syncedSelected = DateTime(clamped.year, clamped.month, targetDay);
    final syncedFocused = _clampDay(syncedSelected);

    if (!isSameDay(_focusedDay, syncedFocused)) {
      setState(() => _focusedDay = syncedFocused);
    }
    // Defer provider writes so they never fight TableCalendar's page transition.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (!isSameDay(widget.state.selectedDate, syncedSelected)) {
        ref.read(calendarSelectedDateProvider.notifier).setDate(syncedSelected);
      }
      if (!isSameDay(widget.state.focusedDate, syncedSelected)) {
        ref.read(calendarFocusedDateProvider.notifier).setDate(syncedSelected);
      }
      ref.read(calendarVisibleMonthProvider.notifier).setMonth(syncedSelected);
    });
  }

  void _add(DateTime day) {
    final date = _localDateOnly(day);
    if (date.isAfter(_localDateOnly(DateTime.now()))) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Cannot mark attendance for future dates'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }
    final semester = ref.read(semesterStateProvider);
    if (semester == null ||
        !AttendanceEngine.isWithinSemester(date, semester)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Select a date within the active semester.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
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
        ? AppColors.presentDark
        : AppColors.present;
    final other = t.brightness == Brightness.dark
        ? AppColors.medicalDark
        : AppColors.medical;
    final colors = {
      'Present': present,
      'Absent': c.error,
      'Other': other,
      'Task': c.primary,
    };
    final duration = reduced ? Duration.zero : AppDurations.normal;

    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 6, 14, 0),
      child: Column(
        children: [
          SceneCard(
            scene: CardScene.coast,
            padding: const EdgeInsets.fromLTRB(18, 16, 12, 16),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(24),
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  AppColors.heroGradientStart,
                  AppColors.heroGradientEnd,
                ],
              ),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        _weekdayFormat.format(date).toUpperCase(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1.6,
                          color: Color(0xffd8e4ff),
                        ),
                      ),
                      Text(
                        _heroDateFormat.format(date),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: t.textTheme.headlineSmall?.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.w800,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        '$classes ${classes == 1 ? 'class' : 'classes'}   ·   $tasks ${tasks == 1 ? 'task' : 'tasks'}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Color(0xffe0e7ff),
                          fontWeight: FontWeight.w600,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                ),
                if (!date.isAfter(_localDateOnly(DateTime.now())))
                  IconButton.filled(
                    style: IconButton.styleFrom(
                      backgroundColor: c.primary,
                      foregroundColor: c.onPrimary,
                      minimumSize: const Size.square(48),
                    ),
                    tooltip: 'Add manual attendance',
                    onPressed: () => _add(date),
                    icon: const Icon(Icons.add_rounded),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Material(
            color: c.surface,
            borderRadius: BorderRadius.circular(24),
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
                  child: Row(
                    children: [
                      Expanded(
                        child: TextButton(
                          onPressed: () => _select(DateTime.now()),
                          child: const Text('Today'),
                        ),
                      ),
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
                                CalendarFormat.week: 'Week',
                              }.entries)
                                DropdownMenuItem(
                                  value: e.key,
                                  alignment: Alignment.centerRight,
                                  child: Text(
                                    e.value,
                                    overflow: TextOverflow.ellipsis,
                                    style: t.textTheme.labelLarge,
                                  ),
                                ),
                            ],
                            onChanged: (v) {
                              if (v != null && v != _calendarFormat) {
                                setState(() => _calendarFormat = v);
                              }
                            },
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                RepaintBoundary(
                  child: TableCalendar<Object>(
                    firstDay: _firstDay,
                    lastDay: _lastDay,
                    focusedDay: _focusedDay,
                    startingDayOfWeek: StartingDayOfWeek.monday,
                    availableGestures: AvailableGestures.horizontalSwipe,
                    calendarFormat: _calendarFormat,
                    sixWeekMonthsEnforced: true,
                    rowHeight: 48,
                    daysOfWeekHeight: 28,
                    pageAnimationEnabled: !reduced,
                    pageAnimationDuration: reduced
                        ? Duration.zero
                        : AppDurations.medium,
                    pageAnimationCurve: Curves.easeOutCubic,
                    formatAnimationDuration: duration,
                    headerStyle: HeaderStyle(
                      headerPadding: const EdgeInsets.symmetric(vertical: 4),
                      formatButtonVisible: false,
                      titleCentered: true,
                      titleTextFormatter: (d, _) => _monthYearFormat.format(d),
                      titleTextStyle: t.textTheme.titleMedium!.copyWith(
                        fontWeight: FontWeight.w800,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                      leftChevronIcon: Icon(
                        Icons.chevron_left_rounded,
                        color: c.onSurface,
                      ),
                      rightChevronIcon: Icon(
                        Icons.chevron_right_rounded,
                        color: c.onSurface,
                      ),
                    ),
                    onHeaderTapped: (day) async {
                      final safeInitial = _localDateOnly(day);
                      final firstLocal = DateTime(1900, 1, 1);
                      final lastLocal = DateTime(2200, 12, 31);
                      final clampedInitial = safeInitial.isBefore(firstLocal)
                          ? firstLocal
                          : (safeInitial.isAfter(lastLocal)
                                ? lastLocal
                                : safeInitial);
                      final picked = await showDatePicker(
                        context: context,
                        initialDate: clampedInitial,
                        firstDate: firstLocal,
                        lastDate: lastLocal,
                      );
                      if (mounted && picked != null) {
                        _select(picked);
                      }
                    },
                    selectedDayPredicate: (d) => isSameDay(date, d),
                    onDaySelected: (selectedDay, focusedDay) {
                      _select(selectedDay);
                    },
                    onDayLongPressed: (d, _) => _add(d),
                    onPageChanged: _onMonthChanged,
                    calendarStyle: CalendarStyle(
                      cellMargin: const EdgeInsets.fromLTRB(2, 1, 2, 9),
                      defaultDecoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(AppRadius.md),
                      ),
                      weekendDecoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(AppRadius.md),
                      ),
                      outsideDecoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(AppRadius.md),
                      ),
                      disabledDecoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(AppRadius.md),
                      ),
                      defaultTextStyle: TextStyle(
                        color: c.onSurface,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                      selectedDecoration: BoxDecoration(
                        color: c.primary,
                        borderRadius: BorderRadius.circular(AppRadius.md),
                      ),
                      selectedTextStyle: TextStyle(
                        color: c.onPrimary,
                        fontWeight: FontWeight.bold,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                      todayDecoration: BoxDecoration(
                        border: Border.all(color: c.primary),
                        borderRadius: BorderRadius.circular(AppRadius.md),
                      ),
                      todayTextStyle: TextStyle(
                        color: c.primary,
                        fontWeight: FontWeight.bold,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                      weekendTextStyle: TextStyle(
                        color: c.onSurfaceVariant,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                      outsideTextStyle: TextStyle(
                        color: c.outline,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    eventLoader: (d) =>
                        _markerCache[_localDateOnly(d)] ?? const <String>[],
                    calendarBuilders: CalendarBuilders<Object>(
                      markerBuilder: (context, d, events) => events.isEmpty
                          ? const SizedBox.shrink()
                          : Positioned(
                              bottom: 2,
                              child: Semantics(
                                label: events.join(', '),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    for (final e in events)
                                      _dot(colors[e] ?? c.primary),
                                  ],
                                ),
                              ),
                            ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 10, 8, 14),
                  child: Wrap(
                    spacing: 12,
                    runSpacing: 6,
                    alignment: WrapAlignment.center,
                    children: [
                      for (final e in colors.entries)
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            _dot(e.value),
                            const SizedBox(width: 4),
                            Text(e.key, style: t.textTheme.labelSmall),
                          ],
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _dot(Color color) => Container(
    width: 5,
    height: 5,
    margin: const EdgeInsets.symmetric(horizontal: 1),
    decoration: BoxDecoration(shape: BoxShape.circle, color: color),
  );
}

void _showAddManualAttendanceDialog(
  BuildContext context,
  WidgetRef ref,
  CalendarState state,
  DateTime date,
) {
  if (state.allSubjects.isEmpty) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('No subjects available. Please add a subject first.'),
        behavior: SnackBarBehavior.floating,
      ),
    );
    return;
  }

  final originalSemester = ref.read(semesterStateProvider)?.id;
  final repo = ref.read(attendanceRepositoryProvider);

  final scheduledSubjectIds = state.allSchedules
      .where((s) => s.dayOfWeek == date.weekday)
      .map((s) => s.subjectId)
      .toSet();
  final scheduledSubjects = state.allSubjects
      .where((s) => scheduledSubjectIds.contains(s.id))
      .toList();
  final extraSubjects = state.allSubjects
      .where((s) => !scheduledSubjectIds.contains(s.id))
      .toList();

  bool isExtraClass = scheduledSubjects.isEmpty && extraSubjects.isNotEmpty;
  bool saving = false;
  String? error;

  List<Subject> activeSubjects() =>
      isExtraClass ? extraSubjects : scheduledSubjects;

  Subject? selectedSubject = activeSubjects().isNotEmpty
      ? activeSubjects().first
      : null;
  AttendanceStatus? selectedStatus;

  // A subject may legitimately meet twice in a day; an existing record
  // no longer blocks saving. The new record gets its own manual slot
  // identity in the repository. This only drives the info banner.
  int existingCount(Subject? subject) {
    if (subject == null) return 0;
    return state.allAttendances.where((a) {
      if (a.subjectId != subject.id) return false;
      if (!AttendanceRepository.isSameCalendarDay(a.date, date)) return false;
      if (a.scheduleId != null && a.status == AttendanceStatus.pending) {
        return false;
      }
      return true;
    }).length;
  }

  showDialog(
    context: context,
    builder: (dialogContext) {
      return StatefulBuilder(
        builder: (dialogContext, setState) {
          final colorScheme = Theme.of(dialogContext).colorScheme;
          final subjects = activeSubjects();
          final existing = existingCount(selectedSubject);

          return AlertDialog(
            scrollable: true,
            backgroundColor: colorScheme.surfaceContainerHigh,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
            ),
            title: Text(
              isExtraClass ? 'Add Extra Class' : 'Add Manual Attendance',
              style: TextStyle(
                color: colorScheme.onSurface,
                fontWeight: FontWeight.bold,
              ),
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (scheduledSubjects.isNotEmpty &&
                    extraSubjects.isNotEmpty) ...[
                  SegmentedButton<bool>(
                    segments: const [
                      ButtonSegment<bool>(
                        value: false,
                        label: Text('Scheduled'),
                      ),
                      ButtonSegment<bool>(
                        value: true,
                        label: Text('Extra Class'),
                      ),
                    ],
                    selected: {isExtraClass},
                    onSelectionChanged: (selection) {
                      setState(() {
                        isExtraClass = selection.first;
                        final nextList = activeSubjects();
                        selectedSubject = nextList.isNotEmpty
                            ? nextList.first
                            : null;
                        error = null;
                      });
                    },
                  ),
                  const SizedBox(height: 16),
                ],
                if (existing > 0)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: colorScheme.secondaryContainer,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        '${selectedSubject!.name} already has $existing '
                        '${existing == 1 ? 'class' : 'classes'} recorded on '
                        'this date. Saving adds another class for this day.',
                        style: TextStyle(
                          color: colorScheme.onSecondaryContainer,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                if (error != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Text(
                      error!,
                      style: TextStyle(color: colorScheme.error),
                    ),
                  ),
                DropdownButtonFormField<Subject>(
                  isExpanded: true,
                  key: const Key('subject_dropdown'),
                  decoration: const InputDecoration(labelText: 'Subject'),
                  dropdownColor: colorScheme.surfaceContainerHigh,
                  initialValue: selectedSubject,
                  items: subjects.map((s) {
                    return DropdownMenuItem(
                      value: s,
                      child: Text(
                        s.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: colorScheme.onSurface),
                      ),
                    );
                  }).toList(),
                  onChanged: (val) => setState(() {
                    selectedSubject = val;
                    error = null;
                  }),
                ),
                const SizedBox(height: 16),
                DropdownButtonFormField<AttendanceStatus>(
                  isExpanded: true,
                  key: const Key('status_dropdown'),
                  decoration: const InputDecoration(labelText: 'Status'),
                  dropdownColor: colorScheme.surfaceContainerHigh,
                  initialValue: selectedStatus,
                  items: AttendanceStatus.values.map((status) {
                    return DropdownMenuItem(
                      value: status,
                      child: Text(
                        status.name.toUpperCase(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: colorScheme.onSurface),
                      ),
                    );
                  }).toList(),
                  onChanged: (val) => setState(() => selectedStatus = val),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: saving ? null : () => Navigator.pop(dialogContext),
                child: Text(
                  'Cancel',
                  style: TextStyle(
                    color: colorScheme.onSurface.withValues(alpha: 0.7),
                  ),
                ),
              ),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: colorScheme.primary,
                  foregroundColor: colorScheme.onPrimary,
                ),
                onPressed:
                    !saving && selectedSubject != null && selectedStatus != null
                    ? () async {
                        if (isExtraClass) {
                          final confirmed = await showDialog<bool>(
                            context: dialogContext,
                            builder: (confirmCtx) {
                              return AlertDialog(
                                title: appDialogTitle(
                                  confirmCtx,
                                  icon: Icons.event_available_rounded,
                                  title: 'Add Extra Class?',
                                ),
                                content: Text(
                                  '${selectedSubject!.name} is not part of your regular timetable on this day. Add it as an extra class?',
                                ),
                                actions: [
                                  TextButton(
                                    onPressed: () =>
                                        Navigator.pop(confirmCtx, false),
                                    child: const Text('Cancel'),
                                  ),
                                  FilledButton(
                                    onPressed: () =>
                                        Navigator.pop(confirmCtx, true),
                                    child: const Text('Add Extra Class'),
                                  ),
                                ],
                              );
                            },
                          );
                          if (confirmed != true || !dialogContext.mounted) {
                            return;
                          }
                        }

                        final semester = ref.read(semesterStateProvider);
                        if (semester == null ||
                            semester.id != originalSemester ||
                            !AttendanceEngine.isWithinSemester(
                              date,
                              semester,
                            )) {
                          if (dialogContext.mounted) {
                            Navigator.pop(dialogContext);
                          }
                          return;
                        }

                        final att = Attendance()
                          ..semesterId = semester.id
                          ..subjectId = selectedSubject!.id
                          ..scheduleId = null
                          ..date = DateTime(date.year, date.month, date.day)
                          ..status = selectedStatus!;

                        setState(() {
                          saving = true;
                          error = null;
                        });
                        try {
                          await repo.addManualAttendance(
                            att,
                            isExtraClass: isExtraClass,
                          );
                          if (dialogContext.mounted) {
                            Navigator.pop(dialogContext);
                          }
                        } on DuplicateException catch (e) {
                          if (dialogContext.mounted) {
                            setState(() {
                              saving = false;
                              error = e.message;
                            });
                          }
                        } catch (_) {
                          if (dialogContext.mounted) {
                            setState(() {
                              saving = false;
                              error = 'Could not save attendance. Try again.';
                            });
                          }
                        }
                      }
                    : null,
                child: saving
                    ? const SizedBox.square(
                        dimension: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Text(isExtraClass ? 'Continue' : 'Save'),
              ),
            ],
          );
        },
      );
    },
  );
}

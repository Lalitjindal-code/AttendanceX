import 'dart:async';
import '../../../engines/attendance_engine.dart';
import '../../../core/enums/task_status.dart';
import 'package:attendify/database/collections/attendance_collection.dart'
    show Attendance;
import 'package:attendify/database/collections/schedule_collection.dart';
import 'package:attendify/database/collections/subject_collection.dart';
import 'package:attendify/features/attendance/providers/attendance_providers.dart';
import 'package:attendify/features/schedule/providers/schedule_providers.dart';
import 'package:attendify/features/subjects/providers/subject_providers.dart';
import 'package:attendify/features/planner/providers/planner_provider.dart';
import 'package:attendify/features/calendar/engines/calendar_engine.dart';
import 'package:attendify/features/calendar/models/calendar_state.dart';
import 'package:attendify/core/enums/attendance_status.dart';
import 'package:attendify/features/calendar/models/daily_attendance_details.dart';
import 'package:attendify/database/collections/academic_task_collection.dart';
import 'package:attendify/features/settings/providers/semester_provider.dart';
import 'dart:collection';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:rxdart/rxdart.dart' hide Subject;

part 'calendar_provider.g.dart';

DateTime _today() {
  final now = DateTime.now();
  return DateTime(now.year, now.month, now.day);
}

/// Schedules [onRollover] just after the next local midnight and returns
/// the timer so the caller can cancel it on dispose. Without this, an
/// app left open overnight keeps showing yesterday as "today".
/// The date to show after midnight: advance only when the user was
/// following "today", never yank a deliberately browsed date forward.
DateTime rolloverDate(DateTime current, bool followingToday, DateTime today) =>
    followingToday ? today : current;

Timer _midnightTimer(void Function() onRollover) {
  final now = DateTime.now();
  final midnight = DateTime(now.year, now.month, now.day + 1);
  return Timer(
    midnight.difference(now) + const Duration(milliseconds: 50),
    onRollover,
  );
}

@riverpod
class CalendarSelectedDate extends _$CalendarSelectedDate {
  bool _followingToday = true;
  Timer? _timer;

  @override
  DateTime build() {
    _timer?.cancel();
    _timer = _midnightTimer(_rollover);
    ref.onDispose(() => _timer?.cancel());
    return _today();
  }

  void _rollover() {
    // Only advance when the user was viewing "today"; a date the user
    // deliberately browsed to must not jump at midnight.
    state = rolloverDate(state, _followingToday, _today());
    _timer = _midnightTimer(_rollover);
  }

  void setDate(DateTime date) {
    final normalized = DateTime(date.year, date.month, date.day);
    _followingToday = normalized == _today();
    state = normalized;
  }
}

@riverpod
class CalendarFocusedDate extends _$CalendarFocusedDate {
  bool _followingToday = true;
  Timer? _timer;

  @override
  DateTime build() {
    _timer?.cancel();
    _timer = _midnightTimer(_rollover);
    ref.onDispose(() => _timer?.cancel());
    return _today();
  }

  void _rollover() {
    state = rolloverDate(state, _followingToday, _today());
    _timer = _midnightTimer(_rollover);
  }

  void setDate(DateTime date) {
    final normalized = DateTime(date.year, date.month, date.day);
    _followingToday = normalized == _today();
    state = normalized;
  }
}

@riverpod
class CalendarVisibleMonth extends _$CalendarVisibleMonth {
  bool _followingCurrentMonth = true;
  Timer? _timer;

  @override
  DateTime build() {
    _timer?.cancel();
    _timer = _midnightTimer(_rollover);
    ref.onDispose(() => _timer?.cancel());
    final now = DateTime.now();
    return DateTime(now.year, now.month, 1);
  }

  void _rollover() {
    if (_followingCurrentMonth) {
      final now = DateTime.now();
      state = DateTime(now.year, now.month, 1);
    }
    _timer = _midnightTimer(_rollover);
  }

  void setMonth(DateTime date) {
    final now = DateTime.now();
    _followingCurrentMonth = date.year == now.year && date.month == now.month;
    state = DateTime(date.year, date.month, 1);
  }
}

@riverpod
class CalendarNotifier extends _$CalendarNotifier {
  @override
  Stream<CalendarState> build() {
    final subjectRepo = ref.watch(subjectRepositoryProvider);
    final scheduleRepo = ref.watch(scheduleRepositoryProvider);
    final attendanceRepo = ref.watch(attendanceRepositoryProvider);
    final plannerRepo = ref.watch(plannerRepositoryProvider);

    // Keep one set of repository subscriptions as the user browses dates.
    final selectedDate = ref.read(calendarSelectedDateProvider);
    final focusedDate = ref.read(calendarFocusedDateProvider);
    final dates = BehaviorSubject.seeded((selectedDate, focusedDate));
    ref.listen(calendarSelectedDateProvider, (_, d) {
      final current = dates.value;
      if (current.$1 != d) {
        dates.add((d, current.$2));
      }
    });
    ref.listen(calendarFocusedDateProvider, (_, d) {
      final current = dates.value;
      if (current.$2 != d) {
        dates.add((current.$1, d));
      }
    });
    ref.onDispose(dates.close);
    final semester = ref.watch(semesterStateProvider);
    if (semester == null) {
      return dates.map(
        (pair) => CalendarState(
          selectedDate: pair.$1,
          focusedDate: pair.$2,
          attendanceMarkers:
              UnmodifiableMapView<DateTime, List<AttendanceStatus>>({}),
          taskMarkers: UnmodifiableMapView<DateTime, List<AcademicTask>>({}),
          selectedDayDetails: DailyAttendanceDetails(date: pair.$1),
          selectedDayTasks: [],
          allSubjects: [],
          isLoading: false,
        ),
      );
    }

    final data = Rx.combineLatest4(
      subjectRepo.watchAll(semester.id),
      scheduleRepo.watchAll(semester.id),
      attendanceRepo.watchAll(semester.id),
      plannerRepo.watchAllTasks(semester.id),
      (
        List<Subject> subjects,
        List<Schedule> schedules,
        List<Attendance> attendances,
        List<AcademicTask> tasks,
      ) {
        final active = subjects.where((s) => s.isActive).toList();
        final ids = active.map((s) => s.id).toSet();
        final records = attendances
            .where(
              (a) =>
                  ids.contains(a.subjectId) &&
                  AttendanceEngine.isWithinSemester(a.date, semester),
            )
            .toList();
        final visibleTasks = tasks
            .where((task) => task.status != TaskStatus.cancelled)
            .toList();
        return (
          active,
          schedules,
          records,
          CalendarEngine.generateMarkers(records),
          CalendarEngine.generateTaskMarkers(visibleTasks),
        );
      },
    );
    return Rx.combineLatest2(data, dates, (snapshot, pair) {
      final (subjects, schedules, attendances, markers, taskMarkersMap) =
          snapshot;
      final (selectedDate, focusedDate) = pair;
      final details = CalendarEngine.buildDailyDetails(
        selectedDate,
        subjects,
        schedules,
        attendances,
        semesterStartDate: semester.startDate,
        semesterEndDate: semester.endDate,
      );
      final tasksForDay =
          taskMarkersMap[selectedDate] ?? const <AcademicTask>[];

      return CalendarState(
        selectedDate: selectedDate,
        focusedDate: focusedDate,
        attendanceMarkers: markers,
        taskMarkers: taskMarkersMap,
        selectedDayDetails: details,
        selectedDayTasks: tasksForDay,
        allSubjects: subjects,
        allSchedules: schedules,
        allAttendances: attendances,
        isLoading: false,
      );
    });
  }
}

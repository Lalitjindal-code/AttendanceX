import 'dart:async';
import 'package:collection/collection.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:rxdart/rxdart.dart' hide Subject;

import '../../../core/enums/attendance_status.dart';
import '../../../database/collections/semester_collection.dart';
import '../../settings/models/app_settings.dart';
import '../../../core/enums/day_of_week.dart';
import '../../../database/collections/attendance_collection.dart';
import '../../../database/collections/schedule_collection.dart';
import '../../../database/collections/subject_collection.dart';
import '../../../engines/attendance_engine.dart';
import 'package:attendify/features/settings/providers/settings_provider.dart';
import 'package:attendify/features/settings/providers/semester_provider.dart';
import '../../schedule/providers/schedule_providers.dart';
import '../../subjects/providers/subject_providers.dart';
import '../../attendance/providers/attendance_providers.dart';
import '../../planner/providers/planner_provider.dart';
import '../../../engines/planner_engine.dart';
import '../../../database/collections/academic_task_collection.dart';
import '../models/dashboard_state.dart'; // Provides LectureCardModel
import '../models/attendance_summary.dart'; // Provides SubjectAttendanceSummary
import '../models/smart_suggestion.dart'; // Provides SmartSuggestion
import '../../../database/repositories/attendance_repository.dart';

part 'dashboard_provider.g.dart';

@riverpod
class DashboardNotifier extends _$DashboardNotifier {
  @override
  Stream<DashboardState> build() {
    final settings = ref.watch(settingsProvider);
    final semester = ref.watch(semesterStateProvider);

    if (semester == null) {
      return Stream.value(const DashboardState(isLoading: false));
    }

    final now = DateTime.now();
    final midnight = DateTime(now.year, now.month, now.day + 1);
    final rollover = Timer(midnight.difference(now), ref.invalidateSelf);
    ref.onDispose(rollover.cancel);
    final todayUtc = DateTime.utc(now.year, now.month, now.day);
    final dayOfWeek = DayOfWeek.fromInt(now.weekday);

    final scheduleStream = ref
        .watch(scheduleRepositoryProvider)
        .watchByDaySortedByTime(semester.id, dayOfWeek.value);
    final subjectStream =
        ref.watch(subjectRepositoryProvider).watchAllActive(semester.id);
    final attendanceStream =
        ref.watch(attendanceRepositoryProvider).watchAll(semester.id);
    final plannerStream =
        ref.watch(plannerRepositoryProvider).watchAllTasks(semester.id);

    return Rx.combineLatest4(
      scheduleStream,
      subjectStream,
      attendanceStream,
      plannerStream,
      (List<Schedule> schedules, List<Subject> subjects,
          List<Attendance> allAttendances, List<AcademicTask> tasks) {
        final includedSubjectIds = subjects
            .where((s) => s.isIncludedInOverall)
            .map((s) => s.id)
            .toSet();
        final includedAttendances = allAttendances
            .where((a) =>
                includedSubjectIds.contains(a.subjectId) &&
                AttendanceEngine.isWithinSemester(a.date, semester))
            .toList();

        final overallSummary = AttendanceEngine.calculateOverallSummary(
            includedAttendances, settings, semester);

        final overallSuggestion = AttendanceEngine.calculateSmartSuggestion(
          effectivePresent: overallSummary.effectivePresent,
          effectiveTotal: overallSummary.effectiveTotal,
          goalPercentage: settings.defaultGoalPercentage,
        );

        final bySubject =
            groupBy(allAttendances, (Attendance a) => a.subjectId);
        final subjectsById = {
          for (final subject in subjects) subject.id: subject
        };
        final slots = {
          for (final a in allAttendances)
            if (a.date.year == now.year &&
                a.date.month == now.month &&
                a.date.day == now.day)
              (a.scheduleId, a.subjectId): a
        };
        final subjectSummaryMap = <int, SubjectAttendanceSummary>{};
        final subjectSuggestionMap = <int, SmartSuggestion>{};
        for (final subject in subjects) {
          final summary = AttendanceEngine.calculateSubjectSummary(
              subject.id,
              bySubject[subject.id] ?? const <Attendance>[],
              settings,
              semester);
          final suggestion = AttendanceEngine.calculateSmartSuggestion(
            subjectId: subject.id,
            effectivePresent: summary.effectivePresent,
            effectiveTotal: summary.effectiveTotal,
            goalPercentage: subject.goalPercentage,
          );
          subjectSummaryMap[subject.id] = summary;
          subjectSuggestionMap[subject.id] = suggestion;
        }

        final isWithinSemester =
            AttendanceEngine.isWithinSemester(now, semester);
        final todaysLectures = isWithinSemester
            ? schedules
                .map((schedule) {
                  final subject = subjectsById[schedule.subjectId];
                  if (subject == null) return null;
                  final attendanceForThisSlot =
                      slots[(schedule.id, subject.id)];
                  final subjectSummary = subjectSummaryMap[subject.id]!;
                  final suggestion = subjectSuggestionMap[subject.id]!;

                  return LectureCardModel(
                    schedule: schedule,
                    subject: subject,
                    attendance: attendanceForThisSlot,
                    summary: subjectSummary,
                    suggestion: suggestion,
                  );
                })
                .nonNulls
                .toList()
            : <LectureCardModel>[];

        final pendingLectures = todaysLectures
            .where((l) =>
                l.attendance == null ||
                l.attendance!.status == AttendanceStatus.pending)
            .toList();

        final markedLectures = todaysLectures
            .where((l) =>
                l.attendance != null &&
                l.attendance!.status != AttendanceStatus.pending)
            .toList();

        // Sorting
        // pendingLectures are already sorted by time due to scheduleRepositoryProvider
        // markedLectures maintain chronological order from the same repository query

        // Progress Calculation
        final totalClasses = todaysLectures.length;
        final markedCount = markedLectures.length;
        final todayProgressPercentage =
            totalClasses == 0 ? 0.0 : (markedCount / totalClasses);
        final todayProgressText = '$markedCount / $totalClasses Classes Marked';

        // Upcoming tasks
        final upcomingTasks =
            PlannerEngine.getDashboardUpcomingDeadlines(tasks);

        final quickStats =
            dashboardStats(includedAttendances, settings, semester, todayUtc);
// Calculate weekday with most absences (e.g. Friday)
        String? patternInsight;
        final absencesByWeekday = <int, int>{};
        for (final attendance in includedAttendances) {
          if (attendance.status == AttendanceStatus.absent) {
            final wd = attendance.date.weekday;
            absencesByWeekday[wd] = (absencesByWeekday[wd] ?? 0) + 1;
          }
        }
        if (absencesByWeekday.isNotEmpty) {
          final sortedAbsences = absencesByWeekday.entries.toList()
            ..sort((a, b) => b.value.compareTo(a.value));
          final entry = sortedAbsences.first;
          if (entry.value >= 2) {
            // Find name of day
            final weekdays = [
              'Monday',
              'Tuesday',
              'Wednesday',
              'Thursday',
              'Friday',
              'Saturday',
              'Sunday'
            ];
            final dayName = weekdays[entry.key - 1];
            patternInsight =
                'Most absences fell on ${dayName}s (${entry.value} total).';
          }
        }

        return DashboardState(
          isLoading: false,
          pendingLectures: pendingLectures,
          markedLectures: markedLectures,
          todayProgressText: todayProgressText,
          todayProgressPercentage: todayProgressPercentage,
          overallSummary: overallSummary,
          overallSuggestion: overallSuggestion,
          upcomingTasks: upcomingTasks,
          quickStats: quickStats,
          patternInsight: patternInsight,
        );
      },
    );
  }

  Future<AttendanceChange?> markAttendance(
      int scheduleId, int subjectId, AttendanceStatus status) async {
    final repo = ref.read(attendanceRepositoryProvider);
    final now = DateTime.now();
    final todayUtc = DateTime.utc(now.year, now.month, now.day);

    final semester = ref.read(semesterStateProvider);
    if (semester == null) return null;

    final attendance = Attendance()
      ..semesterId = semester.id
      ..scheduleId = scheduleId
      ..subjectId = subjectId
      ..date = todayUtc
      ..status = status;

    return repo.markWithUndo(attendance);
  }
}

QuickStats dashboardStats(List<Attendance> records, AppSettings settings,
    Semester semester, DateTime now) {
  final today = DateTime.utc(now.year, now.month, now.day);
  OverallAttendanceSummary since(DateTime start) {
    final range = records.where((a) {
      final day = DateTime.utc(a.date.year, a.date.month, a.date.day);
      return !day.isBefore(start) && !day.isAfter(today);
    }).toList();
    return AttendanceEngine.calculateOverallSummary(range, settings, semester);
  }

  final day = since(today);
  final week = since(today.subtract(Duration(days: today.weekday - 1)));
  final month = since(DateTime.utc(now.year, now.month));
  return QuickStats(
      attendedToday: day.effectivePresent,
      totalToday: day.effectiveTotal,
      attendedThisWeek: week.effectivePresent,
      totalThisWeek: week.effectiveTotal,
      attendedThisMonth: month.effectivePresent,
      totalThisMonth: month.effectiveTotal);
}

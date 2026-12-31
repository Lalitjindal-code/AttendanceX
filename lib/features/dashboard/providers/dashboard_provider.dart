import 'dart:async';

import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:rxdart/rxdart.dart' hide Subject;

import '../../../core/enums/attendance_status.dart';
import '../../../database/collections/semester_collection.dart';
import 'package:attendify/core/models/app_settings.dart';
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
import 'package:attendify/core/models/attendance_summary.dart'; // Provides SubjectAttendanceSummary
import 'package:attendify/core/models/smart_suggestion.dart'; // Provides SmartSuggestion
import '../../../database/repositories/attendance_repository.dart';

part 'dashboard_provider.g.dart';

@riverpod
class DashboardNotifier extends _$DashboardNotifier {
  @override
  Stream<DashboardState> build() {
    ref.watch(
      settingsProvider.select(
        (s) => (s.defaultGoalPercentage, s.medicalCountsAsPresent, s.gtMode),
      ),
    );
    final settings = ref.read(settingsProvider);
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
    final subjectStream = ref
        .watch(subjectRepositoryProvider)
        .watchAllActive(semester.id);
    final attendanceStream = ref
        .watch(attendanceRepositoryProvider)
        .watchAll(semester.id);
    final plannerStream = ref
        .watch(plannerRepositoryProvider)
        .watchAllTasks(semester.id);

    // Keep planner-only edits independent of semester attendance aggregation.
    final attendanceView = Rx.combineLatest3(
      scheduleStream,
      subjectStream,
      attendanceStream,
      (
        List<Schedule> schedules,
        List<Subject> subjects,
        List<Attendance> allAttendances,
      ) {
        final subjectsById = {
          for (final subject in subjects) subject.id: subject,
        };
        final scheduledIds = schedules.map((s) => s.subjectId).toSet();
        final includedAttendances = <Attendance>[];
        final bySubject = <int, List<Attendance>>{};
        final slots = <(int, int), Attendance>{};
        // Excluded subjects still need per-class counts when scheduled today.
        for (final record in allAttendances) {
          final subject = subjectsById[record.subjectId];
          if (subject == null ||
              !AttendanceEngine.isWithinSemester(record.date, semester)) {
            continue;
          }
          if (subject.isIncludedInOverall) includedAttendances.add(record);
          if (!scheduledIds.contains(subject.id)) continue;
          (bySubject[subject.id] ??= []).add(record);
          final slot = record.scheduleId;
          if (slot != null &&
              record.date.year == now.year &&
              record.date.month == now.month &&
              record.date.day == now.day) {
            slots[(slot, subject.id)] = record;
          }
        }
        final overallSummary = AttendanceEngine.calculateOverallSummary(
          includedAttendances,
          settings,
          semester,
        );

        final overallSuggestion = AttendanceEngine.calculateSmartSuggestion(
          effectivePresent: overallSummary.effectivePresent,
          effectiveTotal: overallSummary.effectiveTotal,
          goalPercentage: settings.defaultGoalPercentage,
        );

        final subjectSummaryMap = <int, SubjectAttendanceSummary>{};
        final subjectSuggestionMap = <int, SmartSuggestion>{};

        for (final subject in subjects) {
          if (!scheduledIds.contains(subject.id)) continue;
          final summary = AttendanceEngine.calculateSubjectSummary(
            subject.id,
            bySubject[subject.id] ?? const <Attendance>[],
            settings,
            semester,
          );
          final suggestion = AttendanceEngine.calculateSmartSuggestion(
            subjectId: subject.id,
            effectivePresent: summary.effectivePresent,
            effectiveTotal: summary.effectiveTotal,
            goalPercentage: subject.goalPercentage,
          );
          subjectSummaryMap[subject.id] = summary;
          subjectSuggestionMap[subject.id] = suggestion;
        }

        final isWithinSemester = AttendanceEngine.isWithinSemester(
          now,
          semester,
        );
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
            .where(
              (l) =>
                  l.attendance == null ||
                  l.attendance!.status == AttendanceStatus.pending,
            )
            .toList();

        final markedLectures = todaysLectures
            .where(
              (l) =>
                  l.attendance != null &&
                  l.attendance!.status != AttendanceStatus.pending,
            )
            .toList();

        // Sorting
        // pendingLectures are already sorted by time due to scheduleRepositoryProvider
        // markedLectures maintain chronological order from the same repository query

        // Progress Calculation
        final totalClasses = todaysLectures.length;
        final markedCount = markedLectures.length;
        final todayProgressPercentage = totalClasses == 0
            ? 0.0
            : (markedCount / totalClasses);
        final todayProgressText = '$markedCount / $totalClasses Classes Marked';

        final quickStats = dashboardStats(
          includedAttendances,
          settings,
          semester,
          todayUtc,
        );
        // Weekday with the highest absence rate (not raw count, which favours
        // weekdays with more scheduled classes).
        String? patternInsight;
        final absencesByWeekday = <int, int>{};
        final markedByWeekday = <int, int>{};
        for (final attendance in includedAttendances) {
          if (attendance.status == AttendanceStatus.pending) continue;
          final wd = attendance.date.weekday;
          markedByWeekday[wd] = (markedByWeekday[wd] ?? 0) + 1;
          if (attendance.status == AttendanceStatus.absent) {
            absencesByWeekday[wd] = (absencesByWeekday[wd] ?? 0) + 1;
          }
        }
        final candidates =
            absencesByWeekday.entries
                .where(
                  (e) => e.value >= 2 && (markedByWeekday[e.key] ?? 0) >= 3,
                )
                .toList()
              ..sort((a, b) {
                final rateA = a.value / markedByWeekday[a.key]!;
                final rateB = b.value / markedByWeekday[b.key]!;
                final byRate = rateB.compareTo(rateA);
                return byRate != 0 ? byRate : a.key.compareTo(b.key);
              });
        if (candidates.isNotEmpty) {
          final entry = candidates.first;
          const weekdays = [
            'Monday',
            'Tuesday',
            'Wednesday',
            'Thursday',
            'Friday',
            'Saturday',
            'Sunday',
          ];
          final rate = (entry.value / markedByWeekday[entry.key]! * 100)
              .round();
          patternInsight =
              'Absences are most frequent on ${weekdays[entry.key - 1]}s '
              '(${entry.value} of ${markedByWeekday[entry.key]}, $rate%).';
        }

        return (List<AcademicTask> upcomingTasks) => DashboardState(
          subjectsById: subjectsById,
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
    return Rx.combineLatest2(
      attendanceView,
      plannerStream.map(PlannerEngine.getDashboardUpcomingDeadlines),
      (buildView, tasks) => buildView(tasks),
    );
  }

  Future<AttendanceChange?> markAttendance(
    int scheduleId,
    int subjectId,
    AttendanceStatus status,
  ) async {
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

QuickStats dashboardStats(
  List<Attendance> records,
  AppSettings settings,
  Semester semester,
  DateTime now,
) {
  final today = DateTime.utc(now.year, now.month, now.day);
  final startWeek = today.subtract(Duration(days: today.weekday - 1));
  int dateKey(DateTime d) => d.year * 10000 + d.month * 100 + d.day;
  final end = dateKey(today),
      weekStart = dateKey(startWeek),
      monthStart = end - today.day + 1;
  final days = <Attendance>[], weeks = <Attendance>[], months = <Attendance>[];
  for (final record in records) {
    final key = dateKey(record.date);
    if (key > end) continue;
    if (key == end) days.add(record);
    if (key >= weekStart) weeks.add(record);
    if (key >= monthStart) months.add(record);
  }
  final day = AttendanceEngine.calculateOverallSummary(
    days,
    settings,
    semester,
  );
  final week = AttendanceEngine.calculateOverallSummary(
    weeks,
    settings,
    semester,
  );
  final month = AttendanceEngine.calculateOverallSummary(
    months,
    settings,
    semester,
  );
  return QuickStats(
    attendedToday: day.effectivePresent,
    totalToday: day.effectiveTotal,
    attendedThisWeek: week.effectivePresent,
    totalThisWeek: week.effectiveTotal,
    attendedThisMonth: month.effectivePresent,
    totalThisMonth: month.effectiveTotal,
  );
}

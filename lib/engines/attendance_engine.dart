import '../core/enums/attendance_status.dart';
import '../core/enums/gt_mode.dart';
import '../core/enums/lecture_type.dart';
import '../database/collections/attendance_collection.dart';
import '../database/collections/schedule_collection.dart';
import 'package:attendify/core/models/attendance_summary.dart';
import 'package:attendify/core/models/smart_suggestion.dart';
import 'package:attendify/core/models/app_settings.dart';

import '../database/collections/semester_collection.dart';

DateTime _calendarDay(DateTime d) => DateTime(d.year, d.month, d.day);

/// Pure business logic engine for calculating attendance percentages.
/// Never stores anything in the database.

class AttendanceEngine {
  /// Filters attendances based on semester boundaries (local calendar dates).
  static bool isWithinSemester(DateTime date, Semester semester) {
    final recordDate = DateTime(date.year, date.month, date.day);
    final start = DateTime(
      semester.startDate.year,
      semester.startDate.month,
      semester.startDate.day,
    );

    if (recordDate.isBefore(start)) return false;

    if (semester.endDate != null) {
      final end = DateTime(
        semester.endDate!.year,
        semester.endDate!.month,
        semester.endDate!.day,
      );
      if (recordDate.isAfter(end)) return false;
    }
    return true;
  }

  /// Calculates the attendance summary for a specific subject based on the
  /// given [attendances] and global [settings].
  static SubjectAttendanceSummary calculateSubjectSummary(
    int subjectId,
    List<Attendance> attendances,
    AppSettings settings,
    Semester semester, {
    DateTime? today,
  }) {
    final todayDay = _calendarDay(today ?? DateTime.now());
    int effectivePresent = 0;
    int effectiveTotal = 0;

    int totalPresentRecords = 0;
    int totalAbsentRecords = 0;
    int totalHolidayRecords = 0;
    int totalMedicalRecords = 0;
    int totalGTRecords = 0;
    int totalExamRecords = 0;
    int totalPendingRecords = 0;

    for (final attendance in attendances) {
      if (attendance.subjectId != subjectId) continue;
      if (!isWithinSemester(attendance.date, semester)) continue;
      // Future-dated marks have not happened yet; they must not inflate
      // today's percentage or safe bunks.
      if (_calendarDay(attendance.date).isAfter(todayDay)) continue;

      switch (attendance.status) {
        case AttendanceStatus.present:
          totalPresentRecords++;
          effectivePresent++;
          effectiveTotal++;
          break;
        case AttendanceStatus.absent:
          totalAbsentRecords++;
          effectiveTotal++;
          break;
        case AttendanceStatus.holiday:
          totalHolidayRecords++;
          // Always excluded
          break;
        case AttendanceStatus.exam:
          totalExamRecords++;
          // Always excluded from calculation
          break;
        case AttendanceStatus.pending:
          totalPendingRecords++;
          // Excluded (not yet held)
          break;
        case AttendanceStatus.medical:
          totalMedicalRecords++;
          if (settings.medicalCountsAsPresent) {
            effectivePresent++;
            effectiveTotal++;
          }
          break;
        case AttendanceStatus.gt:
          totalGTRecords++;
          switch (settings.gtMode) {
            case GtMode.exclude:
              break;
            case GtMode.countAsPresent:
              effectivePresent++;
              effectiveTotal++;
              break;
            case GtMode.countAsAbsent:
              effectiveTotal++;
              break;
          }
          break;
      }
    }

    return SubjectAttendanceSummary(
      subjectId: subjectId,
      effectivePresent: effectivePresent,
      effectiveTotal: effectiveTotal,
      totalPresentRecords: totalPresentRecords,
      totalAbsentRecords: totalAbsentRecords,
      totalHolidayRecords: totalHolidayRecords,
      totalMedicalRecords: totalMedicalRecords,
      totalGTRecords: totalGTRecords,
      totalExamRecords: totalExamRecords,
      totalPendingRecords: totalPendingRecords,
    );
  }

  /// Calculates the attendance summary for a specific subject AND specific lecture type.
  static SubjectAttendanceSummary calculateSubjectSummaryByType(
    int subjectId,
    LectureType type,
    List<Attendance> attendances,
    List<Schedule> schedules,
    AppSettings settings,
    Semester semester,
  ) {
    // Map schedule ID to its LectureType for quick lookup
    final scheduleTypeMap = {for (var s in schedules) s.id: s.type};

    // Filter attendances that match the subject and the desired lecture type
    final filteredAttendances = attendances.where((a) {
      if (a.subjectId != subjectId) return false;
      // Manual/orphaned records have no lecture type; do not attribute
      // them to lectures.
      return scheduleTypeMap[a.scheduleId] == type;
    }).toList();

    return calculateSubjectSummary(
      subjectId,
      filteredAttendances,
      settings,
      semester,
    );
  }

  /// Calculates the overall attendance summary aggregated across all subjects.
  static OverallAttendanceSummary calculateOverallSummary(
    List<Attendance> allAttendances,
    AppSettings settings,
    Semester semester, {
    DateTime? today,
  }) {
    final todayDay = _calendarDay(today ?? DateTime.now());
    int effectivePresent = 0;
    int effectiveTotal = 0;

    int totalPresentRecords = 0;
    int totalAbsentRecords = 0;
    int totalHolidayRecords = 0;
    int totalMedicalRecords = 0;
    int totalGTRecords = 0;
    int totalExamRecords = 0;
    int totalPendingRecords = 0;

    for (final attendance in allAttendances) {
      if (!isWithinSemester(attendance.date, semester)) continue;
      // Future-dated marks have not happened yet; they must not inflate
      // today's percentage or safe bunks.
      if (_calendarDay(attendance.date).isAfter(todayDay)) continue;

      switch (attendance.status) {
        case AttendanceStatus.present:
          totalPresentRecords++;
          effectivePresent++;
          effectiveTotal++;
          break;
        case AttendanceStatus.absent:
          totalAbsentRecords++;
          effectiveTotal++;
          break;
        case AttendanceStatus.holiday:
          totalHolidayRecords++;
          break;
        case AttendanceStatus.exam:
          totalExamRecords++;
          break;
        case AttendanceStatus.pending:
          totalPendingRecords++;
          break;
        case AttendanceStatus.medical:
          totalMedicalRecords++;
          if (settings.medicalCountsAsPresent) {
            effectivePresent++;
            effectiveTotal++;
          }
          break;
        case AttendanceStatus.gt:
          totalGTRecords++;
          switch (settings.gtMode) {
            case GtMode.exclude:
              break;
            case GtMode.countAsPresent:
              effectivePresent++;
              effectiveTotal++;
              break;
            case GtMode.countAsAbsent:
              effectiveTotal++;
              break;
          }
          break;
      }
    }

    return OverallAttendanceSummary(
      effectivePresent: effectivePresent,
      effectiveTotal: effectiveTotal,
      totalPresentRecords: totalPresentRecords,
      totalAbsentRecords: totalAbsentRecords,
      totalHolidayRecords: totalHolidayRecords,
      totalMedicalRecords: totalMedicalRecords,
      totalGTRecords: totalGTRecords,
      totalExamRecords: totalExamRecords,
      totalPendingRecords: totalPendingRecords,
    );
  }

  /// Calculates a smart suggestion (Safe Bunks or Required Classes).
  ///
  /// Safe bunks: floor((Present / Goal) - Total)
  /// Required classes: ceil((Goal * Total - Present) / (1 - Goal))
  static SmartSuggestion calculateSmartSuggestion({
    int? subjectId,
    required int effectivePresent,
    required int effectiveTotal,
    required double goalPercentage,
  }) {
    // Impossible inputs must not produce impossible advice.
    effectiveTotal = effectiveTotal < 0 ? 0 : effectiveTotal;
    effectivePresent = effectivePresent.clamp(0, effectiveTotal);
    if (!goalPercentage.isFinite) goalPercentage = 0;
    if (effectiveTotal == 0) {
      return SmartSuggestion(
        type: SmartSuggestionType.noData,
        subjectId: subjectId,
        classes: 0,
        message: 'No classes held yet.',
      );
    }

    if (goalPercentage <= 0.0) {
      return SmartSuggestion(
        type: SmartSuggestionType.onTrack,
        subjectId: subjectId,
        classes: 0,
        message: 'Goal is 0%. You are always on track.',
      );
    }

    // Compare scaled integers so exact boundaries never round up.
    const scale = 1000000;
    final goal = goalPercentage >= 100
        ? scale
        : (goalPercentage.clamp(0, 100) * scale / 100).floor();
    final deficit = goal * effectiveTotal - scale * effectivePresent;
    if (deficit <= 0) {
      final safeBunks = goal == 0 ? 0 : (-deficit) ~/ goal;

      if (safeBunks > 0) {
        return SmartSuggestion(
          type: SmartSuggestionType.safeBunk,
          subjectId: subjectId,
          classes: safeBunks,
          message:
              'You can safely bunk $safeBunks class${safeBunks == 1 ? '' : 'es'}.',
        );
      } else {
        return SmartSuggestion(
          type: SmartSuggestionType.onTrack,
          subjectId: subjectId,
          classes: 0,
          message: 'You are exactly on track.',
        );
      }
    } else {
      // Required classes
      if (goal >= scale) {
        return SmartSuggestion(
          type: SmartSuggestionType.attendMore,
          subjectId: subjectId,
          classes: -1, // Impossible to reach 100% if already below
          message: 'Impossible to reach 100% attendance.',
        );
      }

      final gain = scale - goal;
      final requiredClasses = (deficit + gain - 1) ~/ gain;

      return SmartSuggestion(
        type: SmartSuggestionType.attendMore,
        subjectId: subjectId,
        classes: requiredClasses,
        message:
            'Attend $requiredClasses more class${requiredClasses == 1 ? '' : 'es'} to reach your goal.',
      );
    }
  }
}

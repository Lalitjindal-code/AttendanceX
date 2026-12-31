import '../core/enums/attendance_status.dart';
import '../core/enums/gt_mode.dart';
import '../database/collections/attendance_collection.dart';
import '../database/collections/schedule_collection.dart';
import '../database/collections/semester_collection.dart';
import 'package:attendify/core/models/smart_suggestion.dart';
import 'attendance_engine.dart';

DateTime calendarDay(DateTime date) =>
    DateTime(date.year, date.month, date.day);
DateTime nextDay(DateTime date) =>
    DateTime(date.year, date.month, date.day + 1);

class LeaveProjection {
  final int present;
  final int total;
  final Map<int, int> missedBySubject;
  final int classesNeeded;
  final DateTime? recovery;
  final DateTime horizon;
  final int available;
  int get missed => missedBySubject.values.fold(0, (a, b) => a + b);
  const LeaveProjection(
    this.present,
    this.total,
    this.missedBySubject,
    this.classesNeeded,
    this.recovery,
    this.horizon,
    this.available,
  );
}

/// Plan from tomorrow. Count an existing non-pending mark once, even when
/// the weekly slot still exists. Saved marks take precedence over planned leave.
LeaveProjection projectLeave({
  required DateTime today,
  required Semester semester,
  required Set<int> subjectIds,
  required List<Schedule> schedules,
  required List<Attendance> records,
  required int present,
  required int total,
  required double goal,
  DateTime? leaveStart,
  DateTime? leaveEnd,
  bool medicalCountsAsPresent = true,
  GtMode gtMode = GtMode.exclude,
}) {
  final now = calendarDay(today);
  final start = calendarDay(semester.startDate);
  final first = start.isAfter(now) ? start : nextDay(now);
  final horizon = semester.endDate == null
      ? DateTime(first.year + 1, first.month, first.day - 1)
      : calendarDay(semester.endDate!);
  final until = leaveEnd == null ? now : calendarDay(leaveEnd);
  final from = leaveStart == null ? null : calendarDay(leaveStart);
  if ((from == null) != (leaveEnd == null) ||
      (from != null &&
          (from.isBefore(first) ||
              from.isAfter(until) ||
              until.isAfter(horizon)))) {
    throw ArgumentError('Dates must be inside the planning window');
  }
  final byDay = <int, List<Schedule>>{};
  for (final slot in schedules) {
    if (slot.semesterId == semester.id && subjectIds.contains(slot.subjectId)) {
      (byDay[slot.dayOfWeek] ??= []).add(slot);
    }
  }
  final saved = <DateTime, List<Attendance>>{};
  for (final row in records) {
    if (row.semesterId != semester.id ||
        !subjectIds.contains(row.subjectId) ||
        row.status == AttendanceStatus.pending) {
      continue;
    }
    final day = calendarDay(row.date);
    if (day.isBefore(first) || day.isAfter(horizon)) continue;
    (saved[day] ??= []).add(row);
  }
  final missed = <int, int>{};
  var p = present;
  var t = total;
  var available = 0;
  void countDay(DateTime day) {
    final marked = <int>{};
    final manualBySubject = <int, int>{};
    for (final row in saved[day] ?? const <Attendance>[]) {
      if (row.scheduleId != null) {
        // Duplicate rows for the same slot count once.
        if (!marked.add(row.scheduleId!)) continue;
      } else {
        // A manual mark covers one timetable slot of that subject today.
        manualBySubject.update(row.subjectId, (v) => v + 1, ifAbsent: () => 1);
      }
      if (row.status == AttendanceStatus.present ||
          (row.status == AttendanceStatus.medical && medicalCountsAsPresent) ||
          (row.status == AttendanceStatus.gt &&
              gtMode == GtMode.countAsPresent)) {
        p++;
        t++;
      } else if (row.status == AttendanceStatus.absent ||
          (row.status == AttendanceStatus.gt &&
              gtMode == GtMode.countAsAbsent)) {
        t++;
      }
    }
    for (final slot in byDay[day.weekday] ?? const <Schedule>[]) {
      if (marked.contains(slot.id)) continue;
      final manualCover = manualBySubject[slot.subjectId] ?? 0;
      if (manualCover > 0) {
        manualBySubject[slot.subjectId] = manualCover - 1;
        continue;
      }
      available++;
      t++;
      if (from != null && !day.isBefore(from) && !day.isAfter(until)) {
        missed.update(slot.subjectId, (v) => v + 1, ifAbsent: () => 1);
      } else {
        p++;
      }
    }
  }

  var day = first;
  while (!day.isAfter(until)) {
    countDay(day);
    day = nextDay(day);
  }
  final projectedPresent = p;
  final projectedTotal = t;
  int needed() {
    final suggestion = AttendanceEngine.calculateSmartSuggestion(
      effectivePresent: p,
      effectiveTotal: t,
      goalPercentage: goal,
    );
    return suggestion.type == SmartSuggestionType.attendMore
        ? suggestion.classes
        : 0;
  }

  final requiredClasses = needed();
  DateTime? recovery;
  if (requiredClasses > 0 || t == 0) {
    while (!day.isAfter(horizon)) {
      final previousTotal = t;
      countDay(day);
      if (t != previousTotal && needed() == 0) {
        recovery = day;
        break;
      }
      day = nextDay(day);
    }
  }
  return LeaveProjection(
    projectedPresent,
    projectedTotal,
    Map.unmodifiable(missed),
    requiredClasses,
    recovery,
    horizon,
    available,
  );
}

/// Medical/GT follow the caller's attendance policy settings.
({int present, int total}) projectClasses({
  required int present,
  required int total,
  required int attend,
  required int miss,
  required int medical,
  required int gt,
  bool medicalCountsAsPresent = true,
  GtMode gtMode = GtMode.exclude,
}) {
  if (present < 0 ||
      total < present ||
      attend < 0 ||
      miss < 0 ||
      medical < 0 ||
      gt < 0) {
    throw ArgumentError('Invalid attendance counts');
  }
  final medicalPresent = medicalCountsAsPresent ? medical : 0;
  final medicalTotal = medicalCountsAsPresent ? medical : 0;
  final gtPresent = gtMode == GtMode.countAsPresent ? gt : 0;
  final gtTotal = gtMode == GtMode.exclude ? 0 : gt;
  return (
    present: present + attend + medicalPresent + gtPresent,
    total: total + attend + medicalTotal + gtTotal + miss,
  );
}

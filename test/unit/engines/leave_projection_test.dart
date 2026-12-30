import 'package:flutter_test/flutter_test.dart';
import 'package:attendify/core/enums/attendance_status.dart';
import 'package:attendify/database/collections/attendance_collection.dart';
import 'package:attendify/database/collections/schedule_collection.dart';
import 'package:attendify/database/collections/semester_collection.dart';
import 'package:attendify/engines/leave_projection.dart';

void main() {
  DateTime day(int n) => DateTime(2026, 1, n);
  Schedule slot(int id, int weekday, int subject) => Schedule()
    ..id = id
    ..semesterId = 1
    ..dayOfWeek = weekday
    ..subjectId = subject;
  final monday = slot(1, 1, 11);
  final tuesday = slot(2, 2, 12);
  LeaveProjection simulate(
          {int? from,
          int? to,
          int? end = 31,
          int p = 3,
          int t = 4,
          double goal = 80,
          List<Schedule>? slots,
          List<Attendance> rows = const [],
          Set<int> subjects = const {11, 12}}) =>
      projectLeave(
          today: day(4),
          semester: Semester()
            ..id = 1
            ..startDate = day(1)
            ..endDate = end == null ? null : day(end),
          subjectIds: subjects,
          schedules: slots ?? [monday, tuesday],
          records: rows,
          present: p,
          total: t,
          goal: goal,
          leaveStart: from == null ? null : day(from),
          leaveEnd: to == null ? null : day(to));
  test('goal falls on the next scheduled day', () {
    final result = simulate();
    expect(result.classesNeeded, 1);
    expect(result.recovery, day(5));
  });
  test('count classes before the leave and show first recovery day', () {
    final result = simulate(from: 6, to: 6);
    expect(result.present, 4);
    expect(result.total, 6);
    expect(result.missedBySubject, {12: 1});
    expect(result.classesNeeded, 4);
    expect(result.recovery, day(20));
  });
  test('one leave day may include multiple classes, with subject filters', () {
    final result = simulate(
        from: 5,
        to: 5,
        slots: [monday, slot(3, 1, 11), slot(4, 1, 12)],
        subjects: {11});
    expect(result.missed, 2);
    expect(result.missedBySubject, {11: 2});
  });
  test('recorded holidays override leave and saved marks are not duplicated',
      () {
    final rows = [
      Attendance()
        ..date = day(5)
        ..semesterId = 1
        ..scheduleId = 1
        ..subjectId = 11
        ..status = AttendanceStatus.holiday,
      Attendance()
        ..date = day(6)
        ..semesterId = 1
        ..scheduleId = 2
        ..subjectId = 12
        ..status = AttendanceStatus.medical,
    ];
    final result = simulate(from: 5, to: 6, rows: rows);
    expect(result.missed, 0);
    expect(result.total, 5);
    expect(result.present, 4);
    expect(result.classesNeeded, 0);
  });
  test('weekend without slots adds no absences', () {
    expect(simulate(from: 10, to: 11).missed, 0);
  });
  test('do not promise recovery outside semester or at unreachable target', () {
    expect(simulate(from: 5, to: 6, end: 7).recovery, isNull);
    expect(simulate(goal: 100).classesNeeded, -1);
    expect(simulate(slots: []).recovery, isNull);
    expect(() => simulate(from: 5, to: 9, end: 8), throwsArgumentError);
  });
  test(
      'open semester is bounded and empty attendance starts at the first class',
      () {
    final result = simulate(p: 0, t: 0, end: null);
    expect(result.recovery, day(5));
    expect(result.horizon, DateTime(2027, 1, 4));
  });

  group('saved-mark dedup', () {
    Attendance row(int subject, int date, AttendanceStatus status,
            {int? scheduleId}) =>
        Attendance()
          ..semesterId = 1
          ..subjectId = subject
          ..scheduleId = scheduleId
          ..date = day(date)
          ..status = status;

    test('manual future mark covers its slot instead of double-counting', () {
      // Monday Jan 5 slot (subject 11) pre-marked manually present.
      final result = simulate(
          from: 6, to: 6, rows: [row(11, 5, AttendanceStatus.present)],
          p: 3, t: 4);
      // Jan 5 manual present counted once (slot covered, not double);
      // Jan 6 leave slot missed.
      expect(result.present, 4);
      expect(result.total, 6);
      expect(result.missedBySubject, {12: 1});
    });

    test('duplicate rows for one slot count once', () {
      final result = simulate(from: 6, to: 6, rows: [
        row(11, 5, AttendanceStatus.present, scheduleId: 1),
        row(11, 5, AttendanceStatus.present, scheduleId: 1),
      ], p: 3, t: 4);
      expect(result.present, 4);
      expect(result.total, 6);
    });
  });

}

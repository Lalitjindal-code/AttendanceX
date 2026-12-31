import 'package:attendify/core/enums/attendance_status.dart';
import 'package:attendify/core/enums/day_of_week.dart';
import 'package:attendify/core/models/app_settings.dart';
import 'package:attendify/core/utils/percent_format.dart';
import 'package:attendify/database/collections/attendance_collection.dart';
import 'package:attendify/database/collections/schedule_collection.dart';
import 'package:attendify/database/collections/subject_collection.dart';
import 'package:attendify/features/calendar/engines/calendar_engine.dart';
import 'package:attendify/features/calendar/providers/calendar_provider.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('formatPercentForGoal', () {
    test('does not round up to an unmet goal', () {
      expect(formatPercentForGoal(74.96, 75), '74.9');
      expect(formatPercentForGoal(74.6, 75, fractionDigits: 0), '74');
      expect(formatPercentForGoal(79.96, 80), '79.9');
    });

    test('rounds normally once the goal is met or not approached', () {
      expect(formatPercentForGoal(75.04, 75), '75.0');
      expect(formatPercentForGoal(80.26, 75), '80.3');
      expect(formatPercentForGoal(74.94, 75), '74.9');
    });
  });

  group('calendar duplicate presentation', () {
    final date = DateTime(2026, 1, 5); // Monday
    Subject subject() => Subject()
      ..id = 1
      ..name = 'Math';
    Schedule schedule() => Schedule()
      ..id = 10
      ..subjectId = 1
      ..dayOfWeek = DayOfWeek.monday.value
      ..startTime = '09:00'
      ..endTime = '10:00';
    Attendance row(int id, AttendanceStatus status, {int? scheduleId = 10}) =>
        Attendance()
          ..id = id
          ..subjectId = 1
          ..scheduleId = scheduleId
          ..date = date
          ..status = status;

    test('duplicate rows for one slot are presented once, marked wins', () {
      final details =
          CalendarEngine.buildDailyDetails(date, [subject()], [schedule()], [
            row(1, AttendanceStatus.pending),
            row(2, AttendanceStatus.present),
            row(3, AttendanceStatus.present),
          ]);
      expect(details.items, hasLength(1));
      expect(details.items.single.isManual, isFalse);
      expect(details.items.single.attendance?.status, AttendanceStatus.present);
    });

    test('exact duplicate manual rows collapse, different status stays', () {
      final details = CalendarEngine.buildDailyDetails(
        date,
        [subject()],
        [],
        [
          row(1, AttendanceStatus.present, scheduleId: null),
          row(2, AttendanceStatus.present, scheduleId: null),
          row(3, AttendanceStatus.absent, scheduleId: null),
        ],
      );
      expect(details.items, hasLength(2));
    });
  });

  group('calendar midnight rollover', () {
    test('following today advances, browsed date stays', () {
      final yesterday = DateTime(2026, 1, 5);
      final today = DateTime(2026, 1, 6);
      expect(rolloverDate(yesterday, true, today), today);
      expect(rolloverDate(yesterday, false, today), yesterday);
    });
  });

  group('AppSettings.fromMap sanitization', () {
    test('impossible reminder time falls back to the default', () {
      final settings = AppSettings.fromMap(const {
        'dailyReminderTime': '99:99',
      });
      expect(settings.dailyReminderTime, '08:00');
    });

    test('valid reminder time is kept', () {
      final settings = AppSettings.fromMap(const {
        'dailyReminderTime': '07:30',
      });
      expect(settings.dailyReminderTime, '07:30');
    });

    test('out-of-range reminder offsets are dropped, minutes clamped', () {
      final settings = AppSettings.fromMap(const {
        'lectureReminderMinutes': 99999,
        'defaultTaskReminderOffsets': [60, -5, 99999999],
      });
      expect(settings.lectureReminderMinutes, 1440);
      expect(settings.defaultTaskReminderOffsets, [60]);
    });
  });
}

import 'package:attendify/features/notifications/models/reminder_payload.dart';
import 'package:attendify/features/notifications/models/scheduled_notification.dart';
import 'package:attendify/core/enums/attendance_status.dart';
import 'package:attendify/database/collections/attendance_collection.dart';
import 'package:attendify/database/collections/schedule_collection.dart';
import 'package:attendify/database/collections/subject_collection.dart';
import 'package:attendify/database/collections/semester_collection.dart';
import 'package:attendify/features/notifications/engines/notification_engine.dart';
import 'package:attendify/features/settings/models/app_settings.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('NotificationEngine Tests', () {
    late Semester dummySemester;

    setUp(() {
      dummySemester = Semester()
        ..id = 1
        ..startDate = DateTime(2023, 1, 1)
        ..endDate = DateTime(2030, 1, 1);
    });

    final now = DateTime(
      2026,
      1,
      1,
      12,
      0,
    ); // Thursday, Jan 1, 2026 at 12:00 PM

    // Thursday is weekday 4 in Dart

    final dummySubject = Subject()
      ..id = 1
      ..name = 'Math';

    final upcomingSchedule = Schedule()
      ..id = 101
      ..subjectId = 1
      ..dayOfWeek =
          4 // Thursday
      ..startTime = '14:00'
      ..endTime = '15:00'
      ..room = '101';

    final passedSchedule = Schedule()
      ..id = 102
      ..subjectId = 1
      ..dayOfWeek =
          4 // Thursday
      ..startTime = '09:00'
      ..endTime = '10:00'
      ..room = '102';

    test('A changed lead time reschedules even when text is identical', () {
      ScheduledNotification alert(int minutes) =>
          NotificationEngine.generateNotifications(
            subjects: [dummySubject],
            schedules: [upcomingSchedule],
            attendances: [],
            settings: AppSettings(
              lectureReminderMinutes: minutes,
              dailyReminderEnabled: false,
            ),
            now: now,
            semester: dummySemester,
          ).first;
      final first = alert(5), second = alert(30);
      expect(first.id, second.id);
      expect(
        ReminderPayload.encode(first),
        isNot(ReminderPayload.encode(second)),
      );
      expect(
        ReminderPayload.read(ReminderPayload.encode(second)).when,
        DateTime(2026, 1, 1, 13, 30),
      );
      expect(ReminderPayload.read('task_10').type, 'Planner');
      expect(ReminderPayload.read('{broken').when, isNull);
    });
    test(
      'Seven-day check counts today and prior days and skips archived subjects',
      () {
        final yesterday = Schedule()
          ..id = 111
          ..subjectId = 1
          ..dayOfWeek = 3
          ..startTime = '10:00'
          ..endTime = '11:00';
        final result = NotificationEngine.generateNotifications(
          subjects: [
            dummySubject,
            Subject()
              ..id = 2
              ..name = 'Inactive'
              ..isActive = false,
          ],
          schedules: [
            passedSchedule,
            yesterday,
            Schedule()
              ..subjectId = 2
              ..dayOfWeek = 4
              ..startTime = '10:00'
              ..endTime = '11:00',
          ],
          attendances: [],
          settings: const AppSettings(dailyReminderTime: '20:00'),
          now: now,
          semester: dummySemester,
        );
        expect(
          result
              .firstWhere((e) => e.scheduledDate == DateTime(2026, 1, 1, 20))
              .body,
          contains('2 unmarked'),
        );
      },
    );
    test('Returns empty when notifications are disabled', () {
      const settings = AppSettings(notificationsEnabled: false);
      final result = NotificationEngine.generateNotifications(
        subjects: [dummySubject],
        schedules: [upcomingSchedule],
        attendances: [],
        settings: settings,
        now: now,
        semester: dummySemester,
      );
      expect(result, isEmpty);
    });

    test('Generates lecture reminder for upcoming lecture', () {
      const settings = AppSettings(
        notificationsEnabled: true,
        lectureReminderMinutes: 10,
        dailyReminderEnabled: false,
      );

      final result = NotificationEngine.generateNotifications(
        subjects: [dummySubject],
        schedules: [upcomingSchedule],
        attendances: [],
        settings: settings,
        now: now,
        semester: dummySemester,
      );

      expect(result.length, 1);
      final notification = result.first;
      expect(notification.title, contains('Math'));
      expect(
        notification.scheduledDate,
        DateTime(2026, 1, 1, 13, 50),
      ); // 10 mins before 14:00
    });

    test('Does not generate lecture reminder if it is already in the past', () {
      const settings = AppSettings(
        notificationsEnabled: true,
        lectureReminderMinutes: 10,
        dailyReminderEnabled: false,
      );

      final result = NotificationEngine.generateNotifications(
        subjects: [dummySubject],
        schedules: [passedSchedule],
        attendances: [],
        settings: settings,
        now: now,
        semester: dummySemester,
      );

      expect(result, isEmpty);
    });

    test('Generates daily reminder if missed attendance exists', () {
      const settings = AppSettings(
        notificationsEnabled: true,
        dailyReminderEnabled: true,
        dailyReminderTime: '20:00',
        lectureReminderMinutes: 10,
      );

      final result = NotificationEngine.generateNotifications(
        subjects: [dummySubject],
        schedules: [passedSchedule],
        attendances: [],
        settings: settings,
        now: now,
        semester: dummySemester,
      );

      expect(result.length, 7); // One reminder for each day in the 7-day window
      expect(result.first.title, contains('Missed Attendance'));
      expect(
        result.first.scheduledDate,
        DateTime(2026, 1, 1, 20, 0),
      ); // 20:00 today
    });

    test('Does not generate daily reminder if all attendances are marked', () {
      const settings = AppSettings(
        notificationsEnabled: true,
        dailyReminderEnabled: true,
        dailyReminderTime: '20:00',
        lectureReminderMinutes: 10,
      );

      final markedAttendance = Attendance()
        ..id = 1
        ..scheduleId = passedSchedule.id
        ..subjectId = dummySubject.id
        ..date = DateTime(2026, 1, 1)
        ..status = AttendanceStatus.present;

      final result = NotificationEngine.generateNotifications(
        subjects: [dummySubject],
        schedules: [passedSchedule],
        attendances: [markedAttendance],
        settings: settings,
        semester: dummySemester,
        now: now,
      );

      expect(result, isEmpty);
    });

    test('Generates deterministic IDs for the same input', () {
      const settings = AppSettings(
        notificationsEnabled: true,
        lectureReminderMinutes: 10,
        dailyReminderEnabled: true,
        dailyReminderTime: '20:00',
      );

      final result1 = NotificationEngine.generateNotifications(
        subjects: [dummySubject],
        schedules: [upcomingSchedule, passedSchedule],
        attendances: [],
        settings: settings,
        now: now,
        semester: dummySemester,
      );

      final result2 = NotificationEngine.generateNotifications(
        subjects: [dummySubject],
        schedules: [upcomingSchedule, passedSchedule],
        attendances: [],
        settings: settings,
        now: now,
        semester: dummySemester,
      );

      expect(result1.length, 8); // 1 lecture alert + 7 daily reminders
      expect(
        result1.map((n) => n.id).toList(),
        equals(result2.map((n) => n.id).toList()),
      );
    });

    test(
      'Does not generate lecture reminder if subject classNotificationsEnabled is false',
      () {
        const settings = AppSettings(
          notificationsEnabled: true,
          lectureReminderMinutes: 10,
          dailyReminderEnabled: false,
        );

        final subjectDisabled = Subject()
          ..id = 1
          ..name = 'Math'
          ..classNotificationsEnabled = false;

        final result = NotificationEngine.generateNotifications(
          subjects: [subjectDisabled],
          schedules: [upcomingSchedule],
          attendances: [],
          settings: settings,
          now: now,
          semester: dummySemester,
        );

        expect(result, isEmpty);
      },
    );
    test('Malformed times are skipped and blank room is omitted', () {
      for (final bad in ['ab:cd', '25:00', '9:99', '-1:30']) {
        final schedule = Schedule()
          ..id = 201
          ..subjectId = 1
          ..dayOfWeek = 4
          ..startTime = bad
          ..endTime = '15:00';
        final result = NotificationEngine.generateNotifications(
          subjects: [dummySubject],
          schedules: [schedule],
          attendances: [],
          settings: const AppSettings(dailyReminderEnabled: false),
          now: now,
          semester: dummySemester,
        );
        expect(
          result.where((e) => e.title.startsWith('Upcoming')),
          isEmpty,
          reason: bad,
        );
      }
      final noRoom = Schedule()
        ..id = 202
        ..subjectId = 1
        ..dayOfWeek = 4
        ..startTime = '14:00'
        ..endTime = '15:00'
        ..room = '  ';
      final result = NotificationEngine.generateNotifications(
        subjects: [dummySubject],
        schedules: [noRoom],
        attendances: [],
        settings: const AppSettings(dailyReminderEnabled: false),
        now: now,
        semester: dummySemester,
      );
      expect(result.first.body, 'Starts at 14:00');
      expect(result.first.body, isNot(contains('null')));
    });

    test('Daily missed count respects per-subject opt-out', () {
      final optedOut = Subject()
        ..id = 3
        ..name = 'Muted'
        ..classNotificationsEnabled = false;
      final schedule = Schedule()
        ..id = 203
        ..subjectId = 3
        ..dayOfWeek = 4
        ..startTime = '09:00'
        ..endTime = '10:00';
      final result = NotificationEngine.generateNotifications(
        subjects: [optedOut],
        schedules: [schedule],
        attendances: [],
        settings: const AppSettings(dailyReminderTime: '20:00'),
        now: now,
        semester: dummySemester,
      );
      final daily = result.where(
        (e) => e.scheduledDate == DateTime(2026, 1, 1, 20),
      );
      expect(daily, isEmpty);
    });
  });
}

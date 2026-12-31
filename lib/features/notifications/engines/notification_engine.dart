import 'dart:convert';

import 'package:attendify/core/enums/attendance_status.dart';
import 'package:attendify/core/enums/day_of_week.dart';
import 'package:attendify/database/collections/attendance_collection.dart';
import 'package:attendify/database/collections/schedule_collection.dart';
import 'package:attendify/database/collections/subject_collection.dart';
import 'package:attendify/database/collections/semester_collection.dart';
import 'package:attendify/features/notifications/models/scheduled_notification.dart';
import 'package:attendify/features/settings/models/app_settings.dart';

class NotificationEngine {
  static const int _typeLecture = 1;
  static const int _typeDaily = 2;
  static const int _schedulingWindowDays = 7;

  /// Pure method to generate a list of notifications to be scheduled locally.
  static List<ScheduledNotification> generateNotifications({
    required List<Subject> subjects,
    required List<Schedule> schedules,
    required List<Attendance> attendances,
    required AppSettings settings,
    required Semester? semester,
    required DateTime now,
  }) {
    if (!settings.notificationsEnabled) {
      return [];
    }

    final notifications = <ScheduledNotification>[];
    final activeIds = subjects
        .where((s) => s.isActive)
        .map((s) => s.id)
        .toSet();
    schedules = schedules
        .where((s) => activeIds.contains(s.subjectId))
        .toList();

    for (int i = 0; i < _schedulingWindowDays; i++) {
      final targetDate = DateTime(now.year, now.month, now.day + i);

      // 1. Generate Lecture Reminders
      notifications.addAll(
        _generateLectureAlertsForDate(
          targetDate: targetDate,
          subjects: subjects,
          schedules: schedules,
          attendances: attendances,
          settings: settings,
          semester: semester,
          now: now,
        ),
      );

      // 2. Generate Daily Missed Attendance Reminder
      if (settings.dailyReminderEnabled) {
        final reminder = _generateDailyReminderForDate(
          targetDate: targetDate,
          subjects: subjects,
          schedules: schedules,
          attendances: attendances,
          settings: settings,
          semester: semester,
          now: now,
        );
        if (reminder != null) {
          notifications.add(reminder);
        }
      }
    }

    return notifications;
  }

  static List<ScheduledNotification> _generateLectureAlertsForDate({
    required DateTime targetDate,
    required List<Subject> subjects,
    required List<Schedule> schedules,
    required List<Attendance> attendances,
    required AppSettings settings,
    required Semester? semester,
    required DateTime now,
  }) {
    final alerts = <ScheduledNotification>[];

    // Check if target date is within semester
    if (semester != null) {
      if (targetDate.isBefore(_normalizeDate(semester.startDate))) {
        return alerts;
      }
      if (semester.endDate != null &&
          targetDate.isAfter(_normalizeDate(semester.endDate!))) {
        return alerts;
      }
    }

    final dayOfWeek = DayOfWeek.fromInt(targetDate.weekday).value;
    final todaysSchedules = schedules
        .where((s) => s.dayOfWeek == dayOfWeek)
        .toList();
    final todaysAttendances = attendances
        .where((a) => _normalizeDate(a.date) == targetDate)
        .toList();

    for (final schedule in todaysSchedules) {
      // Find subject
      final subject = subjects
          .where((s) => s.id == schedule.subjectId)
          .firstOrNull;
      if (subject == null) continue;

      // Skip if class notifications are disabled for this subject
      if (!subject.classNotificationsEnabled) continue;

      // Ensure no attendance already marked for this schedule
      final attendance = todaysAttendances
          .where((a) => a.scheduleId == schedule.id)
          .firstOrNull;
      if (attendance != null && attendance.status != AttendanceStatus.pending) {
        continue;
      }

      final start = _parseTime(schedule.startTime);
      if (start == null) continue;
      final (hour, minute) = start;

      final lectureTime = DateTime(
        targetDate.year,
        targetDate.month,
        targetDate.day,
        hour,
        minute,
      );
      final alertTime = lectureTime.subtract(
        Duration(minutes: settings.lectureReminderMinutes),
      );

      if (alertTime.isAfter(now)) {
        final id = _generateLectureId(schedule.id, targetDate);
        final payload = jsonEncode({
          'type': 'lecture',
          'scheduleId': schedule.id,
          'subjectId': schedule.subjectId,
          'date':
              '${targetDate.year.toString().padLeft(4, '0')}-${targetDate.month.toString().padLeft(2, '0')}-${targetDate.day.toString().padLeft(2, '0')}',
        });

        alerts.add(
          ScheduledNotification(
            id: id,
            title: 'Upcoming Class: ${subject.name}',
            body: (schedule.room?.trim().isEmpty ?? true)
                ? 'Starts at ${schedule.startTime}'
                : 'Starts at ${schedule.startTime} in ${schedule.room!.trim()}',
            scheduledDate: alertTime,
            payload: payload,
          ),
        );
      }
    }

    return alerts;
  }

  static ScheduledNotification? _generateDailyReminderForDate({
    required DateTime targetDate,
    required List<Subject> subjects,
    required List<Schedule> schedules,
    required List<Attendance> attendances,
    required AppSettings settings,
    required Semester? semester,
    required DateTime now,
  }) {
    // Check if target date is within semester
    if (semester != null) {
      if (targetDate.isBefore(_normalizeDate(semester.startDate))) return null;
      if (semester.endDate != null &&
          targetDate.isAfter(_normalizeDate(semester.endDate!))) {
        return null;
      }
    }

    final reminder = _parseTime(settings.dailyReminderTime);
    if (reminder == null) return null;
    final (hour, minute) = reminder;

    final reminderTime = DateTime(
      targetDate.year,
      targetDate.month,
      targetDate.day,
      hour,
      minute,
    );

    if (!reminderTime.isAfter(now)) {
      return null; // Already passed
    }

    final dayOfWeek = DayOfWeek.fromInt(targetDate.weekday).value;
    final todaysSchedules = schedules
        .where((s) => s.dayOfWeek == dayOfWeek)
        .toList();
    final todaysAttendances = attendances
        .where((a) => _normalizeDate(a.date) == targetDate)
        .toList();

    int missedCount = 0;

    final optedOut = subjects
        .where((s) => !s.classNotificationsEnabled)
        .map((s) => s.id)
        .toSet();
    for (final schedule in todaysSchedules) {
      if (optedOut.contains(schedule.subjectId)) continue;
      final end = _parseTime(schedule.endTime);
      if (end == null) continue;
      final (endHour, endMinute) = end;

      final endTime = DateTime(
        targetDate.year,
        targetDate.month,
        targetDate.day,
        endHour,
        endMinute,
      );

      // If the lecture ends before or exactly at the reminder time
      if (endTime.isBefore(reminderTime) ||
          endTime.isAtSameMomentAs(reminderTime)) {
        // Is attendance missing or pending?
        final attendance = todaysAttendances
            .where((a) => a.scheduleId == schedule.id)
            .firstOrNull;
        if (attendance == null ||
            attendance.status == AttendanceStatus.pending) {
          missedCount++;
        }
      }
    }

    // Include all unmarked classes over the rolling seven calendar days.
    for (int i = 1; i <= 6; i++) {
      final checkDate = DateTime(
        targetDate.year,
        targetDate.month,
        targetDate.day - i,
      );

      // We only care if `checkDate` is on or after the semester start date?
      if (semester != null &&
          checkDate.isBefore(_normalizeDate(semester.startDate))) {
        continue;
      }

      final dow = DayOfWeek.fromInt(checkDate.weekday).value;
      final pastSchedules = schedules.where((s) => s.dayOfWeek == dow).toList();
      final pastAttendances = attendances
          .where((a) => _normalizeDate(a.date) == checkDate)
          .toList();

      for (final schedule in pastSchedules) {
        if (optedOut.contains(schedule.subjectId)) continue;
        final attendance = pastAttendances
            .where((a) => a.scheduleId == schedule.id)
            .firstOrNull;
        if (attendance == null ||
            attendance.status == AttendanceStatus.pending) {
          // Lecture from a past day is completely in the past relative to `targetDate`'s reminder time.
          missedCount++;
        }
      }
    }

    if (missedCount > 0) {
      final id = _generateDailyId(targetDate);
      final payload = jsonEncode({
        'type': 'daily_reminder',
        'missedCount': missedCount,
        'date':
            '${targetDate.year.toString().padLeft(4, '0')}-${targetDate.month.toString().padLeft(2, '0')}-${targetDate.day.toString().padLeft(2, '0')}',
      });

      return ScheduledNotification(
        id: id,
        title: 'Missed Attendance',
        body:
            'You have $missedCount unmarked lecture${missedCount > 1 ? 's' : ''}. Please update your attendance.',
        scheduledDate: reminderTime,
        payload: payload,
      );
    }

    return null;
  }

  static (int, int)? _parseTime(String value) {
    final parts = value.trim().split(':');
    if (parts.length != 2) return null;
    final hour = int.tryParse(parts[0]);
    final minute = int.tryParse(parts[1]);
    if (hour == null || minute == null) return null;
    if (hour < 0 || hour > 23 || minute < 0 || minute > 59) return null;
    return (hour, minute);
  }

  static DateTime _normalizeDate(DateTime date) {
    return DateTime(date.year, date.month, date.day);
  }

  static int _generateLectureId(int scheduleId, DateTime date) {
    final dateInt = date.year * 10000 + date.month * 100 + date.day;
    // Reserve distinct ID ranges for class, daily and planner alerts.
    return 0x50000000 |
        ((scheduleId * 65537 + dateInt * 31 + _typeLecture) & 0x0fffffff);
  }

  static int _generateDailyId(DateTime date) {
    final dateInt = date.year * 10000 + date.month * 100 + date.day;
    return 0x60000000 | (dateInt + _typeDaily);
  }
}

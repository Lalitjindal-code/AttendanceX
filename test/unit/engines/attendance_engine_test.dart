import 'package:attendify/core/enums/attendance_status.dart';
import 'package:attendify/core/enums/gt_mode.dart';
import 'package:attendify/database/collections/attendance_collection.dart';
import 'package:attendify/database/collections/semester_collection.dart';
import 'package:attendify/engines/attendance_engine.dart';
import 'package:attendify/features/settings/models/app_settings.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('AttendanceEngine Tests', () {
    late AppSettings baseSettings;
    late Semester dummySemester;

    setUp(() {
      baseSettings = const AppSettings(
        themeMode: ThemeMode.system,
        defaultGoalPercentage: 75.0,
        medicalCountsAsPresent: false,
        gtMode: GtMode.exclude,
        notificationsEnabled: false,
        dailyReminderEnabled: false,
        dailyReminderTime: '20:00',
        lectureReminderMinutes: 10,
      );
      dummySemester = Semester()
        ..id = 1
        ..startDate = DateTime(2023, 1, 1)
        ..endDate = DateTime(2030, 1, 1);
    });

    Attendance createAttendance(AttendanceStatus status, {int subjectId = 1}) {
      return Attendance()
        ..subjectId = subjectId
        ..date = DateTime(2025, 6, 1)
        ..status = status;
    }

    test('calculateSubjectSummary with no attendance records', () {
      final summary = AttendanceEngine.calculateSubjectSummary(
        1,
        [],
        baseSettings,
        dummySemester,
      );
      expect(summary.effectiveTotal, 0);
      expect(summary.effectivePresent, 0);
      expect(summary.attendancePercentage, 0.0);
    });

    test('calculateSubjectSummary with 100% attendance', () {
      final records = [
        createAttendance(AttendanceStatus.present),
        createAttendance(AttendanceStatus.present),
      ];
      final summary = AttendanceEngine.calculateSubjectSummary(
        1,
        records,
        baseSettings,
        dummySemester,
      );

      expect(summary.effectiveTotal, 2);
      expect(summary.effectivePresent, 2);
      expect(summary.attendancePercentage, 100.0);
      expect(summary.totalPresentRecords, 2);
    });

    test('calculateSubjectSummary with 0% attendance', () {
      final records = [
        createAttendance(AttendanceStatus.absent),
        createAttendance(AttendanceStatus.absent),
      ];
      final summary = AttendanceEngine.calculateSubjectSummary(
        1,
        records,
        baseSettings,
        dummySemester,
      );

      expect(summary.effectiveTotal, 2);
      expect(summary.effectivePresent, 0);
      expect(summary.attendancePercentage, 0.0);
      expect(summary.totalAbsentRecords, 2);
    });

    test('calculateSubjectSummary safely ignores Holidays', () {
      final records = [
        createAttendance(AttendanceStatus.present),
        createAttendance(AttendanceStatus.holiday),
        createAttendance(AttendanceStatus.holiday),
      ];
      final summary = AttendanceEngine.calculateSubjectSummary(
        1,
        records,
        baseSettings,
        dummySemester,
      );

      expect(summary.effectiveTotal, 1);
      expect(summary.effectivePresent, 1);
      expect(summary.attendancePercentage, 100.0);
      expect(summary.totalHolidayRecords, 2);
    });

    test('calculateSubjectSummary safely ignores Pending', () {
      final records = [
        createAttendance(AttendanceStatus.present),
        createAttendance(AttendanceStatus.pending),
      ];
      final summary = AttendanceEngine.calculateSubjectSummary(
        1,
        records,
        baseSettings,
        dummySemester,
      );

      expect(summary.effectiveTotal, 1);
      expect(summary.effectivePresent, 1);
      expect(summary.attendancePercentage, 100.0);
      expect(summary.totalPendingRecords, 1);
    });

    group('Medical Rules', () {
      test('Medical Leave follows medicalCountsAsPresent setting', () {
        final settingsWithMedicalAsPresent = baseSettings.copyWith(
          medicalCountsAsPresent: true,
        );
        final settingsWithMedicalExcluded = baseSettings.copyWith(
          medicalCountsAsPresent: false,
        );
        final records = [createAttendance(AttendanceStatus.medical)];

        // Test with medicalCountsAsPresent = true
        final summary1 = AttendanceEngine.calculateSubjectSummary(
          1,
          records,
          settingsWithMedicalAsPresent,
          dummySemester,
        );
        expect(summary1.effectiveTotal, 1);
        expect(summary1.effectivePresent, 1);
        expect(summary1.attendancePercentage, 100.0);
        expect(summary1.totalMedicalRecords, 1);

        // Test with medicalCountsAsPresent = false
        final summary2 = AttendanceEngine.calculateSubjectSummary(
          1,
          records,
          settingsWithMedicalExcluded,
          dummySemester,
        );
        expect(summary2.effectiveTotal, 0);
        expect(summary2.effectivePresent, 0);
        expect(summary2.attendancePercentage, 0.0);
        expect(summary2.totalMedicalRecords, 1);
      });
    });

    group('GT Rules', () {
      test(
        'GT Leave follows gtMode setting',
        () {
          final records = [createAttendance(AttendanceStatus.gt)];

          for (final mode in GtMode.values) {
            final settings = baseSettings.copyWith(gtMode: mode);
            final summary = AttendanceEngine.calculateSubjectSummary(
              1,
              records,
              settings,
              dummySemester,
            );
            final expectedTotal = mode == GtMode.exclude ? 0 : 1;
            final expectedPresent = mode == GtMode.countAsPresent ? 1 : 0;
            expect(
              summary.effectiveTotal,
              expectedTotal,
              reason: 'Failed for mode: $mode',
            );
            expect(
              summary.effectivePresent,
              expectedPresent,
              reason: 'Failed for mode: $mode',
            );
            expect(summary.totalGTRecords, 1, reason: 'Failed for mode: $mode');
          }
        },
      );
    });

    test('Overall Summary calculates correctly across subjects', () {
      final records = [
        createAttendance(AttendanceStatus.present, subjectId: 1),
        createAttendance(AttendanceStatus.absent, subjectId: 2),
      ];
      final summary = AttendanceEngine.calculateOverallSummary(
        records,
        baseSettings,
        dummySemester,
      );

      expect(summary.effectiveTotal, 2);
      expect(summary.effectivePresent, 1);
      expect(summary.attendancePercentage, 50.0);
    });

    test('future-dated marks do not inflate today\'s percentage', () {
      final past = Attendance()
        ..subjectId = 1
        ..date = DateTime(2026, 1, 5)
        ..status = AttendanceStatus.absent;
      final future = Attendance()
        ..subjectId = 1
        ..date = DateTime(2026, 1, 20)
        ..status = AttendanceStatus.present;
      final summary = AttendanceEngine.calculateSubjectSummary(
        1,
        [past, future],
        baseSettings,
        dummySemester,
        today: DateTime(2026, 1, 10),
      );
      expect(summary.effectiveTotal, 1);
      expect(summary.effectivePresent, 0);
      expect(summary.attendancePercentage, 0.0);

      final overall = AttendanceEngine.calculateOverallSummary(
        [past, future],
        baseSettings,
        dummySemester,
        today: DateTime(2026, 1, 10),
      );
      expect(overall.effectiveTotal, 1);
      expect(overall.effectivePresent, 0);
    });
  });
}

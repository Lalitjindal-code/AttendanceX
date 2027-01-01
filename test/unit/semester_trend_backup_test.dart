import 'dart:io';

import 'package:attendify/core/enums/attendance_status.dart';
import 'package:attendify/core/enums/gt_mode.dart';
import 'package:attendify/core/models/app_settings.dart';
import 'package:attendify/database/collections/academic_task_collection.dart';
import 'package:attendify/database/collections/attendance_collection.dart';
import 'package:attendify/database/collections/attendance_history_collection.dart';
import 'package:attendify/database/collections/profile_collection.dart';
import 'package:attendify/database/collections/schedule_collection.dart';
import 'package:attendify/database/collections/semester_collection.dart';
import 'package:attendify/database/collections/subject_collection.dart';
import 'package:attendify/database/database_providers.dart';
import 'package:attendify/database/repositories/attendance_repository.dart';
import 'package:attendify/database/repositories/subject_repository.dart';
import 'package:attendify/features/analytics/widgets/attendance_trend_chart.dart';
import 'package:attendify/features/backup/utils/backup_reminder.dart';
import 'package:attendify/features/backup/widgets/backup_reminder_banner.dart';
import 'package:attendify/features/settings/providers/semester_provider.dart';
import 'package:attendify/features/settings/utils/semester_auto_advance.dart';
import 'package:attendify/features/settings/widgets/semester_auto_advance_dialog.dart';
import 'package:attendify/services/preferences_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:isar_community/isar.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/isar_test_core.dart';

Future<Isar> _openDb(String dir, String name) => Isar.open(
  [
    ProfileSchema,
    SemesterSchema,
    SubjectSchema,
    ScheduleSchema,
    AttendanceSchema,
    AttendanceHistorySchema,
    AcademicTaskSchema,
  ],
  directory: dir,
  name: name,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('SemesterAutoAdvance', () {
    test('computes Jan/Jul boundaries and batch 29 sem 3 -> 4', () {
      expect(
        SemesterAutoAdvance.computeExpectedSemester(
          batchYear: 29,
          now: DateTime(2026, 7, 1),
        ),
        3,
      );
      expect(
        SemesterAutoAdvance.computeExpectedSemester(
          batchYear: 29,
          now: DateTime(2027, 1, 1),
        ),
        4,
      );
      expect(
        SemesterAutoAdvance.computeExpectedSemester(
          currentSemesterNumber: 3,
          semesterStartDate: DateTime(2026, 7, 1),
          now: DateTime(2027, 1, 15),
        ),
        4,
      );
      expect(
        SemesterAutoAdvance.computeExpectedSemester(
          currentSemesterNumber: null,
          semesterStartDate: null,
          now: DateTime(2027, 1, 15),
        ),
        isNull,
      );
    });

    test('shouldPrompt respects expected > current and 7-day snooze', () {
      final now = DateTime(2027, 1, 1);
      expect(
        SemesterAutoAdvance.shouldPrompt(
          currentSemester: 3,
          expectedSemester: 4,
          now: now,
        ),
        isTrue,
      );
      expect(
        SemesterAutoAdvance.shouldPrompt(
          currentSemester: 4,
          expectedSemester: 4,
          now: now,
        ),
        isFalse,
      );
      expect(
        SemesterAutoAdvance.shouldPrompt(
          currentSemester: 3,
          expectedSemester: 4,
          snoozeUntil: now.add(const Duration(days: 3)),
          now: now,
        ),
        isFalse,
      );
      expect(
        SemesterAutoAdvance.shouldPrompt(
          currentSemester: 3,
          expectedSemester: 4,
          snoozeUntil: now.subtract(const Duration(hours: 1)),
          now: now,
        ),
        isTrue,
      );
    });

    testWidgets('dialog returns true on Switch and false on Abhi nahi', (
      tester,
    ) async {
      bool? choice;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: ElevatedButton(
                onPressed: () async {
                  choice = await showSemesterAutoAdvanceDialog(
                    context,
                    targetSemester: 4,
                  );
                },
                child: const Text('Prompt'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Prompt'));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Naya semester shuru ho gaya lagta hai — Semester 4 par switch karein?',
        ),
        findsOneWidget,
      );
      await tester.tap(find.text('Abhi nahi'));
      await tester.pumpAndSettle();
      expect(choice, isFalse);

      await tester.tap(find.text('Prompt'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Switch'));
      await tester.pumpAndSettle();
      expect(choice, isTrue);
    });
  });

  group('AttendanceTrendChart calculations', () {
    final semester = Semester()
      ..id = 1
      ..profileId = 1
      ..name = '3rd Semester'
      ..startDate = DateTime(2026, 7, 1);

    test('returns empty list when fewer than 2 weeks of data', () {
      final singleWeek = [
        Attendance()
          ..semesterId = 1
          ..subjectId = 1
          ..date = DateTime(2026, 10, 5)
          ..status = AttendanceStatus.present,
      ];
      expect(
        computeWeeklyTrendPoints(
          attendances: singleWeek,
          settings: const AppSettings(),
          semester: semester,
          today: DateTime(2026, 12, 31),
        ),
        isEmpty,
      );
    });

    test('respects Medical ON and GT Exclude from AttendanceEngine', () {
      final rows = [
        Attendance()
          ..semesterId = 1
          ..subjectId = 1
          ..date = DateTime(2026, 10, 5)
          ..status = AttendanceStatus.present,
        Attendance()
          ..semesterId = 1
          ..subjectId = 1
          ..date = DateTime(2026, 10, 6)
          ..status = AttendanceStatus.medical,
        Attendance()
          ..semesterId = 1
          ..subjectId = 1
          ..date = DateTime(2026, 10, 7)
          ..status = AttendanceStatus.gt,
        Attendance()
          ..semesterId = 1
          ..subjectId = 1
          ..date = DateTime(2026, 10, 12)
          ..status = AttendanceStatus.absent,
      ];

      final medOn = computeWeeklyTrendPoints(
        attendances: rows,
        settings: const AppSettings(
          medicalCountsAsPresent: true,
          gtMode: GtMode.exclude,
        ),
        semester: semester,
        today: DateTime(2026, 12, 31),
      );
      expect(medOn.length, 2);
      expect(medOn.first.effectivePresent, 2);
      expect(medOn.first.effectiveTotal, 2);
      expect(medOn.last.effectivePresent, 2);
      expect(medOn.last.effectiveTotal, 3);

      final medOff = computeWeeklyTrendPoints(
        attendances: rows,
        settings: const AppSettings(
          medicalCountsAsPresent: false,
          gtMode: GtMode.exclude,
        ),
        semester: semester,
        today: DateTime(2026, 12, 31),
      );
      expect(medOff.first.effectivePresent, 1);
      expect(medOff.first.effectiveTotal, 1);
      expect(medOff.last.effectivePresent, 1);
      expect(medOff.last.effectiveTotal, 2);
    });

    testWidgets('empty state shows message without crashing', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: AttendanceTrendCard(weeklyPoints: [], subjectStats: []),
          ),
        ),
      );
      expect(
        find.text(
          'Need at least 2 weeks of attendance data to show the trend.',
        ),
        findsOneWidget,
      );
    });
  });

  group('BackupReminderPolicy', () {
    test('handles due, not-due, 7-day initial grace, and snooze', () {
      final now = DateTime(2027, 1, 1);
      expect(
        BackupReminderPolicy.isDue(
          lastBackupDate: now.subtract(const Duration(days: 31)),
          now: now,
        ),
        isTrue,
      );
      expect(
        BackupReminderPolicy.isDue(
          lastBackupDate: now.subtract(const Duration(days: 10)),
          now: now,
        ),
        isFalse,
      );
      expect(
        BackupReminderPolicy.isDue(
          lastBackupDate: null,
          firstSeenAt: now.subtract(const Duration(days: 8)),
          now: now,
        ),
        isTrue,
      );
      expect(
        BackupReminderPolicy.isDue(
          lastBackupDate: null,
          firstSeenAt: now.subtract(const Duration(days: 3)),
          now: now,
        ),
        isFalse,
      );
      expect(
        BackupReminderPolicy.isDue(
          lastBackupDate: now.subtract(const Duration(days: 40)),
          snoozeUntil: now.add(const Duration(days: 4)),
          now: now,
        ),
        isFalse,
      );
    });

    testWidgets('banner renders message, Export, and Dismiss buttons', (
      tester,
    ) async {
      var exported = false;
      var dismissed = false;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: BackupReminderBanner(
              onExport: () => exported = true,
              onDismiss: () => dismissed = true,
            ),
          ),
        ),
      );
      expect(find.text('Backup le lo — data surakshit rahega'), findsOneWidget);
      await tester.tap(find.text('Export'));
      expect(exported, isTrue);
      await tester.tap(find.byTooltip('Dismiss'));
      expect(dismissed, isTrue);
    });
  });

  group('Persistence across DB restart', () {
    late String dbDir;

    setUpAll(() async {
      await initializeTestIsar();
      dbDir = await testIsarDirectory();
    });

    tearDownAll(() async {
      final dir = Directory(dbDir);
      if (await dir.exists()) {
        await dir.delete(recursive: true);
      }
    });

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      await PreferencesService.instance.initialize();
      await PreferencesService.instance.setInt(
        PreferencesService.keyActiveProfileId,
        1,
      );
    });

    test(
      'switch preserves old semester data archived and persists snooze',
      () async {
        var isar = await _openDb(dbDir, 'sem_advance_persist');
        await isar.writeTxn(() async {
          await isar.profiles.put(
            Profile()
              ..id = 1
              ..name = 'Lalit'
              ..isDefault = true,
          );
          await isar.semesters.put(
            Semester()
              ..id = 1
              ..profileId = 1
              ..name = '3rd Semester'
              ..startDate = DateTime(2026, 7, 1),
          );
        });
        await PreferencesService.instance.setInt(
          PreferencesService.keyActiveSemesterId,
          1,
        );
        await SubjectRepository(isar).create(
          Subject()
            ..semesterId = 1
            ..name = 'DSA'
            ..isActive = true,
        );
        await AttendanceRepository(isar).addManualAttendance(
          Attendance()
            ..semesterId = 1
            ..subjectId = 1
            ..date = DateTime(2026, 10, 1)
            ..status = AttendanceStatus.present,
        );

        final c1 = ProviderContainer(
          overrides: [isarProvider.overrideWithValue(isar)],
        );
        final sem4 = await c1
            .read(semesterStateProvider.notifier)
            .createNextSemester(
              name: '4th Semester',
              startDate: DateTime(2027, 1, 1),
            );
        final snooze = SemesterAutoAdvance.nextSnoozeUntil(
          now: DateTime(2027, 1, 1),
        );
        await PreferencesService.instance.setString(
          PreferencesService.keyBackupReminderSnoozeUntil,
          snooze.toIso8601String(),
        );
        c1.dispose();

        // Reopen DB to simulate restart.
        await isar.close();
        isar = await _openDb(dbDir, 'sem_advance_persist');
        addTearDown(() async {
          if (isar.isOpen) await isar.close();
        });
        final c2 = ProviderContainer(
          overrides: [isarProvider.overrideWithValue(isar)],
        );
        addTearDown(c2.dispose);

        expect(c2.read(semesterStateProvider)?.id, sem4!.id);
        // Old semester 3 data is untouched/archived, not deleted.
        final oldSubjects = await SubjectRepository(isar).watchAll(1).first;
        final oldAtt = await AttendanceRepository(isar).watchAll(1).first;
        expect(oldSubjects.length, 1);
        expect(oldAtt.length, 1);
        // New semester starts empty.
        final newSubjects = await SubjectRepository(
          isar,
        ).watchAll(sem4.id).first;
        expect(newSubjects, isEmpty);
        // Backup snooze survives restart.
        expect(
          PreferencesService.instance.getStringNullable(
            PreferencesService.keyBackupReminderSnoozeUntil,
          ),
          snooze.toIso8601String(),
        );
      },
    );
  });
}

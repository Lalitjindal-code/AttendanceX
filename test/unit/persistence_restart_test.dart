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
import 'package:attendify/engines/attendance_engine.dart';
import 'package:attendify/features/settings/providers/semester_provider.dart';
import 'package:attendify/features/settings/providers/settings_provider.dart';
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

  late String dbDir;
  var dbCounter = 0;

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
    'medical toggle, GT mode, theme, app lock, and branch survive DB restart',
    () async {
      final dbName = 'persist_settings_${dbCounter++}';
      var isar = await _openDb(dbDir, dbName);
      await isar.writeTxn(() async {
        await isar.profiles.put(
          Profile()
            ..id = 1
            ..name = 'Student'
            ..isDefault = true
            ..branch = 'CSE'
            ..defaultGoalPercentage = 75.0
            ..medicalCountsAsPresent = true
            ..gtMode = GtMode.exclude,
        );
      });

      final container1 = ProviderContainer(
        overrides: [isarProvider.overrideWithValue(isar)],
      );
      final s1 = container1.read(settingsProvider.notifier);
      await s1.updateMedicalPolicy(false);
      await s1.updateGtMode(GtMode.countAsAbsent);
      await s1.updateThemeMode(ThemeMode.light);
      await s1.updateIsAmoled(true);
      await s1.updateIsAppLockEnabled(true);
      await s1.updateProfile(branch: 'AIML', name: 'Updated Student');
      container1.dispose();

      // Simulate full app kill and restart.
      await isar.close();
      isar = await _openDb(dbDir, dbName);
      addTearDown(() async {
        if (isar.isOpen) await isar.close();
      });
      final container2 = ProviderContainer(
        overrides: [isarProvider.overrideWithValue(isar)],
      );
      addTearDown(container2.dispose);

      final reloaded = container2.read(settingsProvider);
      expect(reloaded.medicalCountsAsPresent, isFalse);
      expect(reloaded.gtMode, GtMode.countAsAbsent);
      expect(reloaded.themeMode, ThemeMode.light);
      expect(reloaded.isAmoled, isTrue);
      expect(reloaded.isAppLockEnabled, isTrue);

      final profile = await isar.profiles.get(1);
      expect(profile?.branch, 'AIML');
      expect(profile?.name, 'Updated Student');

      // Flip medical back ON and restart again.
      await container2
          .read(settingsProvider.notifier)
          .updateMedicalPolicy(true);
      container2.dispose();
      await isar.close();
      isar = await _openDb(dbDir, dbName);
      final container3 = ProviderContainer(
        overrides: [isarProvider.overrideWithValue(isar)],
      );
      addTearDown(container3.dispose);
      expect(container3.read(settingsProvider).medicalCountsAsPresent, isTrue);
    },
  );

  test(
    'overall % inclusion toggle survives DB restart without Done button',
    () async {
      final dbName = 'persist_inclusion_${dbCounter++}';
      var isar = await _openDb(dbDir, dbName);
      final subjectRepo1 = SubjectRepository(isar);
      final subject = Subject()
        ..semesterId = 1
        ..name = 'Operating Systems'
        ..isIncludedInOverall = true
        ..isActive = true;
      await subjectRepo1.create(subject);

      // Toggle immediately and close DB without any extra save step.
      subject.isIncludedInOverall = false;
      await subjectRepo1.update(subject);
      final id = subject.id;

      await isar.close();
      isar = await _openDb(dbDir, dbName);
      addTearDown(() async {
        if (isar.isOpen) await isar.close();
      });
      final reloaded = await SubjectRepository(isar).getById(id);
      expect(reloaded, isNotNull);
      expect(reloaded!.isIncludedInOverall, isFalse);
    },
  );

  test(
    'new semester creation, switch, and data separation survive restart',
    () async {
      final dbName = 'persist_semester_${dbCounter++}';
      var isar = await _openDb(dbDir, dbName);
      await isar.writeTxn(() async {
        await isar.profiles.put(
          Profile()
            ..id = 1
            ..name = 'Student'
            ..isDefault = true,
        );
        await isar.semesters.put(
          Semester()
            ..id = 1
            ..profileId = 1
            ..name = '1st Semester'
            ..startDate = DateTime(2026, 1, 1),
        );
      });
      await PreferencesService.instance.setInt(
        PreferencesService.keyActiveSemesterId,
        1,
      );

      final sem1Subject = Subject()
        ..semesterId = 1
        ..name = 'Sem 1 Maths'
        ..isActive = true;
      await SubjectRepository(isar).create(sem1Subject);

      final container1 = ProviderContainer(
        overrides: [isarProvider.overrideWithValue(isar)],
      );
      final sem2 = await container1
          .read(semesterStateProvider.notifier)
          .createNextSemester(
            name: '2nd Semester',
            startDate: DateTime(2026, 7, 1),
          );
      expect(sem2, isNotNull);
      final sem2Id = sem2!.id;
      final sem2Subject = Subject()
        ..semesterId = sem2Id
        ..name = 'Sem 2 Physics'
        ..isActive = true;
      await SubjectRepository(isar).create(sem2Subject);
      container1.dispose();

      // Restart DB + container.
      await isar.close();
      isar = await _openDb(dbDir, dbName);
      addTearDown(() async {
        if (isar.isOpen) await isar.close();
      });
      final container2 = ProviderContainer(
        overrides: [isarProvider.overrideWithValue(isar)],
      );
      addTearDown(container2.dispose);

      final activeSem = container2.read(semesterStateProvider);
      expect(activeSem?.id, sem2Id);
      expect(activeSem?.name, '2nd Semester');

      final sem1Subjects = await SubjectRepository(isar).watchAll(1).first;
      final sem2Subjects = await SubjectRepository(isar).watchAll(sem2Id).first;
      expect(sem1Subjects.map((s) => s.name), ['Sem 1 Maths']);
      expect(sem2Subjects.map((s) => s.name), ['Sem 2 Physics']);

      // Switch back to semester 1 and verify across another restart.
      final switched = await container2
          .read(semesterStateProvider.notifier)
          .setActiveSemester(1);
      expect(switched, isTrue);
      container2.dispose();
      await isar.close();
      isar = await _openDb(dbDir, dbName);
      final container3 = ProviderContainer(
        overrides: [isarProvider.overrideWithValue(isar)],
      );
      addTearDown(container3.dispose);
      expect(container3.read(semesterStateProvider)?.id, 1);
    },
  );

  test(
    'attendance mark (present/absent/medical/gt) survives DB restart',
    () async {
      final dbName = 'persist_attendance_${dbCounter++}';
      var isar = await _openDb(dbDir, dbName);
      final attRepo1 = AttendanceRepository(isar);
      final statuses = [
        AttendanceStatus.present,
        AttendanceStatus.absent,
        AttendanceStatus.medical,
        AttendanceStatus.gt,
      ];
      final savedIds = <int>[];
      for (var i = 0; i < statuses.length; i++) {
        final row = Attendance()
          ..semesterId = 1
          ..subjectId = 10
          ..date = DateTime(2026, 12, 10 + i)
          ..status = statuses[i];
        await attRepo1.addManualAttendance(row);
        savedIds.add(row.id);
      }

      await isar.close();
      isar = await _openDb(dbDir, dbName);
      addTearDown(() async {
        if (isar.isOpen) await isar.close();
      });
      final attRepo2 = AttendanceRepository(isar);
      for (var i = 0; i < savedIds.length; i++) {
        final reloaded = await attRepo2.getById(savedIds[i]);
        expect(reloaded, isNotNull);
        expect(reloaded!.status, statuses[i]);
      }
    },
  );

  group('Medical default ON migration', () {
    List<Attendance> build170Of202Records() {
      final date = DateTime(2026, 10, 1);
      final list = <Attendance>[];
      for (var i = 0; i < 63; i++) {
        list.add(
          Attendance()
            ..semesterId = 1
            ..subjectId = 1
            ..date = date
            ..status = AttendanceStatus.present,
        );
      }
      for (var i = 0; i < 32; i++) {
        list.add(
          Attendance()
            ..semesterId = 1
            ..subjectId = 1
            ..date = date
            ..status = AttendanceStatus.absent,
        );
      }
      for (var i = 0; i < 107; i++) {
        list.add(
          Attendance()
            ..semesterId = 1
            ..subjectId = 1
            ..date = date
            ..status = AttendanceStatus.medical,
        );
      }
      for (var i = 0; i < 2; i++) {
        list.add(
          Attendance()
            ..semesterId = 1
            ..subjectId = 1
            ..date = date
            ..status = AttendanceStatus.gt,
        );
      }
      return list;
    }

    test('fresh defaults compute 170/202 with GT excluded', () {
      const defaults = AppSettings();
      expect(defaults.medicalCountsAsPresent, isTrue);
      expect(defaults.gtMode, GtMode.exclude);
      expect(Profile().medicalCountsAsPresent, isTrue);
      expect(Profile().gtMode, GtMode.exclude);

      final sem = Semester()
        ..id = 1
        ..profileId = 1
        ..name = 'Sem 1'
        ..startDate = DateTime(2026, 7, 1);
      final summary = AttendanceEngine.calculateOverallSummary(
        build170Of202Records(),
        defaults,
        sem,
        today: DateTime(2026, 12, 31),
      );
      expect(summary.effectivePresent, 170);
      expect(summary.effectiveTotal, 202);
    });

    test(
      'old stored false migrates to true once, then user OFF stays off',
      () async {
        final dbName = 'persist_med_mig_${dbCounter++}';
        var isar = await _openDb(dbDir, dbName);
        await isar.writeTxn(() async {
          await isar.profiles.put(
            Profile()
              ..id = 1
              ..name = 'Legacy Student'
              ..isDefault = true
              ..medicalCountsAsPresent = false
              ..gtMode = GtMode.exclude,
          );
        });

        final sem = Semester()
          ..id = 1
          ..profileId = 1
          ..name = 'Sem 1'
          ..startDate = DateTime(2026, 7, 1);
        final records = build170Of202Records();

        // First launch after update: old false -> true once, persisted in Isar.
        final c1 = ProviderContainer(
          overrides: [isarProvider.overrideWithValue(isar)],
        );
        final s1 = c1.read(settingsProvider);
        expect(s1.medicalCountsAsPresent, isTrue);
        expect(s1.gtMode, GtMode.exclude);
        expect(
          PreferencesService.instance.getBool(
            PreferencesService.keyMedicalDefaultMigratedV1,
            defaultValue: false,
          ),
          isTrue,
        );
        final migratedSummary = AttendanceEngine.calculateOverallSummary(
          records,
          s1,
          sem,
          today: DateTime(2026, 12, 31),
        );
        expect(migratedSummary.effectivePresent, 170);
        expect(migratedSummary.effectiveTotal, 202);
        expect((await isar.profiles.get(1))?.medicalCountsAsPresent, isTrue);

        // User explicitly toggles Medical OFF after migration.
        await c1.read(settingsProvider.notifier).updateMedicalPolicy(false);
        c1.dispose();

        // Simulate restart: migration flag is set, so OFF must stay OFF (63/95).
        await isar.close();
        isar = await _openDb(dbDir, dbName);
        addTearDown(() async {
          if (isar.isOpen) await isar.close();
        });
        final c2 = ProviderContainer(
          overrides: [isarProvider.overrideWithValue(isar)],
        );
        addTearDown(c2.dispose);
        final s2 = c2.read(settingsProvider);
        expect(s2.medicalCountsAsPresent, isFalse);
        final offSummary = AttendanceEngine.calculateOverallSummary(
          records,
          s2,
          sem,
          today: DateTime(2026, 12, 31),
        );
        expect(offSummary.effectivePresent, 63);
        expect(offSummary.effectiveTotal, 95);
      },
    );
  });

  group('Medical default ON migration', () {
    List<Attendance> build170Of202Records() {
      final date = DateTime(2026, 10, 1);
      final list = <Attendance>[];
      for (var i = 0; i < 63; i++) {
        list.add(
          Attendance()
            ..semesterId = 1
            ..subjectId = 1
            ..date = date
            ..status = AttendanceStatus.present,
        );
      }
      for (var i = 0; i < 32; i++) {
        list.add(
          Attendance()
            ..semesterId = 1
            ..subjectId = 1
            ..date = date
            ..status = AttendanceStatus.absent,
        );
      }
      for (var i = 0; i < 107; i++) {
        list.add(
          Attendance()
            ..semesterId = 1
            ..subjectId = 1
            ..date = date
            ..status = AttendanceStatus.medical,
        );
      }
      for (var i = 0; i < 2; i++) {
        list.add(
          Attendance()
            ..semesterId = 1
            ..subjectId = 1
            ..date = date
            ..status = AttendanceStatus.gt,
        );
      }
      return list;
    }

    test('fresh defaults compute 170/202 with GT excluded', () {
      const defaults = AppSettings();
      expect(defaults.medicalCountsAsPresent, isTrue);
      expect(defaults.gtMode, GtMode.exclude);
      expect(Profile().medicalCountsAsPresent, isTrue);
      expect(Profile().gtMode, GtMode.exclude);

      final sem = Semester()
        ..id = 1
        ..profileId = 1
        ..name = 'Sem 1'
        ..startDate = DateTime(2026, 7, 1);
      final summary = AttendanceEngine.calculateOverallSummary(
        build170Of202Records(),
        defaults,
        sem,
        today: DateTime(2026, 12, 31),
      );
      expect(summary.effectivePresent, 170);
      expect(summary.effectiveTotal, 202);
    });

    test(
      'old stored false migrates to true once, then user OFF stays off',
      () async {
        final dbName = 'persist_med_mig_${dbCounter++}';
        var isar = await _openDb(dbDir, dbName);
        await isar.writeTxn(() async {
          await isar.profiles.put(
            Profile()
              ..id = 1
              ..name = 'Legacy Student'
              ..isDefault = true
              ..medicalCountsAsPresent = false
              ..gtMode = GtMode.exclude,
          );
        });

        final sem = Semester()
          ..id = 1
          ..profileId = 1
          ..name = 'Sem 1'
          ..startDate = DateTime(2026, 7, 1);
        final records = build170Of202Records();

        // First launch after update: old false -> true once, persisted in Isar.
        final c1 = ProviderContainer(
          overrides: [isarProvider.overrideWithValue(isar)],
        );
        final s1 = c1.read(settingsProvider);
        expect(s1.medicalCountsAsPresent, isTrue);
        expect(s1.gtMode, GtMode.exclude);
        expect(
          PreferencesService.instance.getBool(
            PreferencesService.keyMedicalDefaultMigratedV1,
            defaultValue: false,
          ),
          isTrue,
        );
        final migratedSummary = AttendanceEngine.calculateOverallSummary(
          records,
          s1,
          sem,
          today: DateTime(2026, 12, 31),
        );
        expect(migratedSummary.effectivePresent, 170);
        expect(migratedSummary.effectiveTotal, 202);
        expect((await isar.profiles.get(1))?.medicalCountsAsPresent, isTrue);

        // User explicitly toggles Medical OFF after migration.
        await c1.read(settingsProvider.notifier).updateMedicalPolicy(false);
        c1.dispose();

        // Simulate restart: migration flag is set, so OFF must stay OFF (63/95).
        await isar.close();
        isar = await _openDb(dbDir, dbName);
        addTearDown(() async {
          if (isar.isOpen) await isar.close();
        });
        final c2 = ProviderContainer(
          overrides: [isarProvider.overrideWithValue(isar)],
        );
        addTearDown(c2.dispose);
        final s2 = c2.read(settingsProvider);
        expect(s2.medicalCountsAsPresent, isFalse);
        final offSummary = AttendanceEngine.calculateOverallSummary(
          records,
          s2,
          sem,
          today: DateTime(2026, 12, 31),
        );
        expect(offSummary.effectivePresent, 63);
        expect(offSummary.effectiveTotal, 95);
      },
    );
  });
}

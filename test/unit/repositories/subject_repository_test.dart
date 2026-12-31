import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:isar_community/isar.dart';
import '../../helpers/isar_test_core.dart';

import 'package:attendify/core/errors/app_exception.dart';
import 'package:attendify/database/collections/attendance_collection.dart';
import 'package:attendify/database/collections/attendance_history_collection.dart';
import 'package:attendify/database/collections/schedule_collection.dart';
import 'package:attendify/database/collections/subject_collection.dart';
import 'package:attendify/core/enums/task_type.dart';
import 'package:attendify/database/collections/academic_task_collection.dart';
import 'package:attendify/database/repositories/subject_repository.dart';

void main() {
  late Isar isar;
  late SubjectRepository repository;
  late Directory tempDir;

  setUpAll(() async {
    await initializeTestIsar();
  });

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('isar_test');
    isar = await Isar.open([
      SubjectSchema,
      ScheduleSchema,
      AttendanceSchema,
      AttendanceHistorySchema,
      AcademicTaskSchema,
    ], directory: tempDir.path);
    repository = SubjectRepository(isar);
  });

  tearDown(() async {
    await isar.close(deleteFromDisk: true);
  });

  group('SubjectRepository CRUD', () {
    test(
      'Muted class and planner choices survive reopening the database',
      () async {
        final subject = Subject()..name = 'Math';
        await repository.create(subject);
        subject.classNotificationsEnabled = false;
        subject.plannerNotificationsEnabled = false;
        await repository.update(subject);
        await isar.close();
        isar = await Isar.open([
          SubjectSchema,
          ScheduleSchema,
          AttendanceSchema,
          AttendanceHistorySchema,
          AcademicTaskSchema,
        ], directory: tempDir.path);
        final saved = await SubjectRepository(isar).getById(subject.id);
        expect(saved!.classNotificationsEnabled, isFalse);
        expect(saved.plannerNotificationsEnabled, isFalse);
      },
    );
    test('creates a subject successfully', () async {
      final subject = Subject()
        ..name = 'Math'
        ..goalPercentage = 75.0;
      await repository.create(subject);

      final fetched = await repository.getById(subject.id);
      expect(fetched, isNotNull);
      expect(fetched!.name, 'Math');
    });

    test(
      'create rejects a preset ID instead of overwriting that subject',
      () async {
        final existing = Subject()
          ..name = 'Math'
          ..semesterId = 1;
        await repository.create(existing);

        final impostor = Subject()
          ..id = existing.id
          ..name = 'Physics'
          ..semesterId = 2;
        await expectLater(
          repository.create(impostor),
          throwsA(isA<ValidationException>()),
        );

        final fetched = await repository.getById(existing.id);
        expect(fetched!.name, 'Math');
        expect(fetched.semesterId, 1);
      },
    );

    test('throws DuplicateException on duplicate name', () async {
      final sub1 = Subject()..name = 'Math';
      final sub2 = Subject()..name = 'Math';

      await repository.create(sub1);
      expect(() => repository.create(sub2), throwsA(isA<DuplicateException>()));
    });

    test('updates a subject successfully', () async {
      final subject = Subject()..name = 'Math';
      await repository.create(subject);

      subject.name = 'Physics';
      await repository.update(subject);

      final fetched = await repository.getById(subject.id);
      expect(fetched!.name, 'Physics');
    });

    test(
      'throws DuplicateException when updating to an existing name',
      () async {
        final sub1 = Subject()..name = 'Math';
        final sub2 = Subject()..name = 'Physics';

        await repository.create(sub1);
        await repository.create(sub2);

        sub2.name = 'Math';
        expect(
          () => repository.update(sub2),
          throwsA(isA<DuplicateException>()),
        );
      },
    );
  });

  group('SubjectRepository Cascade Delete', () {
    test('getDeletionImpact returns correct counts', () async {
      final subject = Subject()..name = 'Math';
      await repository.create(subject);

      await isar.writeTxn(() async {
        await isar.schedules.put(
          Schedule()
            ..subjectId = subject.id
            ..startTime = '09:00'
            ..endTime = '10:00',
        );
        await isar.schedules.put(
          Schedule()
            ..subjectId = subject.id
            ..startTime = '11:00'
            ..endTime = '12:00',
        );
        await isar.attendances.put(
          Attendance()
            ..subjectId = subject.id
            ..date = DateTime.now(),
        );
        await isar.academicTasks.put(
          AcademicTask()
            ..subjectId = subject.id
            ..title = 'Homework 1'
            ..type = TaskType.assignment
            ..dueDate = DateTime.now(),
        );
      });

      final impact = await repository.getDeletionImpact(subject.id);
      expect(impact.schedulesCount, 2);
      expect(impact.attendancesCount, 1);
      expect(impact.historyCount, 0);
      expect(impact.tasksCount, 1);
      expect(impact.hasAnyData, true);
    });

    test('deletePermanently cascades and deletes everything', () async {
      final subject = Subject()..name = 'Math';
      await repository.create(subject);

      await isar.writeTxn(() async {
        await isar.schedules.put(
          Schedule()
            ..subjectId = subject.id
            ..startTime = '09:00'
            ..endTime = '10:00',
        );
        await isar.attendances.put(
          Attendance()
            ..subjectId = subject.id
            ..date = DateTime.now(),
        );
        await isar.academicTasks.put(
          AcademicTask()
            ..subjectId = subject.id
            ..title = 'Homework 1'
            ..type = TaskType.assignment
            ..dueDate = DateTime.now(),
        );
      });

      await repository.deletePermanently(subject.id);

      final impactAfter = await repository.getDeletionImpact(subject.id);
      expect(impactAfter.schedulesCount, 0);
      expect(impactAfter.attendancesCount, 0);
      expect(impactAfter.tasksCount, 0);

      final fetchedSubject = await repository.getById(subject.id);
      expect(fetchedSubject, isNull);
    });
  });
}

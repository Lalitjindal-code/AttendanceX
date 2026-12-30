import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:isar_community/isar.dart';
import '../../helpers/isar_test_core.dart';
import 'package:attendify/core/enums/task_type.dart';
import 'package:attendify/core/enums/task_status.dart';
import 'package:attendify/database/collections/academic_task_collection.dart';
import 'package:attendify/database/collections/subject_collection.dart';
import 'package:attendify/database/repositories/planner_repository.dart';

void main() {
  test(
    'Completion, reopening and stale task protection across semesters',
    () async {
      await initializeTestIsar();
      final dir = await Directory.systemTemp.createTemp('planner_repo_');
      final db = await Isar.open(
        [SubjectSchema, AcademicTaskSchema],
        directory: dir.path,
        name: 'planner_test',
      );
      addTearDown(() async {
        await db.close(deleteFromDisk: true);
        if (await dir.list().isEmpty) await dir.delete();
      });
      final repo = PlannerRepository(db);
      await db.writeTxn(
        () => db.subjects.put(
          Subject()
            ..id = 1
            ..name = 'Networks'
            ..semesterId = 1,
        ),
      );
      final task = AcademicTask()
        ..title = 'Read notes'
        ..subjectId = 1
        ..semesterId = 2
        ..type = TaskType.homework
        ..dueDate = DateTime(2026, 12, 7)
        ..notificationOffsets = [60, 1440];
      await expectLater(repo.upsertTask(task), throwsStateError);
      task.semesterId = 1;
      await repo.upsertTask(task);
      final stale = (await repo.getById(task.id))!;
      task.status = TaskStatus.completed;
      await repo.upsertTask(task);
      expect((await repo.getById(task.id))!.completedAt, isNotNull);
      await expectLater(repo.upsertTask(stale), throwsStateError);
      await expectLater(
        repo.deleteTask(task.id, semesterId: 1, expected: stale.updatedAt),
        throwsStateError,
      );
      task.status = TaskStatus.pending;
      await repo.upsertTask(task);
      final fresh = (await repo.getById(task.id))!;
      expect(fresh.completedAt, isNull);
      expect(fresh.notificationOffsets, [60, 1440]);
      await repo.deleteTask(task.id, semesterId: 1, expected: fresh.updatedAt);
      expect(await repo.getById(task.id), isNull);
      await expectLater(repo.upsertTask(fresh), throwsStateError);
    },
  );
}

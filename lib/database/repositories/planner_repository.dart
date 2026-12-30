import '../collections/subject_collection.dart';
import 'package:isar_community/isar.dart';
import '../collections/academic_task_collection.dart';
import '../../core/enums/task_status.dart';

class PlannerRepository {
  final Isar _isar;

  const PlannerRepository(this._isar);

  Future<void> upsertTask(AcademicTask task) async {
    await _isar.writeTxn(() async {
      final subject = await _isar.subjects.get(task.subjectId);
      if (subject == null ||
          subject.semesterId != task.semesterId ||
          !subject.isActive) {
        throw StateError('Subject unavailable');
      }
      if (task.id != Isar.autoIncrement) {
        final previous = await _isar.academicTasks.get(task.id);
        if (previous == null ||
            previous.semesterId != task.semesterId ||
            previous.updatedAt.millisecondsSinceEpoch !=
                task.updatedAt.millisecondsSinceEpoch) {
          throw StateError('Task changed');
        }
      }
      final now = DateTime.now();
      task.updatedAt =
          task.id != Isar.autoIncrement &&
              now.millisecondsSinceEpoch <=
                  task.updatedAt.millisecondsSinceEpoch
          ? task.updatedAt.add(const Duration(milliseconds: 1))
          : now;
      if (task.status == TaskStatus.completed && task.completedAt == null) {
        task.completedAt = DateTime.now();
      } else if (task.status != TaskStatus.completed) {
        task.completedAt = null;
      }
      await _isar.academicTasks.put(task);
    });
  }

  Future<void> deleteTask(
    int id, {
    required int semesterId,
    required DateTime expected,
  }) async {
    await _isar.writeTxn(() async {
      final row = await _isar.academicTasks.get(id);
      if (row == null ||
          row.semesterId != semesterId ||
          row.updatedAt.millisecondsSinceEpoch !=
              expected.millisecondsSinceEpoch) {
        throw StateError('Task unavailable');
      }
      await _isar.academicTasks.delete(id);
    });
  }

  Future<AcademicTask?> getById(int id) async {
    return await _isar.academicTasks.get(id);
  }

  Stream<List<AcademicTask>> watchAllTasks(int semesterId) {
    return _isar.academicTasks
        .filter()
        .semesterIdEqualTo(semesterId)
        .watch(fireImmediately: true);
  }
}

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:isar_community/isar.dart';
import '../database_providers.dart';
import '../collections/semester_collection.dart';
import '../collections/subject_collection.dart';
import '../collections/schedule_collection.dart';
import '../collections/attendance_collection.dart';
import '../collections/attendance_history_collection.dart';
import '../collections/academic_task_collection.dart';
import '../../core/errors/app_exception.dart';
import '../../services/preferences_service.dart';
import '../../core/utils/widget_refresh.dart';

final semesterRepositoryProvider = Provider((ref) {
  return SemesterRepository(ref.watch(isarProvider));
});

class SemesterRepository {
  final Isar _isar;

  SemesterRepository(this._isar);

  Future<int> upsertSemester(Semester semester) async {
    if (semester.name.trim().isEmpty) {
      throw const ValidationException('Semester name is required.');
    }
    if (semester.profileId <= 0) {
      throw const ValidationException('Semester must belong to a profile.');
    }
    if (semester.endDate != null &&
        semester.endDate!.isBefore(semester.startDate)) {
      throw const ValidationException(
        'Semester end date cannot be before its start date.',
      );
    }
    return _isar.writeTxn(() async {
      semester.updatedAt = DateTime.now();
      return _isar.semesters.put(semester);
    });
  }

  Future<void> deleteSemester(int semesterId) async {
    await _isar.writeTxn(() async {
      // Transactional delete of all semester-owned data
      await _isar.subjects.filter().semesterIdEqualTo(semesterId).deleteAll();
      await _isar.schedules.filter().semesterIdEqualTo(semesterId).deleteAll();
      await _isar.attendances
          .filter()
          .semesterIdEqualTo(semesterId)
          .deleteAll();
      await _isar.attendanceHistorys
          .filter()
          .semesterIdEqualTo(semesterId)
          .deleteAll();
      await _isar.academicTasks
          .filter()
          .semesterIdEqualTo(semesterId)
          .deleteAll();
      await _isar.semesters.delete(semesterId);
    });
    // Never leave the active-semester pointer aimed at a deleted row.
    try {
      final prefs = PreferencesService.instance;
      if (prefs.getInt(
            PreferencesService.keyActiveSemesterId,
            defaultValue: -1,
          ) ==
          semesterId) {
        await prefs.remove(PreferencesService.keyActiveSemesterId);
      }
    } catch (_) {
      // Prefs not initialized (tests) — pointer cleanup is best-effort.
    }
    WidgetRefresh.request();
  }

  Future<Semester?> getSemester(int id) async {
    return _isar.semesters.get(id);
  }

  Future<List<Semester>> getSemestersByProfile(int profileId) async {
    return _isar.semesters.filter().profileIdEqualTo(profileId).findAll();
  }

  Stream<List<Semester>> watchSemestersByProfile(int profileId) {
    return _isar.semesters
        .filter()
        .profileIdEqualTo(profileId)
        .watch(fireImmediately: true);
  }
}

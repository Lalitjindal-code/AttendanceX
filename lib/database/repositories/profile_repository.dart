import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:isar_community/isar.dart';
import '../../services/widget_service.dart';
import '../database_providers.dart';
import '../collections/academic_task_collection.dart';
import '../collections/attendance_collection.dart';
import '../collections/attendance_history_collection.dart';
import '../collections/profile_collection.dart';
import '../collections/schedule_collection.dart';
import '../collections/semester_collection.dart';
import '../collections/subject_collection.dart';

final profileRepositoryProvider = Provider((ref) {
  return ProfileRepository(ref.watch(isarProvider));
});

class ProfileRepository {
  final Isar _isar;

  ProfileRepository(this._isar);

  Future<int> upsertProfile(Profile profile) async {
    return _isar.writeTxn(() async {
      profile.updatedAt = DateTime.now();
      return _isar.profiles.put(profile);
    });
  }

  Future<void> deleteProfile(int id) async {
    await _isar.writeTxn(() async {
      final semesters = await _isar.semesters
          .filter()
          .profileIdEqualTo(id)
          .findAll();
      for (final semester in semesters) {
        final sid = semester.id;
        await _isar.subjects.filter().semesterIdEqualTo(sid).deleteAll();
        await _isar.schedules.filter().semesterIdEqualTo(sid).deleteAll();
        await _isar.attendances.filter().semesterIdEqualTo(sid).deleteAll();
        await _isar.attendanceHistorys
            .filter()
            .semesterIdEqualTo(sid)
            .deleteAll();
        await _isar.academicTasks.filter().semesterIdEqualTo(sid).deleteAll();
        await _isar.semesters.delete(sid);
      }
      await _isar.profiles.delete(id);
    });
    WidgetService.instance.updateWidget();
  }

  Future<Profile?> getProfile(int id) async {
    return _isar.profiles.get(id);
  }

  Future<List<Profile>> getAllProfiles() async {
    return _isar.profiles.where().findAll();
  }

  Stream<List<Profile>> watchAllProfiles() {
    return _isar.profiles.where().watch(fireImmediately: true);
  }

  Stream<Profile?> watchProfile(int id) {
    return _isar.profiles.watchObject(id, fireImmediately: true);
  }
}

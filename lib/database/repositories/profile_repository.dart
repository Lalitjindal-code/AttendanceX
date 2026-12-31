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
    if (!profile.defaultGoalPercentage.isFinite ||
        profile.defaultGoalPercentage < 1 ||
        profile.defaultGoalPercentage > 100) {
      throw ArgumentError.value(
        profile.defaultGoalPercentage,
        'defaultGoalPercentage',
        'Goal must be between 1 and 100',
      );
    }
    return _isar.writeTxn(() async {
      profile.updatedAt = DateTime.now();
      final id = await _isar.profiles.put(profile);
      if (profile.isDefault) {
        // Exactly one default profile.
        final others = await _isar.profiles
            .filter()
            .isDefaultEqualTo(true)
            .findAll();
        for (final other in others) {
          if (other.id != id) {
            other.isDefault = false;
            await _isar.profiles.put(other);
          }
        }
      }
      return id;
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

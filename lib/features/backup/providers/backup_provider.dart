import 'dart:io';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:intl/intl.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:isar_community/isar.dart';
import '../../../database/database_providers.dart';
import '../../../database/collections/academic_task_collection.dart';
import '../../../database/collections/attendance_collection.dart';
import '../../../database/collections/attendance_history_collection.dart';
import '../../../database/collections/schedule_collection.dart';
import '../../../database/collections/subject_collection.dart';
import '../../../database/collections/profile_collection.dart';
import '../../../database/collections/semester_collection.dart';
import '../../settings/providers/settings_provider.dart';
import '../engines/backup_engine.dart';
import '../models/backup_model.dart';
import '../repositories/local_storage_repository.dart';
import '../services/backup_restore_service.dart';

part 'backup_provider.g.dart';

@Riverpod(keepAlive: true)
class BackupController extends _$BackupController {
  late BackupRestoreService _restoreService;
  late BackupEngine _engine;

  @override
  double? build() {
    _engine = BackupEngine(LocalStorageRepository());
    final isar = ref.watch(isarProvider);
    final settings = ref.watch(settingsProvider.notifier);
    _restoreService = BackupRestoreService(isar, _engine, settings);
    return null; // null means idle, double means progress 0.0 - 1.0
  }

  Future<void> createBackup(String customPath) async {
    state = 0.0;
    try {
      final isar = ref.read(isarProvider);
      final profiles = await isar.profiles.where().findAll();
      final semesters = await isar.semesters.where().findAll();
      final subjects = await isar.subjects.where().findAll();
      final schedules = await isar.schedules.where().findAll();
      final attendances = await isar.attendances.where().findAll();
      final history = await isar.attendanceHistorys.where().findAll();
      final tasks = await isar.academicTasks.where().findAll();
      final currentSettings = ref.read(settingsProvider);

      await _engine.exportBackup(
        path: customPath,
        profiles: profiles,
        semesters: semesters,
        subjects: subjects,
        schedules: schedules,
        attendanceRecords: attendances,
        attendanceHistory: history,
        tasks: tasks,
        settings: currentSettings,
        appVersion: (await PackageInfo.fromPlatform())
            .version, // Standardize app version
        databaseVersion: 1,
        onProgress: (progress) {
          state = progress;
        },
      );
    } finally {
      state = null;
    }
  }

  Future<Uint8List> generateBackupBytes() async {
    state = 0.0;
    try {
      final isar = ref.read(isarProvider);
      final profiles = await isar.profiles.where().findAll();
      final semesters = await isar.semesters.where().findAll();
      final subjects = await isar.subjects.where().findAll();
      final schedules = await isar.schedules.where().findAll();
      final attendances = await isar.attendances.where().findAll();
      final history = await isar.attendanceHistorys.where().findAll();
      final tasks = await isar.academicTasks.where().findAll();
      final currentSettings = ref.read(settingsProvider);

      return await _engine.getBackupBytes(
        profiles: profiles,
        semesters: semesters,
        subjects: subjects,
        schedules: schedules,
        attendanceRecords: attendances,
        attendanceHistory: history,
        tasks: tasks,
        settings: currentSettings,
        appVersion: (await PackageInfo.fromPlatform())
            .version, // Standardize app version
        databaseVersion: 1,
        onProgress: (progress) {
          state = progress;
        },
      );
    } finally {
      state = null;
    }
  }

  Future<void> createJsonBackup(String customPath) async {
    state = 0.0;
    try {
      final isar = ref.read(isarProvider);
      final profiles = await isar.profiles.where().findAll();
      final semesters = await isar.semesters.where().findAll();
      final subjects = await isar.subjects.where().findAll();
      final schedules = await isar.schedules.where().findAll();
      final attendances = await isar.attendances.where().findAll();
      final history = await isar.attendanceHistorys.where().findAll();
      final tasks = await isar.academicTasks.where().findAll();
      final currentSettings = ref.read(settingsProvider);

      await _engine.exportJsonBackup(
        path: customPath,
        profiles: profiles,
        semesters: semesters,
        subjects: subjects,
        schedules: schedules,
        attendanceRecords: attendances,
        attendanceHistory: history,
        tasks: tasks,
        settings: currentSettings,
        appVersion: (await PackageInfo.fromPlatform())
            .version, // Standardize app version
        databaseVersion: 1,
        onProgress: (progress) {
          state = progress;
        },
      );
    } finally {
      state = null;
    }
  }

  Future<Uint8List> generateJsonBackupBytes() async {
    state = 0.0;
    try {
      final isar = ref.read(isarProvider);
      final profiles = await isar.profiles.where().findAll();
      final semesters = await isar.semesters.where().findAll();
      final subjects = await isar.subjects.where().findAll();
      final schedules = await isar.schedules.where().findAll();
      final attendances = await isar.attendances.where().findAll();
      final history = await isar.attendanceHistorys.where().findAll();
      final tasks = await isar.academicTasks.where().findAll();
      final currentSettings = ref.read(settingsProvider);

      return await _engine.getJsonBackupBytes(
        profiles: profiles,
        semesters: semesters,
        subjects: subjects,
        schedules: schedules,
        attendanceRecords: attendances,
        attendanceHistory: history,
        tasks: tasks,
        settings: currentSettings,
        appVersion: (await PackageInfo.fromPlatform())
            .version, // Standardize app version
        databaseVersion: 1,
        onProgress: (progress) {
          state = progress;
        },
      );
    } finally {
      state = null;
    }
  }

  Future<BackupMetadata> getPreview(String path) async {
    return await _engine.getRestorePreview(path);
  }

  Future<void> restoreBackup(String path) async {
    state = 0.0;
    try {
      await _restoreService.restoreBackup(
        path,
        onProgress: (progress) {
          state = progress;
        },
      );
    } finally {
      state = null;
    }
  }

  Future<bool> createAutoBackup() async {
    state = 0.0;
    try {
      final isar = ref.read(isarProvider);
      final profiles = await isar.profiles.where().findAll();
      final semesters = await isar.semesters.where().findAll();
      final subjects = await isar.subjects.where().findAll();
      final schedules = await isar.schedules.where().findAll();
      final attendances = await isar.attendances.where().findAll();
      final history = await isar.attendanceHistorys.where().findAll();
      final tasks = await isar.academicTasks.where().findAll();
      final currentSettings = ref.read(settingsProvider);

      final dir = await getApplicationDocumentsDirectory();
      final formatter = DateFormat('yyyy-MM-dd_HH-mm');
      final customPath =
          '${dir.path}/Attendify_${isar.name}_AutoBackup_${formatter.format(DateTime.now())}.atfy';

      await _engine.exportBackup(
        path: customPath,
        profiles: profiles,
        semesters: semesters,
        subjects: subjects,
        schedules: schedules,
        attendanceRecords: attendances,
        attendanceHistory: history,
        tasks: tasks,
        settings: currentSettings,
        appVersion: (await PackageInfo.fromPlatform())
            .version, // Standardize app version
        databaseVersion: 1,
        onProgress: (progress) {
          state = progress;
        },
      );

      await ref
          .read(settingsProvider.notifier)
          .updateLastBackupDate(DateTime.now());
      await _pruneAutoBackups(dir, isar.name, keep: 3);
      debugPrint('Auto backup created at: $customPath');
      return true;
    } catch (e) {
      debugPrint('Auto backup failed: $e');
      return false;
    } finally {
      state = null;
    }
  }

  Future<void> _pruneAutoBackups(
    Directory dir,
    String dbName, {
    required int keep,
  }) async {
    try {
      final prefix = 'Attendify_${dbName}_AutoBackup_';
      final files = await dir
          .list()
          .where(
            (entity) =>
                entity is File &&
                entity.uri.pathSegments.last.startsWith(prefix) &&
                entity.path.endsWith('.atfy'),
          )
          .cast<File>()
          .toList();
      if (files.length <= keep) return;
      files.sort((a, b) => b.path.compareTo(a.path));
      for (final old in files.skip(keep)) {
        await old.delete();
      }
    } catch (e) {
      debugPrint('Auto backup cleanup skipped: $e');
    }
  }
}

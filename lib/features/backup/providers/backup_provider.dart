import '../../../core/config/app_config.dart';
import 'dart:async';
import 'dart:io';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:intl/intl.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:isar_community/isar.dart';
import '../../../database/database_providers.dart';
import '../../../services/preferences_service.dart';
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
  final BackupEngine _engine = BackupEngine(LocalStorageRepository());

  @override
  double? build() {
    final isar = ref.watch(isarProvider);
    final settings = ref.watch(settingsProvider.notifier);
    _restoreService = BackupRestoreService(isar, _engine, settings);
    return null; // null means idle, double means progress 0.0 - 1.0
  }

  Future<void> _queue = Future.value();

  /// Serializes backup/restore operations: concurrent export + restore
  /// (or two restores) would interleave progress state and file/DB
  /// writes. Each operation now runs to completion before the next.
  Future<T> _serialized<T>(Future<T> Function() operation) {
    final run = _queue.then((_) => operation());
    _queue = run.then((_) {}, onError: (_) {});
    return run;
  }

  /// One read transaction for every collection, so a backup taken while
  /// another screen edits cannot contain orphaned rows.
  ({
    List<Profile> profiles,
    List<Semester> semesters,
    List<Subject> subjects,
    List<Schedule> schedules,
    List<Attendance> attendances,
    List<AttendanceHistory> history,
    List<AcademicTask> tasks,
  })
  _snapshot(Isar isar) => isar.txnSync(
    () => (
      profiles: isar.profiles.where().findAllSync(),
      semesters: isar.semesters.where().findAllSync(),
      subjects: isar.subjects.where().findAllSync(),
      schedules: isar.schedules.where().findAllSync(),
      attendances: isar.attendances.where().findAllSync(),
      history: isar.attendanceHistorys.where().findAllSync(),
      tasks: isar.academicTasks.where().findAllSync(),
    ),
  );

  int? get _activeProfileId =>
      PreferencesService.instance.containsKey(
        PreferencesService.keyActiveProfileId,
      )
      ? PreferencesService.instance.getInt(
          PreferencesService.keyActiveProfileId,
          defaultValue: 1,
        )
      : null;
  int? get _activeSemesterId =>
      PreferencesService.instance.containsKey(
        PreferencesService.keyActiveSemesterId,
      )
      ? PreferencesService.instance.getInt(
          PreferencesService.keyActiveSemesterId,
          defaultValue: 1,
        )
      : null;

  Future<void> createBackup(String customPath) =>
      _serialized(() => _createBackup(customPath));

  Future<void> _createBackup(String customPath) async {
    state = 0.0;
    try {
      final isar = ref.read(isarProvider);
      final (
        :profiles,
        :semesters,
        :subjects,
        :schedules,
        :attendances,
        :history,
        :tasks,
      ) = _snapshot(
        isar,
      );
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
        databaseVersion: AppConfig.databaseVersion,
        activeProfileId: _activeProfileId,
        activeSemesterId: _activeSemesterId,
        onProgress: (progress) {
          state = progress;
        },
      );
    } finally {
      state = null;
    }
  }

  Future<Uint8List> generateBackupBytes() => _serialized(_generateBackupBytes);

  Future<Uint8List> _generateBackupBytes() async {
    state = 0.0;
    try {
      final isar = ref.read(isarProvider);
      final (
        :profiles,
        :semesters,
        :subjects,
        :schedules,
        :attendances,
        :history,
        :tasks,
      ) = _snapshot(
        isar,
      );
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
        databaseVersion: AppConfig.databaseVersion,
        activeProfileId: _activeProfileId,
        activeSemesterId: _activeSemesterId,
        onProgress: (progress) {
          state = progress;
        },
      );
    } finally {
      state = null;
    }
  }

  Future<void> createJsonBackup(String customPath) =>
      _serialized(() => _createJsonBackup(customPath));

  Future<void> _createJsonBackup(String customPath) async {
    state = 0.0;
    try {
      final isar = ref.read(isarProvider);
      final (
        :profiles,
        :semesters,
        :subjects,
        :schedules,
        :attendances,
        :history,
        :tasks,
      ) = _snapshot(
        isar,
      );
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
        databaseVersion: AppConfig.databaseVersion,
        activeProfileId: _activeProfileId,
        activeSemesterId: _activeSemesterId,
        onProgress: (progress) {
          state = progress;
        },
      );
    } finally {
      state = null;
    }
  }

  Future<Uint8List> generateJsonBackupBytes() =>
      _serialized(_generateJsonBackupBytes);

  Future<Uint8List> _generateJsonBackupBytes() async {
    state = 0.0;
    try {
      final isar = ref.read(isarProvider);
      final (
        :profiles,
        :semesters,
        :subjects,
        :schedules,
        :attendances,
        :history,
        :tasks,
      ) = _snapshot(
        isar,
      );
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
        databaseVersion: AppConfig.databaseVersion,
        activeProfileId: _activeProfileId,
        activeSemesterId: _activeSemesterId,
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

  Future<void> restoreBackup(String path) =>
      _serialized(() => _restoreBackup(path));

  Future<void> _restoreBackup(String path) async {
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

  Future<bool> createAutoBackup() => _serialized(_createAutoBackup);

  Future<bool> _createAutoBackup() async {
    state = 0.0;
    try {
      final isar = ref.read(isarProvider);
      final (
        :profiles,
        :semesters,
        :subjects,
        :schedules,
        :attendances,
        :history,
        :tasks,
      ) = _snapshot(
        isar,
      );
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
        databaseVersion: AppConfig.databaseVersion,
        activeProfileId: _activeProfileId,
        activeSemesterId: _activeSemesterId,
        onProgress: (progress) {
          state = progress;
        },
      );

      await ref
          .read(settingsProvider.notifier)
          .updateLastBackupDate(DateTime.now());
      await PreferencesService.instance.remove(
        PreferencesService.keyBackupReminderSnoozeUntil,
      );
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

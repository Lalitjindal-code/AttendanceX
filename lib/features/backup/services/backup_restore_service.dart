import '../../../core/config/app_config.dart';
import '../../sync/services/firebase_sync_service.dart' show validateSnapshot;
import 'dart:io';
import 'package:isar_community/isar.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';
import '../engines/backup_engine.dart';
import '../repositories/local_storage_repository.dart';
import '../../../services/preferences_service.dart';
import '../../../services/widget_service.dart';
import 'package:attendify/core/models/app_settings.dart';
import '../../settings/providers/settings_provider.dart';
import '../../../database/collections/academic_task_collection.dart';
import '../../../database/collections/attendance_collection.dart';
import '../../../database/collections/attendance_history_collection.dart';
import '../../../database/collections/schedule_collection.dart';
import '../../../database/collections/subject_collection.dart';
import '../../../database/collections/profile_collection.dart';
import '../../../database/collections/semester_collection.dart';

class BackupRestoreService {
  BackupRestoreService(this.isar, this.engine, this.settingsNotifier);

  final Isar isar;
  final BackupEngine engine;
  final Settings settingsNotifier;

  /// Performs a safe, transactional restore of the backup file at [path].
  ///
  /// 1. Validates the backup
  /// 2. Creates a temporary backup of current state
  /// 3. Clears the database
  /// 4. Imports new data
  /// 5. On failure: rolls back from temporary backup and throws
  Future<void> restoreBackup(
    String path, {
    void Function(double)? onProgress,
  }) async {
    onProgress?.call(0.1);

    // 1. Validate & Parse
    final backupModel = await engine.parseAndValidateBackup(path);

    final payload = backupModel.toMap()['data'] as Map<String, dynamic>;
    validateSnapshot({
      ...payload,
      'attendances': payload['attendanceRecords'],
      'history': payload['attendanceHistory'],
    });
    onProgress?.call(0.3);

    // Snapshot prefs that restore mutates, so rollback can put them back
    // before settings are re-applied onto the (correct) active profile.
    final prefsSnapshot = PreferencesService.instance;
    final prevProfileId =
        prefsSnapshot.containsKey(PreferencesService.keyActiveProfileId)
        ? prefsSnapshot.getInt(
            PreferencesService.keyActiveProfileId,
            defaultValue: 1,
          )
        : null;
    final prevSemesterId =
        prefsSnapshot.containsKey(PreferencesService.keyActiveSemesterId)
        ? prefsSnapshot.getInt(
            PreferencesService.keyActiveSemesterId,
            defaultValue: 1,
          )
        : null;
    final prevSettings = settingsNotifier.currentSettings;
    // Validate settings before mutating anything: an out-of-range goal in
    // the backup must fail here, not after the DB has been replaced.
    final goal = backupModel.settings.defaultGoalPercentage;
    if (!goal.isFinite || goal < 1 || goal > 100) {
      throw Exception('Backup has an invalid attendance goal: $goal');
    }

    // 2. Create Temporary Backup
    final tempPath = await _createTemporaryBackup();

    onProgress?.call(0.5);

    // 3 & 4. Clear and Import inside Transaction
    try {
      await isar.writeTxn(() async {
        await isar.clear(); // Clear all collections

        await isar.profiles.putAll(backupModel.profiles);
        await isar.semesters.putAll(backupModel.semesters);
        await isar.subjects.putAll(backupModel.subjects);
        await isar.schedules.putAll(backupModel.schedules);
        await isar.attendances.putAll(backupModel.attendanceRecords);
        await isar.attendanceHistorys.putAll(backupModel.attendanceHistory);
        await isar.academicTasks.putAll(backupModel.tasks);
      });

      // Restore active profile/semester IDs if current IDs aren't in restored data
      final prefs = PreferencesService.instance;
      if (backupModel.profiles.isNotEmpty) {
        final currentProfileId = prefs.getInt(
          PreferencesService.keyActiveProfileId,
          defaultValue: 1,
        );
        final preferredProfileId = backupModel.metadata.activeProfileId;
        final activeProfile =
            preferredProfileId != null &&
                backupModel.profiles.any((p) => p.id == preferredProfileId)
            ? preferredProfileId
            : backupModel.profiles.any((p) => p.id == currentProfileId)
            ? currentProfileId
            : backupModel.profiles.first.id;
        await prefs.setInt(
          PreferencesService.keyActiveProfileId,
          activeProfile,
        );

        if (backupModel.semesters.isNotEmpty) {
          final currentSemesterId = prefs.getInt(
            PreferencesService.keyActiveSemesterId,
            defaultValue: 1,
          );
          final owned = backupModel.semesters
              .where((s) => s.profileId == activeProfile)
              .toList();
          final candidates = owned.isNotEmpty ? owned : backupModel.semesters;
          final preferredSemesterId = backupModel.metadata.activeSemesterId;
          final activeSemester =
              preferredSemesterId != null &&
                  candidates.any((s) => s.id == preferredSemesterId)
              ? preferredSemesterId
              : candidates.any((s) => s.id == currentSemesterId)
              ? currentSemesterId
              : candidates.first.id;
          await prefs.setInt(
            PreferencesService.keyActiveSemesterId,
            activeSemester,
          );
        }
      }

      // Restore Settings
      await _restoreSettings(backupModel.settings);
      await WidgetService.instance.updateWidget();

      onProgress?.call(1.0);
    } catch (e) {
      // ROLLBACK: DB first, then active-ID prefs, then settings (which
      // write onto the active profile), then widget refresh.
      try {
        await _rollback(tempPath, prevProfileId, prevSemesterId, prevSettings);
      } catch (rollbackError) {
        throw Exception(
          'Restore failed: $e. Rollback also failed: $rollbackError',
        );
      }
      throw Exception(
        'Restore failed. Successfully rolled back to previous state. Error: $e',
      );
    } finally {
      // Cleanup must never trigger a rollback of a successful restore.
      try {
        final tempFile = File(tempPath);
        if (await tempFile.exists()) await tempFile.delete();
      } catch (_) {}
    }
  }

  Future<String> _createTemporaryBackup() async {
    final tempDir = await getTemporaryDirectory();
    final tempPath = '${tempDir.path}/attendify_temp_backup.atfy';

    final profiles = await isar.profiles.where().findAll();
    final semesters = await isar.semesters.where().findAll();
    final subjects = await isar.subjects.where().findAll();
    final schedules = await isar.schedules.where().findAll();
    final attendances = await isar.attendances.where().findAll();
    final history = await isar.attendanceHistorys.where().findAll();
    final tasks = await isar.academicTasks.where().findAll();
    // Assuming settingsNotifier state represents current AppSettings
    final currentSettings = settingsNotifier.currentSettings;

    // We use a LocalStorageRepository explicitly for the temp backup
    final tempEngine = BackupEngine(LocalStorageRepository());

    await tempEngine.exportBackup(
      path: tempPath,
      profiles: profiles,
      semesters: semesters,
      subjects: subjects,
      schedules: schedules,
      attendanceRecords: attendances,
      attendanceHistory: history,
      tasks: tasks,
      settings: currentSettings,
      appVersion: (await PackageInfo.fromPlatform()).version,
      databaseVersion: AppConfig.databaseVersion,
      activeProfileId:
          PreferencesService.instance.containsKey(
            PreferencesService.keyActiveProfileId,
          )
          ? PreferencesService.instance.getInt(
              PreferencesService.keyActiveProfileId,
              defaultValue: 1,
            )
          : null,
      activeSemesterId:
          PreferencesService.instance.containsKey(
            PreferencesService.keyActiveSemesterId,
          )
          ? PreferencesService.instance.getInt(
              PreferencesService.keyActiveSemesterId,
              defaultValue: 1,
            )
          : null,
    );

    return tempPath;
  }

  Future<void> _rollback(
    String tempPath,
    int? prevProfileId,
    int? prevSemesterId,
    AppSettings prevSettings,
  ) async {
    final tempFile = File(tempPath);
    if (!await tempFile.exists()) return;

    final tempEngine = BackupEngine(LocalStorageRepository());
    final backupModel = await tempEngine.parseAndValidateBackup(tempPath);

    await isar.writeTxn(() async {
      await isar.clear();
      await isar.profiles.putAll(backupModel.profiles);
      await isar.semesters.putAll(backupModel.semesters);
      await isar.subjects.putAll(backupModel.subjects);
      await isar.schedules.putAll(backupModel.schedules);
      await isar.attendances.putAll(backupModel.attendanceRecords);
      await isar.attendanceHistorys.putAll(backupModel.attendanceHistory);
      await isar.academicTasks.putAll(backupModel.tasks);
    });

    final prefs = PreferencesService.instance;
    if (prevProfileId == null) {
      await prefs.remove(PreferencesService.keyActiveProfileId);
    } else {
      await prefs.setInt(PreferencesService.keyActiveProfileId, prevProfileId);
    }
    if (prevSemesterId == null) {
      await prefs.remove(PreferencesService.keyActiveSemesterId);
    } else {
      await prefs.setInt(
        PreferencesService.keyActiveSemesterId,
        prevSemesterId,
      );
    }
    await _restoreSettings(prevSettings);
    await WidgetService.instance.updateWidget();
  }

  Future<void> _restoreSettings(AppSettings settings) async {
    await settingsNotifier.updateThemeMode(settings.themeMode);
    await settingsNotifier.updateIsAmoled(settings.isAmoled);
    await settingsNotifier.updateDefaultGoal(settings.defaultGoalPercentage);
    await settingsNotifier.updateMedicalPolicy(settings.medicalCountsAsPresent);
    await settingsNotifier.updateGtMode(settings.gtMode);
    // Semester dates live on the Semester row (restored above), not in
    // settings; there is no settings-level date write to replay.
    await settingsNotifier.updateNotificationsEnabled(
      settings.notificationsEnabled,
    );
    await settingsNotifier.updateDailyReminderEnabled(
      settings.dailyReminderEnabled,
    );
    await settingsNotifier.updateDailyReminderTime(settings.dailyReminderTime);
    await settingsNotifier.updateLectureReminderMinutes(
      settings.lectureReminderMinutes,
    );
    await settingsNotifier.updateDefaultTaskReminderOffsets(
      settings.defaultTaskReminderOffsets,
    );
    await settingsNotifier.updateEnabledTaskTypes(settings.enabledTaskTypes);
  }
}

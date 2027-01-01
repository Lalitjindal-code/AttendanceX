import 'dart:async' show unawaited;
import 'package:flutter/material.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:isar_community/isar.dart';
import '../../../core/config/app_config.dart';
import '../../../core/enums/gt_mode.dart';
import '../../../services/preferences_service.dart';
import '../../../database/database_providers.dart';
import '../../../database/collections/profile_collection.dart';
import '../../../database/repositories/profile_repository.dart';
import 'package:attendify/core/models/app_settings.dart';
import '../../../services/widget_service.dart';

part 'settings_provider.g.dart';

/// Riverpod provider managing application settings state.
///
/// Reads from and writes to [PreferencesService] and Isar [Profile].
@Riverpod(keepAlive: true)
class Settings extends _$Settings {
  final PreferencesService _prefs = PreferencesService.instance;
  late Isar _isar;
  late Profile _activeProfile;

  @override
  AppSettings build() {
    _isar = ref.watch(isarProvider);
    return _loadSettings();
  }

  AppSettings get currentSettings => state;

  AppSettings _loadSettings() {
    final themeStr = _prefs.getString(
      PreferencesService.keyThemeMode,
      defaultValue: 'system',
    );
    final ThemeMode themeMode = switch (themeStr) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.system,
    };

    final lastBackupStr = _prefs.getStringNullable(
      PreferencesService.keyLastBackupDate,
    );
    final activeProfileId = _activeProfileId;

    final existing = _isar.profiles.getSync(activeProfileId);
    if (existing != null) {
      // One-time migration: previous builds defaulted medicalCountsAsPresent
      // to false while the engine ignored it. Reset stored false -> true once
      // so users keep their expected attendance count; afterwards respect any
      // explicit toggle.
      final migrated = _prefs.getBool(
        PreferencesService.keyMedicalDefaultMigratedV1,
        defaultValue: false,
      );
      if (!migrated) {
        if (!existing.medicalCountsAsPresent) {
          existing.medicalCountsAsPresent = true;
          existing.updatedAt = DateTime.now();
          _isar.writeTxnSync(() {
            _isar.profiles.putSync(existing);
          });
        }
        unawaited(
          _prefs.setBool(PreferencesService.keyMedicalDefaultMigratedV1, true),
        );
      }
      _activeProfile = existing;
    } else {
      final legacyGoal = _prefs.getDouble(
        PreferencesService.keyDefaultGoal,
        defaultValue: AppConfig.defaultGoalPercentage,
      );
      _activeProfile = Profile()
        ..id = activeProfileId
        ..name = ''
        ..isDefault = true
        ..defaultGoalPercentage = _sanitizeGoal(legacyGoal);
      if (!_prefs.getBool(
        PreferencesService.keyMedicalDefaultMigratedV1,
        defaultValue: false,
      )) {
        unawaited(
          _prefs.setBool(PreferencesService.keyMedicalDefaultMigratedV1, true),
        );
      }
    }

    final enabledTaskTypes = _prefs.getStringList(
      PreferencesService.keyEnabledTaskTypes,
      defaultValue: const [
        'assignment',
        'homework',
        'quiz',
        'labFile',
        'practical',
        'viva',
        'assessment',
        'midSem',
        'endSem',
        'project',
        'presentation',
        'seminar',
        'internship',
        'other',
      ],
    );

    return AppSettings(
      themeMode: themeMode,
      defaultGoalPercentage: _activeProfile.defaultGoalPercentage,
      medicalCountsAsPresent: _activeProfile.medicalCountsAsPresent,
      isOnboardingComplete: _prefs.getBool(
        PreferencesService.keyIsOnboardingComplete,
        defaultValue: false,
      ),
      gtMode: _activeProfile.gtMode,
      semesterStartDate: null, // Removed from AppSettings (now in Semester)
      semesterEndDate: null, // Removed from AppSettings (now in Semester)

      notificationsEnabled: _activeProfile.notificationsEnabled,
      dailyReminderEnabled: _activeProfile.dailyReminderEnabled,
      dailyReminderTime: _activeProfile.dailyReminderTime,
      lectureReminderMinutes: _activeProfile.lectureReminderMinutes,
      defaultTaskReminderOffsets: _activeProfile.defaultTaskReminderOffsets,
      isAmoled: _prefs.getBool(
        PreferencesService.keyIsAmoled,
        defaultValue: false,
      ),
      lastBackupDate: lastBackupStr != null
          ? DateTime.tryParse(lastBackupStr)
          : null,
      isAppLockEnabled: _prefs.getBool(
        PreferencesService.keyIsAppLockEnabled,
        defaultValue: false,
      ),
      enabledTaskTypes: enabledTaskTypes,
    );
  }

  int get _activeProfileId =>
      _prefs.getInt(PreferencesService.keyActiveProfileId, defaultValue: 1);

  Future<void> _profileQueue = Future.value();

  /// Serializes load-mutate-save profile updates so overlapping toggles
  /// cannot revert each other's fields.
  Future<void> _serialized(Future<void> Function() action) {
    final run = _profileQueue.then((_) => action());
    _profileQueue = run.catchError((_) {});
    return run;
  }

  double _sanitizeGoal(double value) {
    if (!value.isFinite) return AppConfig.defaultGoalPercentage;
    return value
        .clamp(AppConfig.minGoalPercentage, AppConfig.maxGoalPercentage)
        .toDouble();
  }

  /// Ensures we always mutate an initialized, up-to-date [Profile] row.
  Future<Profile> _loadOrCreateActiveProfile() async {
    final activeProfileId = _activeProfileId;
    final repo = ref.read(profileRepositoryProvider);
    var profile = await repo.getProfile(activeProfileId);
    if (profile == null) {
      final legacyGoal = _prefs.getDouble(
        PreferencesService.keyDefaultGoal,
        defaultValue: AppConfig.defaultGoalPercentage,
      );
      profile = Profile()
        ..id = activeProfileId
        ..name = ''
        ..isDefault = true
        ..defaultGoalPercentage = _sanitizeGoal(legacyGoal)
        ..medicalCountsAsPresent = _activeProfile.medicalCountsAsPresent
        ..gtMode = _activeProfile.gtMode
        ..notificationsEnabled = _activeProfile.notificationsEnabled
        ..dailyReminderEnabled = _activeProfile.dailyReminderEnabled
        ..dailyReminderTime = _activeProfile.dailyReminderTime
        ..lectureReminderMinutes = _activeProfile.lectureReminderMinutes
        ..defaultTaskReminderOffsets = List<int>.from(
          _activeProfile.defaultTaskReminderOffsets,
        )
        ..branch = _activeProfile.branch
        ..currentSemester = _activeProfile.currentSemester
        ..isCollegeEmail = _activeProfile.isCollegeEmail;
    }
    _activeProfile = profile;
    return profile;
  }

  Future<int> _saveActiveProfile(Profile profile) async {
    final savedId = await ref
        .read(profileRepositoryProvider)
        .upsertProfile(profile);
    profile.id = savedId;
    _activeProfile = profile;
    await _prefs.setInt(PreferencesService.keyActiveProfileId, savedId);
    return savedId;
  }

  Future<void> updateThemeMode(ThemeMode mode) async {
    await _prefs.setString(PreferencesService.keyThemeMode, mode.name);
    state = state.copyWith(themeMode: mode);
    unawaited(WidgetService.instance.updateWidget());
  }

  Future<void> updateDefaultGoal(double goal) => _serialized(() async {
    if (!goal.isFinite ||
        goal < AppConfig.minGoalPercentage ||
        goal > AppConfig.maxGoalPercentage) {
      throw ArgumentError.value(
        goal,
        'goal',
        'Attendance goal must be between '
            '${AppConfig.minGoalPercentage.toInt()}% and '
            '${AppConfig.maxGoalPercentage.toInt()}%.',
      );
    }
    final normalized = goal.toDouble();
    final profile = await _loadOrCreateActiveProfile();
    profile.defaultGoalPercentage = normalized;
    await _saveActiveProfile(profile);
    await _prefs.setDouble(PreferencesService.keyDefaultGoal, normalized);
    state = state.copyWith(defaultGoalPercentage: normalized);
    unawaited(WidgetService.instance.updateWidget());
  });

  Future<void> updateMedicalPolicy(bool countsAsPresent) =>
      _serialized(() async {
        final profile = await _loadOrCreateActiveProfile();
        profile.medicalCountsAsPresent = countsAsPresent;
        await _saveActiveProfile(profile);
        state = state.copyWith(medicalCountsAsPresent: countsAsPresent);
        unawaited(WidgetService.instance.updateWidget());
      });

  Future<void> updateGtMode(GtMode mode) => _serialized(() async {
    final profile = await _loadOrCreateActiveProfile();
    profile.gtMode = mode;
    await _saveActiveProfile(profile);
    state = state.copyWith(gtMode: mode);
    unawaited(WidgetService.instance.updateWidget());
  });

  Future<void> updateNotificationsEnabled(bool enabled) => _serialized(
    () async {
      final profile = await _loadOrCreateActiveProfile();
      profile.notificationsEnabled = enabled;
      await _saveActiveProfile(profile);
      await _prefs.setBool(PreferencesService.keyNotificationsEnabled, enabled);
      state = state.copyWith(notificationsEnabled: enabled);
    },
  );

  Future<void> updateDailyReminderEnabled(bool enabled) =>
      _serialized(() async {
        final profile = await _loadOrCreateActiveProfile();
        profile.dailyReminderEnabled = enabled;
        await _saveActiveProfile(profile);
        state = state.copyWith(dailyReminderEnabled: enabled);
      });

  Future<void> updateDailyReminderTime(String time) => _serialized(() async {
    // Reject impossible times instead of persisting e.g. 99:99, which
    // downstream parsers would silently drop or roll over.
    if (!RegExp(r'^(?:[01]\d|2[0-3]):[0-5]\d$').hasMatch(time)) {
      throw ArgumentError.value(time, 'time', 'Expected HH:mm (00:00-23:59)');
    }
    final profile = await _loadOrCreateActiveProfile();
    profile.dailyReminderTime = time;
    await _saveActiveProfile(profile);
    state = state.copyWith(dailyReminderTime: time);
  });

  Future<void> updateLectureReminderMinutes(int minutes) =>
      _serialized(() async {
        if (minutes < 0 || minutes > 1440) {
          throw ArgumentError.value(
            minutes,
            'minutes',
            'Lecture reminder must be within a day',
          );
        }
        final profile = await _loadOrCreateActiveProfile();
        profile.lectureReminderMinutes = minutes;
        await _saveActiveProfile(profile);
        state = state.copyWith(lectureReminderMinutes: minutes);
      });

  Future<void> updateDefaultTaskReminderOffsets(List<int> offsets) =>
      _serialized(() async {
        if (offsets.any((o) => o < 0 || o > 60 * 24 * 30)) {
          throw ArgumentError.value(
            offsets,
            'offsets',
            'Task reminder offsets must be within 30 days',
          );
        }
        final profile = await _loadOrCreateActiveProfile();
        profile.defaultTaskReminderOffsets = offsets;
        await _saveActiveProfile(profile);
        state = state.copyWith(defaultTaskReminderOffsets: offsets);
      });

  /// Toggle the AMOLED true-black theme.
  /// Only takes visual effect when [ThemeMode] is dark.
  Future<void> updateIsAmoled(bool isAmoled) async {
    await _prefs.setBool(PreferencesService.keyIsAmoled, isAmoled);
    state = state.copyWith(isAmoled: isAmoled);
    unawaited(WidgetService.instance.updateWidget());
  }

  Future<void> updateLastBackupDate(DateTime date) async {
    await _prefs.setString(
      PreferencesService.keyLastBackupDate,
      date.toIso8601String(),
    );
    state = state.copyWith(lastBackupDate: date);
  }

  Future<void> completeOnboarding() async {
    await _prefs.setBool(PreferencesService.keyIsOnboardingComplete, true);
    state = state.copyWith(isOnboardingComplete: true);
  }

  Future<void> updateIsAppLockEnabled(bool enabled) async {
    await _prefs.setBool(PreferencesService.keyIsAppLockEnabled, enabled);
    state = state.copyWith(isAppLockEnabled: enabled);
  }

  Future<void> setOnboardingStatus(bool isComplete) async {
    await _prefs.setBool(
      PreferencesService.keyIsOnboardingComplete,
      isComplete,
    );
    state = state.copyWith(isOnboardingComplete: isComplete);
  }

  List<String> getCustomBranches() {
    try {
      return _prefs.getStringList(
        PreferencesService.keyCustomBranches,
        defaultValue: const [],
      );
    } catch (_) {
      return const [];
    }
  }

  Future<void> addCustomBranch(String branch) async {
    final trimmed = branch.trim();
    if (trimmed.isEmpty) return;
    final current = List<String>.from(getCustomBranches());
    final exists = current.any((b) => b.toLowerCase() == trimmed.toLowerCase());
    if (!exists) {
      current.add(trimmed);
      await _prefs.setStringList(PreferencesService.keyCustomBranches, current);
      state = state.copyWith();
    }
  }

  Future<void> updateProfile({
    String? name,
    String? branch,
    String? currentSemester,
    bool? isCollegeEmail,
  }) => _serialized(() async {
    final profile = await _loadOrCreateActiveProfile();
    if (name != null) profile.name = name;
    if (branch != null) profile.branch = branch;
    if (currentSemester != null) {
      profile.currentSemester = currentSemester;
    }
    if (isCollegeEmail != null) {
      profile.isCollegeEmail = isCollegeEmail;
    }

    await _saveActiveProfile(profile);

    // We update state with a new AppSettings instance to trigger a rebuild
    // even though name/branch are not currently in AppSettings
    state = state.copyWith();
  });

  Future<void> updateEnabledTaskTypes(List<String> types) async {
    await _prefs.setStringList(PreferencesService.keyEnabledTaskTypes, types);
    state = state.copyWith(enabledTaskTypes: types);
  }
}

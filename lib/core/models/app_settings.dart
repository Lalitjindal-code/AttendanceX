import 'package:flutter/material.dart';
import '../config/app_config.dart';
import '../enums/gt_mode.dart';
import '../utils/map_coercion.dart';

/// Immutable model representing the current user configuration state.
@immutable
class AppSettings {
  const AppSettings({
    this.themeMode = ThemeMode.dark,
    this.isAmoled = true,
    this.defaultGoalPercentage = AppConfig.defaultGoalPercentage,
    this.medicalCountsAsPresent = true,
    this.isOnboardingComplete = false,
    this.gtMode = GtMode.exclude,
    this.semesterStartDate,
    this.semesterEndDate,
    this.notificationsEnabled = true,
    this.dailyReminderEnabled = true,
    this.dailyReminderTime = AppConfig.defaultDailyReminderTime,
    this.lectureReminderMinutes = AppConfig.defaultLectureReminderMinutes,
    this.defaultTaskReminderOffsets = const [60, 1440], // 1 hour, 1 day
    this.lastBackupDate,
    this.isAppLockEnabled = false,
    this.enabledTaskTypes = const [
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
  });

  final ThemeMode themeMode;

  /// Whether to use the AMOLED (true-black) dark theme.
  /// Only applies when [themeMode] is [ThemeMode.dark] or [ThemeMode.system] in dark.
  final bool isAmoled;

  final double defaultGoalPercentage;
  final bool medicalCountsAsPresent;
  final bool isOnboardingComplete;
  final GtMode gtMode;
  final DateTime? semesterStartDate;
  final DateTime? semesterEndDate;
  final bool notificationsEnabled;
  final bool dailyReminderEnabled;
  final String dailyReminderTime;
  final int lectureReminderMinutes;
  final List<int> defaultTaskReminderOffsets;
  final DateTime? lastBackupDate;
  final bool isAppLockEnabled;
  final List<String> enabledTaskTypes;

  static const _unset = Object();

  AppSettings copyWith({
    ThemeMode? themeMode,
    bool? isAmoled,
    double? defaultGoalPercentage,
    bool? medicalCountsAsPresent,
    bool? isOnboardingComplete,
    GtMode? gtMode,
    Object? semesterStartDate = _unset,
    Object? semesterEndDate = _unset,
    bool? notificationsEnabled,
    bool? dailyReminderEnabled,
    String? dailyReminderTime,
    int? lectureReminderMinutes,
    List<int>? defaultTaskReminderOffsets,
    Object? lastBackupDate = _unset,
    bool? isAppLockEnabled,
    List<String>? enabledTaskTypes,
  }) {
    return AppSettings(
      themeMode: themeMode ?? this.themeMode,
      isAmoled: isAmoled ?? this.isAmoled,
      defaultGoalPercentage:
          defaultGoalPercentage ?? this.defaultGoalPercentage,
      medicalCountsAsPresent:
          medicalCountsAsPresent ?? this.medicalCountsAsPresent,
      isOnboardingComplete: isOnboardingComplete ?? this.isOnboardingComplete,
      gtMode: gtMode ?? this.gtMode,
      semesterStartDate: identical(semesterStartDate, _unset)
          ? this.semesterStartDate
          : semesterStartDate as DateTime?,
      semesterEndDate: identical(semesterEndDate, _unset)
          ? this.semesterEndDate
          : semesterEndDate as DateTime?,
      notificationsEnabled: notificationsEnabled ?? this.notificationsEnabled,
      dailyReminderEnabled: dailyReminderEnabled ?? this.dailyReminderEnabled,
      dailyReminderTime: dailyReminderTime ?? this.dailyReminderTime,
      lectureReminderMinutes:
          lectureReminderMinutes ?? this.lectureReminderMinutes,
      defaultTaskReminderOffsets:
          defaultTaskReminderOffsets ?? this.defaultTaskReminderOffsets,
      lastBackupDate: identical(lastBackupDate, _unset)
          ? this.lastBackupDate
          : lastBackupDate as DateTime?,
      isAppLockEnabled: isAppLockEnabled ?? this.isAppLockEnabled,
      enabledTaskTypes: enabledTaskTypes ?? this.enabledTaskTypes,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'themeMode': themeMode.name,
      'isAmoled': isAmoled,
      'defaultGoalPercentage': defaultGoalPercentage,
      'medicalCountsAsPresent': medicalCountsAsPresent,
      'isOnboardingComplete': isOnboardingComplete,
      'gtMode': gtMode.key,
      'semesterStartDate': semesterStartDate?.millisecondsSinceEpoch,
      'semesterEndDate': semesterEndDate?.millisecondsSinceEpoch,
      'notificationsEnabled': notificationsEnabled,
      'dailyReminderEnabled': dailyReminderEnabled,
      'dailyReminderTime': dailyReminderTime,
      'lectureReminderMinutes': lectureReminderMinutes,
      'defaultTaskReminderOffsets': defaultTaskReminderOffsets,
      'lastBackupDate': lastBackupDate?.millisecondsSinceEpoch,
      'isAppLockEnabled': isAppLockEnabled,
      'enabledTaskTypes': enabledTaskTypes,
    };
  }

  static String _validTime(String value) =>
      RegExp(r'^(?:[01]\d|2[0-3]):[0-5]\d$').hasMatch(value)
      ? value
      : AppConfig.defaultDailyReminderTime;

  factory AppSettings.fromMap(Map<String, dynamic> map) {
    return AppSettings(
      themeMode: ThemeMode.values.firstWhere(
        (e) => e.name == map['themeMode'],
        orElse: () => ThemeMode.dark,
      ),
      isAmoled: mapBool(map, 'isAmoled', true),
      defaultGoalPercentage: mapDouble(
        map,
        'defaultGoalPercentage',
        AppConfig.defaultGoalPercentage,
      ),
      medicalCountsAsPresent: mapBool(map, 'medicalCountsAsPresent', true),
      isOnboardingComplete: mapBool(map, 'isOnboardingComplete', false),
      gtMode: GtMode.fromKey(mapString(map, 'gtMode', GtMode.exclude.key)),
      semesterStartDate: mapEpochOrNull(map, 'semesterStartDate'),
      semesterEndDate: mapEpochOrNull(map, 'semesterEndDate'),
      notificationsEnabled: mapBool(map, 'notificationsEnabled', true),
      dailyReminderEnabled: mapBool(map, 'dailyReminderEnabled', true),
      // Sanitize restored/imported values: an impossible time such as
      // 99:99 must not persist and silently disable reminders.
      dailyReminderTime: _validTime(
        mapString(map, 'dailyReminderTime', AppConfig.defaultDailyReminderTime),
      ),
      lectureReminderMinutes: mapInt(
        map,
        'lectureReminderMinutes',
        AppConfig.defaultLectureReminderMinutes,
      ).clamp(0, 1440),
      defaultTaskReminderOffsets: mapIntList(
        map,
        'defaultTaskReminderOffsets',
        fallback: [60, 1440],
      ).where((o) => o >= 0 && o <= 60 * 24 * 30).toList(),
      lastBackupDate: mapEpochOrNull(map, 'lastBackupDate'),
      isAppLockEnabled: mapBool(map, 'isAppLockEnabled', false),
      enabledTaskTypes: List<String>.from(
        map['enabledTaskTypes'] ??
            const [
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
      ),
    );
  }
}

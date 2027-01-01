import 'package:shared_preferences/shared_preferences.dart';

/// Singleton service wrapping [SharedPreferences].
///
/// Must be initialized via [initialize] before use. Provides synchronous
/// access to typed preferences.
class PreferencesService {
  PreferencesService._();

  static final PreferencesService _instance = PreferencesService._();
  static PreferencesService get instance => _instance;

  SharedPreferences? _prefs;
  String namespace = '';
  String _key(String key) => namespace + key;

  Future<void> initialize() async {
    _prefs = await SharedPreferences.getInstance();
  }

  SharedPreferences get prefs {
    final prefs = _prefs;
    if (prefs == null) {
      throw StateError(
        'PreferencesService.initialize() must be called before accessing prefs.',
      );
    }
    return prefs;
  }

  // ── Keys ──────────────────────────────────────────────────────────────────────
  static const String keyThemeMode = 'theme_mode';
  static const String keyDefaultGoal = 'default_goal_percentage';
  static const String keyMedicalCountsAsPresent = 'medical_counts_as_present';
  static const String keyMedicalDefaultMigratedV1 =
      'medical_default_migrated_v1';
  static const String keyGtMode = 'gt_mode';
  static const String keySemesterStart = 'semester_start_date';
  static const String keySemesterEnd = 'semester_end_date';
  static const String keyNotificationsEnabled = 'notifications_enabled';
  static const String keyDailyReminderEnabled = 'daily_reminder_enabled';
  static const String keyDailyReminderTime = 'daily_reminder_time';
  static const String keyLectureReminderMinutes = 'lecture_reminder_minutes';
  static const String keyPlannerReminderTime = 'planner_reminder_time';
  static const String keyDefaultTaskReminderOffsets =
      'default_task_reminder_offsets';
  static const String keyIsAmoled = 'is_amoled';
  static const String keyLastBackupDate = 'last_backup_date';
  static const String keyIsOnboardingComplete = 'is_onboarding_complete';
  static const String keyIsAppLockEnabled = 'is_app_lock_enabled';
  static const String keyHasShownDashboardTutorial =
      'has_shown_dashboard_tutorial';
  static const String keyHasShownSubjectsTutorial =
      'has_shown_subjects_tutorial';
  static const String keyHasShownPlannerTutorial = 'has_shown_planner_tutorial';
  static const String keyHasShownScheduleTutorial =
      'has_shown_schedule_tutorial';
  static const String keyHasShownMoreTutorial = 'has_shown_more_tutorial';
  static const String keyHasShownAnalyticsTutorial =
      'has_shown_analytics_tutorial';
  static const String keyHasShownCalendarTutorial =
      'has_shown_calendar_tutorial';
  static const String keyHasShownFeedbackTutorial =
      'has_shown_feedback_tutorial';
  static const String keyHasShownBottomNavTutorial =
      'has_shown_bottom_nav_tutorial';
  static const String keyHasShownSettingsTutorial =
      'has_shown_settings_tutorial';
  static const String keyTutorialsMigrated = 'tutorials_migrated';
  static const String keyLastSeenAppVersion = 'last_seen_app_version';
  static const String keyActiveProfileId = 'active_profile_id';
  static const String keyActiveSemesterId = 'active_semester_id';
  static const String keyEnabledTaskTypes = 'enabled_task_types';
  static const String keyCustomBranches = 'custom_branches';
  static const String keySemesterAdvanceSnoozeUntil =
      'semester_advance_snooze_until';
  static const String keyFirstSeenAt = 'first_seen_at';
  static const String keyBackupReminderSnoozeUntil =
      'backup_reminder_snooze_until';

  // Ad-related keys
  static const String keyAdFreeUntil = 'ad_free_until';
  static const String keyLastInterstitialTime = 'last_interstitial_time';

  // ── Contains ──────────────────────────────────────────────────────────────────
  bool containsKey(String key) => prefs.containsKey(_key(key));

  // ── Getters ───────────────────────────────────────────────────────────────────
  String getString(String key, {required String defaultValue}) {
    return prefs.getString(_key(key)) ?? defaultValue;
  }

  String? getStringNullable(String key) {
    return prefs.getString(_key(key));
  }

  bool getBool(String key, {required bool defaultValue}) {
    return prefs.getBool(_key(key)) ?? defaultValue;
  }

  double getDouble(String key, {required double defaultValue}) {
    return prefs.getDouble(_key(key)) ?? defaultValue;
  }

  int getInt(String key, {required int defaultValue}) {
    return prefs.getInt(_key(key)) ?? defaultValue;
  }

  List<String> getStringList(String key, {required List<String> defaultValue}) {
    return prefs.getStringList(_key(key)) ?? defaultValue;
  }

  // ── Setters ───────────────────────────────────────────────────────────────────
  Future<void> setString(String key, String value) =>
      prefs.setString(_key(key), value);
  Future<void> setBool(String key, bool value) =>
      prefs.setBool(_key(key), value);
  Future<void> setDouble(String key, double value) =>
      prefs.setDouble(_key(key), value);
  Future<void> setInt(String key, int value) => prefs.setInt(_key(key), value);
  Future<void> setStringList(String key, List<String> value) =>
      prefs.setStringList(_key(key), value);
  Future<void> remove(String key) => prefs.remove(_key(key));
}

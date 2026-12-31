import 'dart:convert';
import 'dart:io' show Platform;
import 'dart:ui' show PlatformDispatcher, Brightness;
import 'package:flutter/foundation.dart' show debugPrint, kDebugMode, kIsWeb;

import 'package:home_widget/home_widget.dart';
import 'package:isar_community/isar.dart';
import 'preferences_service.dart';

import '../core/enums/attendance_status.dart';
import '../database/collections/attendance_collection.dart';
import '../database/collections/profile_collection.dart';
import '../database/collections/schedule_collection.dart';
import '../database/collections/semester_collection.dart';
import '../database/collections/subject_collection.dart';
import '../database/isar_service.dart';
import '../database/repositories/attendance_repository.dart';
import '../engines/attendance_engine.dart';
import '../core/utils/widget_refresh.dart';
import 'package:attendify/core/models/app_settings.dart';

Future<bool> _initBackgroundSession() async {
  if (!kDebugMode) debugPrint = (message, {wrapWidth}) {};
  WidgetRefresh.onDataChanged = () {
    WidgetService.instance.updateWidget();
  };
  await PreferencesService.instance.initialize();
  final store = PreferencesService.instance;
  await store.prefs.reload();
  if (!store.prefs.containsKey('session_uid')) return false;
  store.namespace = store.prefs.getString('session_namespace') ?? '';
  final name = store.prefs.getString('session_store');
  if (name == null) return false;
  await IsarService.instance.initialize(name: name);
  await WidgetService.instance.initialize();
  return true;
}

@pragma('vm:entry-point')
Future<void> widgetInteractiveCallback(Uri? uri) async {
  if (uri == null) return;
  if (uri.host == 'refresh') {
    if (!await _initBackgroundSession()) return;
    await WidgetService.instance.updateWidget();
    return;
  }
  if (uri.host == 'mark') {
    final scheduleId = int.tryParse(uri.queryParameters['scheduleId'] ?? '');
    final statusParam = uri.queryParameters['status'];
    final status = switch (statusParam) {
      'present' => AttendanceStatus.present,
      'absent' => AttendanceStatus.absent,
      _ => null,
    };
    if (scheduleId == null || status == null) return;
    if (!await _initBackgroundSession()) return;

    final isar = IsarService.instance.isar;
    final activeSemesterId = PreferencesService.instance.getInt(
      PreferencesService.keyActiveSemesterId,
      defaultValue: 1,
    );
    final schedule = await isar.schedules.get(scheduleId);
    final now = DateTime.now();
    final lockEnabled = PreferencesService.instance.getBool(
      PreferencesService.keyIsAppLockEnabled,
      defaultValue: false,
    );
    int? startMinutes;
    if (schedule != null) {
      final parts = schedule.startTime.split(':');
      if (parts.length == 2) {
        final h = int.tryParse(parts[0]);
        final m = int.tryParse(parts[1]);
        if (h != null && m != null) startMinutes = h * 60 + m;
      }
    }
    final nowMinutes = now.hour * 60 + now.minute;
    if (lockEnabled ||
        schedule == null ||
        schedule.semesterId != activeSemesterId ||
        schedule.dayOfWeek != now.weekday ||
        startMinutes == null ||
        nowMinutes < startMinutes - 30) {
      await WidgetService.instance.updateWidget();
      return;
    }

    final attendance = Attendance()
      ..semesterId = activeSemesterId
      ..scheduleId = schedule.id
      ..subjectId = schedule.subjectId
      ..date = DateTime.utc(now.year, now.month, now.day)
      ..status = status;

    await AttendanceRepository(isar).upsertAttendance(attendance);
    await WidgetService.instance.updateWidget();
  }
}

/// Key used by both Flutter and Kotlin to identify the widget data entry.
const String _kWidgetDataKey = 'attendify_widget_data';

/// App group identifier required by [HomeWidget] on iOS.
/// On Android this value is unused but still required by the API.
const String _kAppGroupId = 'group.com.lalitjindal.attendify';

/// Android widget provider class name (used by [HomeWidget.updateWidget]).
const String _kAndroidWidgetName =
    'com.lalitjindal.attendify.widget.AttendifyWidgetReceiver';

/// Singleton service that pushes schedule data to the home screen widget.
///
/// Call [updateWidget] whenever schedule, subject, or attendance data changes.
class WidgetService {
  WidgetService._();
  static final WidgetService instance = WidgetService._();

  /// Clears widget data, serialized behind any in-flight refresh so a
  /// stale account payload can never land after the clear (session switch).
  Future<void> clear() {
    if (kIsWeb || Platform.isWindows) return Future.value();
    final run = _tail.then((_) async {
      await HomeWidget.saveWidgetData<String>(_kWidgetDataKey, null);
      await HomeWidget.updateWidget(qualifiedAndroidName: _kAndroidWidgetName);
    });
    _tail = run.catchError((_) {});
    return run;
  }

  bool _initialized = false;
  Future<void>? _initializing;

  /// Must be called once (e.g., in [main]) before [updateWidget].
  Future<void> initialize() {
    if (!kIsWeb && Platform.isWindows) return Future.value();
    if (_initialized) return Future.value();
    return _initializing ??= () async {
      try {
        await HomeWidget.setAppGroupId(_kAppGroupId);
        _initialized = true;
      } finally {
        _initializing = null;
      }
    }();
  }

  /// Reads today's schedule + subjects + attendance from Isar and pushes
  /// the serialized JSON to SharedPreferences so the Glance widget can render.
  Future<void> _tail = Future.value();
  bool _refreshRunning = false;
  bool _refreshDirty = false;

  Future<void> updateWidget() {
    if (!kIsWeb && Platform.isWindows) return Future.value();
    // Coalesce bursts: one running refresh plus at most one trailing run,
    // instead of queueing a full-semester scan per repository write.
    if (_refreshRunning) {
      _refreshDirty = true;
      return _tail;
    }
    _refreshRunning = true;
    final run = _tail.then((_) async {
      try {
        do {
          _refreshDirty = false;
          await _updateWidgetNow();
        } while (_refreshDirty);
      } finally {
        _refreshRunning = false;
      }
    });
    _tail = run.catchError((_) {});
    return run;
  }

  static String percentText(double value, double goal) {
    var shown = value;
    if (value < goal && double.parse(value.toStringAsFixed(1)) >= goal) {
      shown = (value * 10).floor() / 10;
    }
    return shown.toStringAsFixed(1);
  }

  Future<void> _updateWidgetNow() async {
    try {
      final account = PreferencesService.instance.prefs.getString(
        'session_uid',
      );
      if (account == null) return;
      final isar = IsarService.instance.isar;
      final now = DateTime.now();
      final todayWeekday = now.weekday; // 1=Mon … 7=Sun

      final activeSemesterId = PreferencesService.instance.getInt(
        PreferencesService.keyActiveSemesterId,
        defaultValue: 1,
      );
      final activeProfileId = PreferencesService.instance.getInt(
        PreferencesService.keyActiveProfileId,
        defaultValue: 1,
      );

      final activeSemester = await isar.semesters.get(activeSemesterId);
      final activeProfile = await isar.profiles.get(activeProfileId);
      final double overallGoal = activeProfile?.defaultGoalPercentage ?? 75.0;

      // Fetch ALL schedule slots for the entire week
      final schedules = await isar.schedules
          .filter()
          .semesterIdEqualTo(activeSemesterId)
          .sortByStartTime()
          .findAll();

      // Fetch all active subjects (for name + color lookup)
      final subjects = await isar.subjects
          .filter()
          .semesterIdEqualTo(activeSemesterId)
          .isActiveEqualTo(true)
          .findAll();

      // Fetch attendance records scoped to active semester boundaries
      final rawAttendances = await isar.attendances
          .filter()
          .semesterIdEqualTo(activeSemesterId)
          .findAll();
      final allAttendances = activeSemester == null
          ? rawAttendances
          : rawAttendances
                .where(
                  (a) =>
                      AttendanceEngine.isWithinSemester(a.date, activeSemester),
                )
                .toList();

      final todayAttendances = allAttendances
          .where(
            (a) =>
                a.date.year == now.year &&
                a.date.month == now.month &&
                a.date.day == now.day,
          )
          .toList();

      // Build per-subject attendance percentages with the same
      // Medical/GT policy and future-mark exclusion as the app engine.
      final Map<int, double> subjectPercentages = {};
      final Map<int, bool> subjectHasData = {};
      final settings = AppSettings(
        medicalCountsAsPresent: activeProfile?.medicalCountsAsPresent ?? true,
        gtMode: activeProfile?.gtMode ?? const AppSettings().gtMode,
      );
      var totalPresentAll = 0;
      var totalLecturesAll = 0;
      final attendancesBySubject = <int, List<Attendance>>{};
      for (final a in allAttendances) {
        attendancesBySubject.putIfAbsent(a.subjectId, () => []).add(a);
      }
      for (final subject in subjects) {
        if (activeSemester == null) {
          subjectHasData[subject.id] = false;
          subjectPercentages[subject.id] = 0;
          continue;
        }
        final summary = AttendanceEngine.calculateSubjectSummary(
          subject.id,
          attendancesBySubject[subject.id] ?? const [],
          settings,
          activeSemester,
          today: now,
        );
        if (subject.isIncludedInOverall) {
          totalLecturesAll += summary.effectiveTotal;
          totalPresentAll += summary.effectivePresent;
        }
        subjectHasData[subject.id] = summary.effectiveTotal > 0;
        subjectPercentages[subject.id] = summary.effectiveTotal == 0
            ? 0.0
            : summary.effectivePresent / summary.effectiveTotal * 100.0;
      }

      final hasAttendanceData = totalLecturesAll > 0;
      final overallAttendance = !hasAttendanceData
          ? 0.0
          : (totalPresentAll / totalLecturesAll) * 100.0;

      // Build the card list
      final List<Map<String, dynamic>> cards = [];
      for (final schedule in schedules) {
        final subject = subjects.firstWhereOrNull(
          (s) => s.id == schedule.subjectId,
        );
        if (subject == null) continue;

        final attendanceForSlot = todayAttendances.firstWhereOrNull(
          (a) => a.scheduleId == schedule.id,
        );

        cards.add({
          'scheduleId': schedule.id,
          'dayOfWeek': schedule.dayOfWeek, // 1=Mon .. 7=Sun
          'subjectName': subject.name,
          'subjectColor': subject.colorValue,
          'startTime': schedule.startTime,
          'endTime': schedule.endTime,
          'room': schedule.room,
          'faculty': schedule.facultyOverride ?? subject.facultyName,
          'type': schedule.type.name,
          'attendanceStatus': (schedule.dayOfWeek == todayWeekday)
              ? (attendanceForSlot?.status.name ?? 'pending')
              : 'pending',
          'hasSubjectData': subjectHasData[subject.id] ?? false,
          'attendancePercent': percentText(
            subjectPercentages[subject.id] ?? 0.0,
            subject.goalPercentage,
          ),
          'goalPercent': subject.goalPercentage.toStringAsFixed(1),
        });
      }

      final prefs = PreferencesService.instance;
      final isAmoled = prefs.getBool(
        PreferencesService.keyIsAmoled,
        defaultValue: true,
      );
      final themeStr = prefs.getString(
        PreferencesService.keyThemeMode,
        defaultValue: 'dark',
      );

      bool isDarkMode = true;
      if (themeStr == 'light') {
        isDarkMode = false;
      } else if (themeStr == 'dark') {
        isDarkMode = true;
      } else {
        isDarkMode =
            PlatformDispatcher.instance.platformBrightness == Brightness.dark;
      }

      final payload = json.encode({
        'cards': cards,
        'hasAttendanceData': hasAttendanceData,
        'overallAttendance': percentText(overallAttendance, overallGoal),
        'overallGoal': overallGoal.toStringAsFixed(1),
        'updatedAt': now.millisecondsSinceEpoch,
        'isAmoled': isAmoled,
        'isDarkMode': isDarkMode,
      });

      await PreferencesService.instance.prefs.reload();
      if (account !=
              PreferencesService.instance.prefs.getString('session_uid') ||
          activeSemesterId !=
              PreferencesService.instance.getInt(
                PreferencesService.keyActiveSemesterId,
                defaultValue: 1,
              ) ||
          activeProfileId !=
              PreferencesService.instance.getInt(
                PreferencesService.keyActiveProfileId,
                defaultValue: 1,
              )) {
        return;
      }
      await HomeWidget.saveWidgetData<String>(_kWidgetDataKey, payload);
      await HomeWidget.updateWidget(qualifiedAndroidName: _kAndroidWidgetName);
    } catch (e) {
      // Widget update failing should never crash the app
      if (kDebugMode) {
        debugPrint('Widget update failed: $e');
      }
    }
  }
}

// Extension on [Iterable] for null-safe first-where lookup.
extension _IterableExt<T> on Iterable<T> {
  T? firstWhereOrNull(bool Function(T) test) {
    for (final element in this) {
      if (test(element)) return element;
    }
    return null;
  }
}

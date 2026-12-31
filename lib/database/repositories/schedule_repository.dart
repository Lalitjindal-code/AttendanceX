import '../collections/subject_collection.dart';
import '../../core/errors/app_exception.dart';
import '../../engines/schedule_engine.dart';
import '../collections/attendance_collection.dart';
import 'package:isar_community/isar.dart';
import '../collections/schedule_collection.dart';
import '../../services/widget_service.dart';

/// Repository for [Schedule] operations following clean architecture constraints.
///
/// Contains pure CRUD/query/watch operations.
class ScheduleRepository {
  final Isar _isar;

  const ScheduleRepository(this._isar);

  /// Returns a stream of all schedules for a specific day, sorted by order.
  /// This is specifically for the Schedule editing screen (drag-and-drop).
  Stream<List<Schedule>> watchByDaySortedByOrder(
    int semesterId,
    int dayOfWeek,
  ) {
    return _isar.schedules
        .filter()
        .semesterIdEqualTo(semesterId)
        .and()
        .dayOfWeekEqualTo(dayOfWeek)
        .sortByOrder()
        .watch(fireImmediately: true);
  }

  /// Returns a stream of all schedules for a specific day, sorted chronologically.
  /// This is used by Dashboard, Calendar, and Attendance matching.
  Stream<List<Schedule>> watchByDaySortedByTime(int semesterId, int dayOfWeek) {
    return _isar.schedules
        .filter()
        .semesterIdEqualTo(semesterId)
        .and()
        .dayOfWeekEqualTo(dayOfWeek)
        .sortByStartTime()
        .watch(fireImmediately: true);
  }

  /// Returns a stream of all schedules.
  Stream<List<Schedule>> watchAll(int semesterId) {
    return _isar.schedules
        .filter()
        .semesterIdEqualTo(semesterId)
        .watch(fireImmediately: true);
  }

  /// Fetches a specific schedule by ID.
  Future<Schedule?> getById(int id) async {
    return await _isar.schedules.get(id);
  }

  Future<void> create(Schedule schedule) => _write(schedule, create: true);
  Future<void> update(Schedule schedule) => _write(schedule, create: false);

  Future<void> _write(Schedule schedule, {required bool create}) async {
    await _isar.writeTxn(() => _save(schedule, create: create));
    WidgetService.instance.updateWidget();
  }

  Future<void> importClasses(List<Schedule> items) async {
    if (items.isEmpty) {
      throw const ValidationException('Select at least one matched class.');
    }
    await _isar.writeTxn(() async {
      for (final item in items) {
        await _save(item, create: true);
      }
    });
    WidgetService.instance.updateWidget();
  }

  Future<void> _save(Schedule schedule, {required bool create}) async {
    ScheduleEngine.validateTimeRange(schedule.startTime, schedule.endTime);
    schedule.startTime = ScheduleEngine.normalizeTime(schedule.startTime);
    schedule.endTime = ScheduleEngine.normalizeTime(schedule.endTime);
    if (schedule.dayOfWeek < 1 || schedule.dayOfWeek > 7) {
      throw const ValidationException('Choose a valid weekday.');
    }
    final subject = await _isar.subjects.get(schedule.subjectId);
    if (subject == null ||
        !subject.isActive ||
        subject.semesterId != schedule.semesterId) {
      throw const ValidationException(
        'Choose an active subject in this semester.',
      );
    }
    final previous = schedule.id == Isar.autoIncrement
        ? null
        : await _isar.schedules.get(schedule.id);
    if (!create &&
        (previous == null || previous.semesterId != schedule.semesterId)) {
      throw const ValidationException('This class is no longer available.');
    }
    if (create && previous != null) {
      throw const ValidationException('Class already saved.');
    }
    final day = await getByDay(schedule.semesterId, schedule.dayOfWeek);
    ScheduleEngine.checkForConflicts(schedule, day);
    if (create) {
      schedule.createdAt = DateTime.now();
    }
    if (create || previous?.dayOfWeek != schedule.dayOfWeek) {
      schedule.order = day.fold<int>(
        0,
        (next, e) => e.order >= next ? e.order + 1 : next,
      );
    }
    if (previous != null && previous.subjectId != schedule.subjectId) {
      await _detachRecords(schedule.id);
    }
    await _isar.schedules.put(schedule);
  }

  // Preserve past attendance as manual entries when the recurring slot disappears.
  Future<void> _detachRecords(int id) async {
    final records = await _isar.attendances
        .filter()
        .scheduleIdEqualTo(id)
        .findAll();
    for (final entry in records) {
      entry.scheduleId = null;
    }
    if (records.isNotEmpty) {
      await _isar.attendances.putAll(records);
    }
  }

  Future<void> delete(int id) async {
    await _isar.writeTxn(() async {
      await _detachRecords(id);
      await _isar.schedules.delete(id);
    });
    WidgetService.instance.updateWidget();
  }

  /// Batch updates the order field of multiple schedules for drag-and-drop.
  Future<void> updateOrder(List<int> scheduleIds) async {
    await _isar.writeTxn(() async {
      final schedules = await _isar.schedules.getAll(scheduleIds);
      final toUpdate = <Schedule>[];
      for (var i = 0; i < schedules.length; i++) {
        final schedule = schedules[i];
        if (schedule != null) {
          schedule.order = i;
          toUpdate.add(schedule);
        }
      }
      if (toUpdate.isNotEmpty) {
        await _isar.schedules.putAll(toUpdate);
      }
    });
  }

  /// Fetches all schedules for a specific day (used by Engine for conflict validation).
  Future<List<Schedule>> getByDay(int semesterId, int dayOfWeek) async {
    return await _isar.schedules
        .filter()
        .semesterIdEqualTo(semesterId)
        .and()
        .dayOfWeekEqualTo(dayOfWeek)
        .findAll();
  }
}

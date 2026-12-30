import 'package:isar_community/isar.dart';
import '../../core/enums/attendance_status.dart';
import '../../core/enums/exam_type.dart';
import '../../core/errors/app_exception.dart';
import '../collections/attendance_collection.dart';
import '../collections/attendance_history_collection.dart';
import '../collections/schedule_collection.dart';
import '../../services/widget_service.dart';

/// Repository for [Attendance] and [AttendanceHistory] operations.
///
/// Contains pure CRUD/query/watch operations.
class AttendanceRepository {
  final Isar _isar;

  const AttendanceRepository(this._isar);

  /// Tag prefix stored in [Attendance.notes] to distinguish confirmed
  /// extra-class entries from regular scheduled or legacy manual records
  /// without requiring an Isar schema migration.
  static const String extraClassNoteTag = '[EXTRA CLASS]';

  /// Returns true when [attendance] represents a confirmed extra class.
  static bool isExtraClass(Attendance attendance) =>
      attendance.scheduleId == null &&
      (attendance.notes?.startsWith(extraClassNoteTag) ?? false);

  /// Compares two dates by local calendar year, month, and day only.
  static bool isSameCalendarDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  /// Returns an existing attendance record for [subjectId] on [date] within
  /// [semesterId], or `null` if none exists.
  Future<Attendance?> findExistingForSubjectOnDate({
    required int semesterId,
    required int subjectId,
    required DateTime date,
    bool includePending = false,
  }) async {
    final records = await _isar.attendances
        .filter()
        .semesterIdEqualTo(semesterId)
        .and()
        .subjectIdEqualTo(subjectId)
        .findAll();

    for (final record in records) {
      if (!isSameCalendarDay(record.date, date)) continue;
      if (includePending || record.status != AttendanceStatus.pending) {
        return record;
      }
    }
    return null;
  }

  /// Inserts a manual or confirmed extra-class attendance record with strict
  /// duplicate prevention.
  ///
  /// Throws [DuplicateException] if attendance for the same subject and
  /// calendar date already exists in [attendance.semesterId].
  Future<void> addManualAttendance(
    Attendance attendance, {
    bool isExtraClass = false,
  }) async {
    await _isar.writeTxn(() async {
      final existing = await _isar.attendances
          .filter()
          .semesterIdEqualTo(attendance.semesterId)
          .and()
          .subjectIdEqualTo(attendance.subjectId)
          .findAll();

      final duplicate = existing.where((r) {
        if (!isSameCalendarDay(r.date, attendance.date)) return false;
        if (r.scheduleId != null && r.status == AttendanceStatus.pending) {
          return false;
        }
        return true;
      }).firstOrNull;

      if (duplicate != null) {
        final label = AttendanceRepository.isExtraClass(duplicate)
            ? 'Extra class attendance'
            : 'Attendance';
        throw DuplicateException(
          '$label for this subject has already been recorded on this date.',
        );
      }

      if (isExtraClass) {
        final rawNote = attendance.notes?.trim() ?? '';
        attendance.notes = rawNote.isEmpty
            ? extraClassNoteTag
            : (rawNote.startsWith(extraClassNoteTag)
                ? rawNote
                : '$extraClassNoteTag $rawNote');
      }

      attendance.scheduleId = null;
      attendance.date = DateTime(
        attendance.date.year,
        attendance.date.month,
        attendance.date.day,
      );
      attendance.createdAt = DateTime.now();
      attendance.updatedAt = attendance.createdAt;
      await _isar.attendances.put(attendance);

      if (attendance.status != AttendanceStatus.pending) {
        final history = AttendanceHistory()
          ..semesterId = attendance.semesterId
          ..attendanceId = attendance.id
          ..subjectId = attendance.subjectId
          ..date = attendance.date
          ..previousStatus = AttendanceStatus.pending
          ..newStatus = attendance.status
          ..changedAt = attendance.updatedAt;
        await _isar.attendanceHistorys.put(history);
      }
    });
    WidgetService.instance.updateWidget();
  }

  /// Upserts an [Attendance] record and safely appends to the history log.
  ///
  /// The [AttendanceHistory] is only created if the status actually changes
  /// or if it's a completely new record with a status other than pending.
  Future<void> upsertAttendance(Attendance attendance) async {
    await _save(attendance, dashboardMark: false);
  }

  Future<AttendanceChange?> markWithUndo(Attendance attendance) =>
      _save(attendance, dashboardMark: true);

  Future<AttendanceChange?> _save(Attendance attendance,
      {required bool dashboardMark}) async {
    final change = await _isar.writeTxn<AttendanceChange?>(() async {
      Attendance? existing;

      if (attendance.id != Isar.autoIncrement) {
        existing = await _isar.attendances.get(attendance.id);
      } else if (attendance.scheduleId != null) {
        // Fallback for scheduled classes: check unique identity
        existing = await _isar.attendances
            .filter()
            .semesterIdEqualTo(attendance.semesterId)
            .and()
            .dateEqualTo(attendance.date)
            .and()
            .scheduleIdEqualTo(attendance.scheduleId)
            .findFirst();

        if (existing != null) {
          attendance.id = existing.id;
          attendance.createdAt = existing.createdAt;
        }
      } else {
        // Strict duplicate prevention for new manual/extra-class inserts
        final candidates = await _isar.attendances
            .filter()
            .semesterIdEqualTo(attendance.semesterId)
            .and()
            .subjectIdEqualTo(attendance.subjectId)
            .findAll();

        final duplicate = candidates.where((r) {
          if (!isSameCalendarDay(r.date, attendance.date)) return false;
          if (r.scheduleId != null && r.status == AttendanceStatus.pending) {
            return false;
          }
          return true;
        }).firstOrNull;

        if (duplicate != null) {
          final label = AttendanceRepository.isExtraClass(duplicate)
              ? 'Extra class attendance'
              : 'Attendance';
          throw DuplicateException(
            '$label for this subject has already been recorded on this date.',
          );
        }
      }

      final previousStatus = existing?.status ?? AttendanceStatus.pending;
      if (dashboardMark && existing != null) {
        if (existing.subjectId != attendance.subjectId ||
            previousStatus == attendance.status) {
          return null;
        }
        attendance.notes = existing.notes;
      }

      // Do nothing if status hasn't changed (prevents duplicate history entries)
      if (existing != null && previousStatus == attendance.status) {
        // We still save notes or other fields if they changed, but no history log.
        attendance.updatedAt = DateTime.now();
        await _isar.attendances.put(attendance);
        return null;
      }

      attendance.updatedAt = DateTime.now();
      await _isar.attendances.put(attendance);

      // Log history for the status change
      final history = AttendanceHistory()
        ..semesterId = attendance.semesterId
        ..attendanceId = attendance.id
        ..subjectId = attendance.subjectId
        ..date = attendance.date
        ..previousStatus = previousStatus
        ..newStatus = attendance.status
        ..changedAt = attendance.updatedAt;

      final historyId = await _isar.attendanceHistorys.put(history);
      if (!dashboardMark) return null;
      final before = existing ??
          (Attendance.fromMap(attendance.toMap())
            ..status = AttendanceStatus.pending);
      return AttendanceChange._(_isar, before, attendance.id, attendance.status,
          attendance.updatedAt.microsecondsSinceEpoch, historyId);
    });
    WidgetService.instance.updateWidget();
    return change;
  }

  /// Compare the saved version in the same transaction that restores it.
  /// A first mark returns to pending so the audit trail remains linked.
  Future<bool> undoMark(AttendanceChange change) async {
    if (!identical(_isar, change._store) || !_isar.isOpen) return false;
    final restored = await _isar.writeTxn(() async {
      final current = await _isar.attendances.get(change._id);
      if (current == null ||
          current.updatedAt.microsecondsSinceEpoch != change._stamp ||
          current.status != change._marked ||
          current.semesterId != change.semesterId) {
        return false;
      }
      final source = await _isar.attendanceHistorys.get(change._historyId);
      if (source?.attendanceId != change._id) return false;
      final newer = await _isar.attendanceHistorys
          .filter()
          .attendanceIdEqualTo(change._id)
          .idGreaterThan(change._historyId)
          .findFirst();
      if (newer != null) return false;
      final before = change._before;
      before.updatedAt = DateTime.now();
      await _isar.attendances.put(before);
      await _isar.attendanceHistorys.put(AttendanceHistory()
        ..semesterId = before.semesterId
        ..attendanceId = before.id
        ..subjectId = before.subjectId
        ..date = before.date
        ..previousStatus = current.status
        ..newStatus = before.status
        ..changedAt = before.updatedAt);
      return true;
    });
    if (restored) WidgetService.instance.updateWidget();
    return restored;
  }

  /// Returns a stream of all attendance records for a specific subject within a semester.
  Stream<List<Attendance>> watchBySubject(int semesterId, int subjectId) {
    return _isar.attendances
        .filter()
        .semesterIdEqualTo(semesterId)
        .and()
        .subjectIdEqualTo(subjectId)
        .watch(fireImmediately: true);
  }

  /// Fetches all attendance records for a specific subject within a semester.
  Future<List<Attendance>> getBySubjectId(int semesterId, int subjectId) async {
    return await _isar.attendances
        .filter()
        .semesterIdEqualTo(semesterId)
        .and()
        .subjectIdEqualTo(subjectId)
        .findAll();
  }

  /// Returns a stream of all attendance records across a date range for a semester.
  Stream<List<Attendance>> watchByDateRange(
      int semesterId, DateTime start, DateTime end) {
    return _isar.attendances
        .filter()
        .semesterIdEqualTo(semesterId)
        .and()
        .dateBetween(start, end)
        .watch(fireImmediately: true);
  }

  /// Returns a stream of all attendance records for a semester.
  Stream<List<Attendance>> watchAll(int semesterId) {
    return _isar.attendances
        .filter()
        .semesterIdEqualTo(semesterId)
        .watch(fireImmediately: true);
  }

  /// Returns a stream of history for a specific subject within a semester.
  Stream<List<AttendanceHistory>> watchHistoryBySubject(
      int semesterId, int subjectId) {
    return _isar.attendanceHistorys
        .filter()
        .semesterIdEqualTo(semesterId)
        .and()
        .subjectIdEqualTo(subjectId)
        .sortByChangedAtDesc()
        .watch(fireImmediately: true);
  }

  /// Fetches a specific attendance by ID.
  Future<Attendance?> getById(int id) async {
    return await _isar.attendances.get(id);
  }

  /// Deletes an attendance record and its associated history.
  Future<void> delete(int id) async {
    await _isar.writeTxn(() async {
      await _isar.attendanceHistorys
          .filter()
          .attendanceIdEqualTo(id)
          .deleteAll();
      final attendance = await _isar.attendances.get(id);
      if (attendance != null) {
        await _isar.attendances.delete(id);
      }
    });
    WidgetService.instance.updateWidget();
  }

  /// Clears all attendance records for a specific day transactionally.
  Future<void> deleteAttendancesByDate(DateTime date, int semesterId) async {
    await _isar.writeTxn(() async {
      final toDelete = await _isar.attendances
          .filter()
          .semesterIdEqualTo(semesterId)
          .and()
          .dateEqualTo(date)
          .findAll();

      final ids = toDelete.map((a) => a.id).toList();

      if (ids.isNotEmpty) {
        await _isar.attendanceHistorys
            .filter()
            .anyOf(ids, (q, int id) => q.attendanceIdEqualTo(id))
            .deleteAll();

        await _isar.attendances.deleteAll(ids);
      }
    });
    WidgetService.instance.updateWidget();
  }

  /// Deletes all attendances that have a scheduleId, but the schedule no longer exists.
  /// Useful for cleaning up duplicates when a user recreates their timetable.
  Future<int> deleteOrphanedAttendances(int semesterId) async {
    int deletedCount = 0;
    await _isar.writeTxn(() async {
      final allAttendances = await _isar.attendances
          .filter()
          .semesterIdEqualTo(semesterId)
          .and()
          .scheduleIdIsNotNull()
          .findAll();

      final allSchedules = await _isar.schedules
          .filter()
          .semesterIdEqualTo(semesterId)
          .findAll();

      final validScheduleIds = allSchedules.map((s) => s.id).toSet();

      final orphanedIds = allAttendances
          .where((a) => !validScheduleIds.contains(a.scheduleId))
          .map((a) => a.id)
          .toList();

      if (orphanedIds.isNotEmpty) {
        await _isar.attendanceHistorys
            .filter()
            .anyOf(orphanedIds, (q, int id) => q.attendanceIdEqualTo(id))
            .deleteAll();
        await _isar.attendances.deleteAll(orphanedIds);
        deletedCount += orphanedIds.length;
      }

      // 2. Fix manual attendances (scheduleId == null)
      final manualAttendances = await _isar.attendances
          .filter()
          .semesterIdEqualTo(semesterId)
          .and()
          .scheduleIdIsNull()
          .findAll();

      for (final manual in manualAttendances) {
        final dayOfWeek = manual.date.weekday;

        // Find matching schedules for this subject on this day
        final matchingSchedules = allSchedules
            .where((s) =>
                s.subjectId == manual.subjectId && s.dayOfWeek == dayOfWeek)
            .toList();

        if (matchingSchedules.isNotEmpty) {
          // Check if there are scheduled attendances already on this date for these schedules
          final existingScheduled = await _isar.attendances
              .filter()
              .semesterIdEqualTo(semesterId)
              .and()
              .dateEqualTo(manual.date)
              .and()
              .subjectIdEqualTo(manual.subjectId)
              .and()
              .scheduleIdIsNotNull()
              .findAll();

          // Find a schedule that doesn't have an attendance yet, or just use the first one
          int? targetScheduleId;
          for (final schedule in matchingSchedules) {
            if (!existingScheduled.any((a) => a.scheduleId == schedule.id)) {
              targetScheduleId = schedule.id;
              break;
            }
          }

          if (targetScheduleId != null) {
            // We found a schedule slot that doesn't have attendance yet. Convert manual to this schedule.
            manual.scheduleId = targetScheduleId;
            manual.updatedAt = DateTime.now();
            await _isar.attendances.put(manual);
            deletedCount++; // Count as modified/cleaned
          } else {
            // All scheduled slots for this subject on this day ALREADY have attendance.
            // Find a scheduled attendance that is currently 'pending' to receive this manual status.
            Attendance? targetAttendance;
            for (var a in existingScheduled) {
              if (a.status == AttendanceStatus.pending) {
                targetAttendance = a;
                break;
              }
            }
            targetAttendance ??= existingScheduled.first;

            if (targetAttendance.status == AttendanceStatus.pending &&
                manual.status != AttendanceStatus.pending) {
              targetAttendance.status = manual.status;
              targetAttendance.updatedAt = DateTime.now();
              await _isar.attendances.put(targetAttendance);
            }

            // Delete the duplicate manual attendance
            await _isar.attendanceHistorys
                .filter()
                .attendanceIdEqualTo(manual.id)
                .deleteAll();
            await _isar.attendances.delete(manual.id);
            deletedCount++;
          }
        } else {
          await _isar.attendanceHistorys
              .filter()
              .attendanceIdEqualTo(manual.id)
              .deleteAll();
          await _isar.attendances.delete(manual.id);
          deletedCount++;
        }
      }
    });
    if (deletedCount > 0) {
      WidgetService.instance.updateWidget();
    }
    return deletedCount;
  }

  /// Marks the entire day (all schedules) as the specified status (GT, Medical, Holiday, or Exam).
  Future<void> markFullDayStatus(
      DateTime date, int semesterId, AttendanceStatus status,
      {ExamType? examType}) async {
    final todayUtc = DateTime.utc(date.year, date.month, date.day);
    final dayOfWeek = date.weekday;

    await _isar.writeTxn(() async {
      // 1. Fetch schedules for this day of the week
      final schedules = await _isar.schedules
          .filter()
          .semesterIdEqualTo(semesterId)
          .and()
          .dayOfWeekEqualTo(dayOfWeek)
          .findAll();

      // 2. Fetch existing attendances for this day
      final existingAttendances = await _isar.attendances
          .filter()
          .semesterIdEqualTo(semesterId)
          .and()
          .dateEqualTo(todayUtc)
          .findAll();

      for (final schedule in schedules) {
        final existing = existingAttendances
            .where((a) => a.scheduleId == schedule.id)
            .firstOrNull;

        final previousStatus = existing?.status ?? AttendanceStatus.pending;

        if (existing != null &&
            previousStatus == status &&
            existing.examType == examType) {
          continue;
        }

        final attendance = existing ??
            (Attendance()
              ..semesterId = semesterId
              ..scheduleId = schedule.id
              ..subjectId = schedule.subjectId
              ..date = todayUtc
              ..createdAt = DateTime.now());

        attendance.status = status;
        attendance.examType = examType;
        attendance.updatedAt = DateTime.now();
        await _isar.attendances.put(attendance);

        final history = AttendanceHistory()
          ..semesterId = semesterId
          ..attendanceId = attendance.id
          ..subjectId = schedule.subjectId
          ..date = todayUtc
          ..previousStatus = previousStatus
          ..newStatus = status
          ..changedAt = attendance.updatedAt;

        await _isar.attendanceHistorys.put(history);
      }

      // Also update any manual (unscheduled) attendances for this date, if they exist
      for (final attendance in existingAttendances) {
        if (attendance.scheduleId == null) {
          final previousStatus = attendance.status;
          if (previousStatus == status && attendance.examType == examType) {
            continue;
          }

          attendance.status = status;
          attendance.examType = examType;
          attendance.updatedAt = DateTime.now();
          await _isar.attendances.put(attendance);

          final history = AttendanceHistory()
            ..semesterId = semesterId
            ..attendanceId = attendance.id
            ..subjectId = attendance.subjectId
            ..date = todayUtc
            ..previousStatus = previousStatus
            ..newStatus = status
            ..changedAt = attendance.updatedAt;

          await _isar.attendanceHistorys.put(history);
        }
      }
    });

    WidgetService.instance.updateWidget();
  }

  /// Marks only the specified scheduled/manual classes for [date] with [status]
  /// inside a single transaction, recording [AttendanceHistory] entries.
  Future<void> markSelectedClassesStatus({
    required DateTime date,
    required int semesterId,
    required AttendanceStatus status,
    required List<({int subjectId, int? scheduleId, int? attendanceId})> items,
    ExamType? examType,
  }) async {
    if (items.isEmpty) return;
    final todayUtc = DateTime.utc(date.year, date.month, date.day);

    await _isar.writeTxn(() async {
      final existingAttendances = await _isar.attendances
          .filter()
          .semesterIdEqualTo(semesterId)
          .and()
          .dateEqualTo(todayUtc)
          .findAll();

      for (final item in items) {
        Attendance? existing;
        if (item.attendanceId != null) {
          existing = await _isar.attendances.get(item.attendanceId!);
        } else if (item.scheduleId != null) {
          existing = existingAttendances
              .where((a) => a.scheduleId == item.scheduleId)
              .firstOrNull;
        }

        final previousStatus = existing?.status ?? AttendanceStatus.pending;
        if (existing != null &&
            previousStatus == status &&
            existing.examType == examType) {
          continue;
        }

        final attendance = existing ??
            (Attendance()
              ..semesterId = semesterId
              ..scheduleId = item.scheduleId
              ..subjectId = item.subjectId
              ..date = todayUtc
              ..createdAt = DateTime.now());

        attendance.status = status;
        attendance.examType = examType;
        attendance.updatedAt = DateTime.now();
        await _isar.attendances.put(attendance);

        final history = AttendanceHistory()
          ..semesterId = semesterId
          ..attendanceId = attendance.id
          ..subjectId = item.subjectId
          ..date = attendance.date
          ..previousStatus = previousStatus
          ..newStatus = status
          ..changedAt = attendance.updatedAt;

        await _isar.attendanceHistorys.put(history);
      }
    });

    WidgetService.instance.updateWidget();
  }
}

class AttendanceChange {
  final Isar _store;
  final Attendance _before;
  final int _id;
  final AttendanceStatus _marked;
  final int _stamp;
  final int _historyId;
  int get semesterId => _before.semesterId;
  AttendanceChange._(this._store, this._before, this._id, this._marked,
      this._stamp, this._historyId);
}

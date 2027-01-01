import 'package:isar_community/isar.dart';
import '../../core/enums/attendance_status.dart';
import '../../core/enums/exam_type.dart';
import '../../core/errors/app_exception.dart';
import '../collections/attendance_collection.dart';
import '../collections/attendance_history_collection.dart';
import '../collections/schedule_collection.dart';
import '../collections/subject_collection.dart';
import '../../core/utils/date_key.dart';
import '../../core/utils/widget_refresh.dart';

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

  /// Canonical stored form for an attendance date: local midnight of the
  /// calendar day the caller meant. Legacy rows may hold UTC midnight;
  /// queries match by calendar day so both forms are found, and rows
  /// convert to canonical form on their next write. No migration.
  static DateTime calendarDay(DateTime d) => localCalendarDay(d);

  /// Canonical `yyyy-MM-dd` key for the calendar day [d] names.
  static String dateKeyOf(DateTime d) => localDateKey(d);

  /// Slot identity for a scheduled class.
  static String slotKeyForSchedule(int scheduleId) => 's$scheduleId';

  /// Slot identity for the [n]-th manual/extra class of a subject on a day.
  static String manualSlotKey(int n) => 'm$n';

  /// Stamps [attendance] with its canonical local date + dateKey, and its
  /// scheduled slotKey when it belongs to a schedule slot. Manual slot
  /// assignment needs the day's existing rows, so callers do that via
  /// [_nextManualSlotKey] inside their transaction.
  static void stampIdentity(Attendance attendance) {
    attendance.date = calendarDay(attendance.date);
    attendance.dateKey = localDateKey(attendance.date);
    if (attendance.scheduleId != null) {
      attendance.slotKey = slotKeyForSchedule(attendance.scheduleId!);
    }
  }

  /// Next free manual slotKey for [subjectId] on [dateKey] among [rows]
  /// (the day's records), ignoring the record [excludeId] itself.
  static String _nextManualSlotKey(
    Iterable<Attendance> rows, {
    required int subjectId,
    required String dateKey,
    int? excludeId,
  }) {
    final taken = <String>{
      for (final r in rows)
        if (r.subjectId == subjectId &&
            (r.dateKey ?? localDateKey(r.date)) == dateKey &&
            r.id != excludeId &&
            r.slotKey != null)
          r.slotKey!,
    };
    var n = 0;
    while (taken.contains(manualSlotKey(n))) {
      n++;
    }
    return manualSlotKey(n);
  }

  /// Inclusive instant window that certainly contains every stored form
  /// (local or legacy UTC midnight) of calendar [day], so day queries use
  /// the date index instead of scanning a whole semester/subject. Callers
  /// still apply [isSameCalendarDay], so semantics are unchanged.
  static (DateTime, DateTime) _dayWindow(DateTime day) {
    final d = calendarDay(day);
    return (
      DateTime(d.year, d.month, d.day - 1),
      DateTime(d.year, d.month, d.day + 2),
    );
  }

  /// Returns an existing attendance record for [subjectId] on [date] within
  /// [semesterId], or `null` if none exists.
  Future<Attendance?> findExistingForSubjectOnDate({
    required int semesterId,
    required int subjectId,
    required DateTime date,
    bool includePending = false,
  }) async {
    final (from, to) = _dayWindow(date);
    final records = await _isar.attendances
        .filter()
        .semesterIdEqualTo(semesterId)
        .and()
        .subjectIdEqualTo(subjectId)
        .and()
        .dateBetween(from, to)
        .findAll();

    for (final record in records) {
      if (!isSameCalendarDay(record.date, date)) continue;
      if (includePending || record.status != AttendanceStatus.pending) {
        return record;
      }
    }
    return null;
  }

  /// Inserts a manual or confirmed extra-class attendance record.
  ///
  /// A subject may legitimately meet twice in one day, so this never
  /// rejects a second class: the record receives the next free manual
  /// slot identity (`m0`, `m1`, ...) for its subject + local date, and
  /// the DB unique index on (subjectId, dateKey, slotKey) guards against
  /// true duplicates of the same slot.
  Future<void> addManualAttendance(
    Attendance attendance, {
    bool isExtraClass = false,
  }) async {
    stampIdentity(attendance);
    await _isar.writeTxn(() async {
      final (from, to) = _dayWindow(attendance.date);
      final existing = await _isar.attendances
          .filter()
          .semesterIdEqualTo(attendance.semesterId)
          .and()
          .subjectIdEqualTo(attendance.subjectId)
          .and()
          .dateBetween(from, to)
          .findAll();

      if (isExtraClass) {
        final rawNote = attendance.notes?.trim() ?? '';
        attendance.notes = rawNote.isEmpty
            ? extraClassNoteTag
            : (rawNote.startsWith(extraClassNoteTag)
                  ? rawNote
                  : '$extraClassNoteTag $rawNote');
      }

      attendance.scheduleId = null;
      attendance.slotKey = _nextManualSlotKey(
        existing,
        subjectId: attendance.subjectId,
        dateKey: attendance.dateKey!,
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
          ..dateKey = attendance.dateKey
          ..previousStatus = AttendanceStatus.pending
          ..newStatus = attendance.status
          ..changedAt = attendance.updatedAt;
        await _isar.attendanceHistorys.put(history);
      }
    });
    WidgetRefresh.request();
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

  Future<AttendanceChange?> _save(
    Attendance attendance, {
    required bool dashboardMark,
  }) async {
    stampIdentity(attendance);
    final change = await _isar.writeTxn<AttendanceChange?>(() async {
      Attendance? existing;

      if (attendance.id != Isar.autoIncrement) {
        existing = await _isar.attendances.get(attendance.id);
        if (existing == null) {
          throw const ValidationException(
            'This attendance record no longer exists.',
          );
        }
        if (existing.semesterId != attendance.semesterId ||
            existing.subjectId != attendance.subjectId ||
            existing.scheduleId != attendance.scheduleId ||
            !isSameCalendarDay(existing.date, attendance.date) ||
            (attendance.slotKey != null &&
                existing.slotKey != null &&
                attendance.slotKey != existing.slotKey)) {
          throw const ValidationException(
            'Attendance identity cannot be changed.',
          );
        }
        // A fresh object for a manual row carries no slot; keep the
        // stored one so the unique identity does not move.
        attendance.slotKey ??= existing.slotKey;
      } else if (attendance.scheduleId != null) {
        // Fallback for scheduled classes: check unique identity
        final (from, to) = _dayWindow(attendance.date);
        final sameSlot = await _isar.attendances
            .filter()
            .semesterIdEqualTo(attendance.semesterId)
            .and()
            .scheduleIdEqualTo(attendance.scheduleId)
            .and()
            .dateBetween(from, to)
            .findAll();
        existing = sameSlot
            .where((r) => isSameCalendarDay(r.date, attendance.date))
            .firstOrNull;

        if (existing != null) {
          attendance.id = existing.id;
          attendance.createdAt = existing.createdAt;
        }
      } else {
        // New manual/extra-class insert. With an explicit slotKey this is
        // a deliberate additional class: only the same slot may clash.
        // Without one, keep the old strict guard so an accidental repeat
        // mark cannot silently create a second record; adding another
        // class goes through addManualAttendance, which assigns a slot.
        final (from, to) = _dayWindow(attendance.date);
        final candidates = await _isar.attendances
            .filter()
            .semesterIdEqualTo(attendance.semesterId)
            .and()
            .subjectIdEqualTo(attendance.subjectId)
            .and()
            .dateBetween(from, to)
            .findAll();
        final sameDay = candidates
            .where((r) => isSameCalendarDay(r.date, attendance.date))
            .toList();

        if (attendance.slotKey != null) {
          final clash = sameDay
              .where((r) => r.slotKey == attendance.slotKey)
              .firstOrNull;
          if (clash != null) {
            throw const DuplicateException(
              'This class slot has already been recorded on this date.',
            );
          }
        } else {
          final duplicate = sameDay.where((r) {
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
          attendance.slotKey = _nextManualSlotKey(
            sameDay,
            subjectId: attendance.subjectId,
            dateKey: attendance.dateKey!,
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
        // Preserve fields the caller did not explicitly set; a fresh
        // same-status object must not wipe notes/exam type/createdAt.
        attendance.notes ??= existing.notes;
        attendance.holidayReason ??= existing.holidayReason;
        attendance.examType ??= existing.examType;
        attendance.createdAt = existing.createdAt;
        attendance.updatedAt = DateTime.now();
        await _isar.attendances.put(attendance);
        return null;
      }
      if (existing != null) {
        attendance.createdAt = existing.createdAt;
        // A freshly constructed status-change object must not wipe the
        // stored note/reason/exam type it never set (CORE2-08).
        attendance.notes ??= existing.notes;
        // Exam type / holiday reason only carry over within their own
        // status; switching away from exam/holiday clears them.
        if (attendance.status == AttendanceStatus.holiday) {
          attendance.holidayReason ??= existing.holidayReason;
        }
        if (attendance.status == AttendanceStatus.exam) {
          attendance.examType ??= existing.examType;
        }
      }

      attendance.updatedAt = DateTime.now();
      await _isar.attendances.put(attendance);
      if (existing == null && attendance.status == AttendanceStatus.pending) {
        return null;
      }

      // Log history for the status change
      final history = AttendanceHistory()
        ..semesterId = attendance.semesterId
        ..attendanceId = attendance.id
        ..subjectId = attendance.subjectId
        ..date = attendance.date
        ..dateKey = attendance.dateKey
        ..previousStatus = previousStatus
        ..newStatus = attendance.status
        ..changedAt = attendance.updatedAt;

      final historyId = await _isar.attendanceHistorys.put(history);
      if (!dashboardMark) return null;
      final before =
          existing ??
          (Attendance.fromMap(attendance.toMap())
            ..status = AttendanceStatus.pending);
      return AttendanceChange._(
        _isar,
        before,
        attendance.id,
        attendance.status,
        attendance.updatedAt.microsecondsSinceEpoch,
        historyId,
      );
    });
    WidgetRefresh.request();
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
      stampIdentity(before);
      before.slotKey ??= current.slotKey;
      before.updatedAt = DateTime.now();
      await _isar.attendances.put(before);
      await _isar.attendanceHistorys.put(
        AttendanceHistory()
          ..semesterId = before.semesterId
          ..attendanceId = before.id
          ..subjectId = before.subjectId
          ..date = before.date
          ..dateKey = before.dateKey ?? localDateKey(before.date)
          ..previousStatus = current.status
          ..newStatus = before.status
          ..changedAt = before.updatedAt,
      );
      return true;
    });
    if (restored) WidgetRefresh.request();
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
    int semesterId,
    DateTime start,
    DateTime end,
  ) {
    final first = calendarDay(start);
    final last = calendarDay(end);
    return _isar.attendances
        .filter()
        .semesterIdEqualTo(semesterId)
        .and()
        .dateBetween(
          DateTime(first.year, first.month, first.day - 1),
          DateTime(last.year, last.month, last.day + 2),
        )
        .watch(fireImmediately: true)
        .map(
          (rows) => rows.where((r) {
            final day = calendarDay(r.date);
            return !day.isBefore(first) && !day.isAfter(last);
          }).toList(),
        );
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
    int semesterId,
    int subjectId,
  ) {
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
    WidgetRefresh.request();
  }

  /// Clears all attendance records for a specific day transactionally.
  Future<void> deleteAttendancesByDate(DateTime date, int semesterId) async {
    await _isar.writeTxn(() async {
      final (from, to) = _dayWindow(date);
      final semesterRows = await _isar.attendances
          .filter()
          .semesterIdEqualTo(semesterId)
          .and()
          .dateBetween(from, to)
          .findAll();
      final toDelete = semesterRows
          .where((r) => isSameCalendarDay(r.date, date))
          .toList();

      final ids = toDelete.map((a) => a.id).toList();

      if (ids.isNotEmpty) {
        await _isar.attendanceHistorys
            .filter()
            .anyOf(ids, (q, int id) => q.attendanceIdEqualTo(id))
            .deleteAll();

        await _isar.attendances.deleteAll(ids);
      }
    });
    WidgetRefresh.request();
  }

  /// Removes orphaned *pending* attendances whose schedule no longer
  /// exists (e.g. after recreating a timetable).
  ///
  /// Safety: marked records (present/absent/medical/GT/holiday/exam) and
  /// manual/extra-class records are user data and are NEVER deleted or
  /// rewritten here, even when their schedule is gone. Only pending
  /// placeholders, which carry no user-entered outcome, are cleaned up.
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

      final orphanedPendingIds = allAttendances
          .where(
            (a) =>
                !validScheduleIds.contains(a.scheduleId) &&
                a.status == AttendanceStatus.pending,
          )
          .map((a) => a.id)
          .toList();

      if (orphanedPendingIds.isNotEmpty) {
        await _isar.attendanceHistorys
            .filter()
            .anyOf(orphanedPendingIds, (q, int id) => q.attendanceIdEqualTo(id))
            .deleteAll();
        await _isar.attendances.deleteAll(orphanedPendingIds);
        deletedCount += orphanedPendingIds.length;
      }
    });
    if (deletedCount > 0) {
      WidgetRefresh.request();
    }
    return deletedCount;
  }

  /// Marks the entire day (all schedules) as the specified status (GT,
  /// Medical, Holiday, or Exam). Returns a change token for
  /// [undoFullDay], or null when nothing changed. One mistaken tap must
  /// be reversible (CORE2-09).
  Future<FullDayChange?> markFullDayStatus(
    DateTime date,
    int semesterId,
    AttendanceStatus status, {
    ExamType? examType,
  }) async {
    final day = calendarDay(date);
    final dayOfWeek = date.weekday;
    final entries = <_FullDayEntry>[];

    await _isar.writeTxn(() async {
      Future<void> apply(
        Attendance attendance,
        Attendance? existing,
        int subjectId,
        List<Attendance> dayRows,
      ) async {
        final previousStatus = existing?.status ?? AttendanceStatus.pending;
        if (existing != null &&
            previousStatus == status &&
            existing.examType == examType) {
          return;
        }
        final before = existing == null
            ? null
            : Attendance.fromMap(existing.toMap());
        attendance.date = day;
        stampIdentity(attendance);
        attendance.slotKey ??= _nextManualSlotKey(
          dayRows,
          subjectId: subjectId,
          dateKey: attendance.dateKey!,
          excludeId: attendance.id,
        );
        attendance.status = status;
        attendance.examType = examType;
        attendance.updatedAt = DateTime.now();
        await _isar.attendances.put(attendance);
        final historyId = await _isar.attendanceHistorys.put(
          AttendanceHistory()
            ..semesterId = semesterId
            ..attendanceId = attendance.id
            ..subjectId = subjectId
            ..date = day
            ..dateKey = localDateKey(day)
            ..previousStatus = previousStatus
            ..newStatus = status
            ..changedAt = attendance.updatedAt,
        );
        entries.add(
          _FullDayEntry(
            before,
            attendance.id,
            status,
            attendance.updatedAt.microsecondsSinceEpoch,
            historyId,
          ),
        );
      }

      final schedules = await _isar.schedules
          .filter()
          .semesterIdEqualTo(semesterId)
          .and()
          .dayOfWeekEqualTo(dayOfWeek)
          .findAll();

      final (from, to) = _dayWindow(day);
      final semesterRows = await _isar.attendances
          .filter()
          .semesterIdEqualTo(semesterId)
          .and()
          .dateBetween(from, to)
          .findAll();
      final existingAttendances = semesterRows
          .where((r) => isSameCalendarDay(r.date, day))
          .toList();

      final subjects = await _isar.subjects
          .filter()
          .semesterIdEqualTo(semesterId)
          .findAll();
      final activeSubjectIds = {
        for (final subject in subjects)
          if (subject.isActive) subject.id,
      };
      for (final schedule in schedules) {
        // Never create/overwrite attendance for inactive or deleted subjects.
        if (!activeSubjectIds.contains(schedule.subjectId)) continue;
        final existing = existingAttendances
            .where((a) => a.scheduleId == schedule.id)
            .firstOrNull;
        final attendance =
            existing ??
            (Attendance()
              ..semesterId = semesterId
              ..scheduleId = schedule.id
              ..subjectId = schedule.subjectId
              ..date = day
              ..createdAt = DateTime.now());
        await apply(
          attendance,
          existing,
          schedule.subjectId,
          existingAttendances,
        );
      }

      // Also update any manual (unscheduled) attendances for this date.
      for (final attendance in existingAttendances) {
        if (attendance.scheduleId == null &&
            activeSubjectIds.contains(attendance.subjectId)) {
          await apply(
            attendance,
            attendance,
            attendance.subjectId,
            existingAttendances,
          );
        }
      }
    });

    WidgetRefresh.request();
    if (entries.isEmpty) return null;
    return FullDayChange._(_isar, entries);
  }

  /// Restores every row changed by [markFullDayStatus], but only if none
  /// of them has been touched since (stamp + status + history check,
  /// same guard as [undoMark]). All-or-nothing.
  Future<bool> undoFullDay(FullDayChange change) async {
    if (!identical(_isar, change._store) || !_isar.isOpen) return false;
    final restored = await _isar.writeTxn(() async {
      // Verify everything before writing anything.
      for (final entry in change._entries) {
        final current = await _isar.attendances.get(entry.id);
        if (current == null ||
            current.updatedAt.microsecondsSinceEpoch != entry.stamp ||
            current.status != entry.marked) {
          return false;
        }
        final source = await _isar.attendanceHistorys.get(entry.historyId);
        if (source?.attendanceId != entry.id) return false;
        final newer = await _isar.attendanceHistorys
            .filter()
            .attendanceIdEqualTo(entry.id)
            .idGreaterThan(entry.historyId)
            .findFirst();
        if (newer != null) return false;
      }
      for (final entry in change._entries.reversed) {
        final current = await _isar.attendances.get(entry.id);
        if (current == null) return false;
        final before =
            entry.before ??
            (Attendance.fromMap(current.toMap())
              ..status = AttendanceStatus.pending
              ..examType = null);
        before.updatedAt = DateTime.now();
        stampIdentity(before);
        before.slotKey ??= current.slotKey;
        await _isar.attendances.put(before);
        await _isar.attendanceHistorys.put(
          AttendanceHistory()
            ..semesterId = before.semesterId
            ..attendanceId = before.id
            ..subjectId = before.subjectId
            ..date = before.date
            ..dateKey = before.dateKey
            ..previousStatus = current.status
            ..newStatus = before.status
            ..changedAt = before.updatedAt,
        );
      }
      return true;
    });
    if (restored) WidgetRefresh.request();
    return restored;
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
    // The same slot twice in one call must not create two records.
    final seen = <String>{};
    items = [
      for (final item in items)
        if (seen.add(
          '${item.attendanceId ?? ''}:${item.scheduleId ?? ''}:${item.subjectId}',
        ))
          item,
    ];
    final day = calendarDay(date);

    await _isar.writeTxn(() async {
      final (from, to) = _dayWindow(day);
      final semesterRows = await _isar.attendances
          .filter()
          .semesterIdEqualTo(semesterId)
          .and()
          .dateBetween(from, to)
          .findAll();
      final existingAttendances = semesterRows
          .where((r) => isSameCalendarDay(r.date, day))
          .toList();

      // Identity validation (CORE-07): every item must belong to this
      // semester/day before anything is written, so a stale or foreign
      // ID can never create/overwrite another semester's record.
      final subjects = await _isar.subjects
          .filter()
          .semesterIdEqualTo(semesterId)
          .findAll();
      final subjectIds = {for (final s in subjects) s.id};
      final schedules = await _isar.schedules
          .filter()
          .semesterIdEqualTo(semesterId)
          .findAll();
      final scheduleById = {for (final s in schedules) s.id: s};
      for (final item in items) {
        if (!subjectIds.contains(item.subjectId)) {
          throw ArgumentError(
            'Subject ${item.subjectId} does not belong to semester $semesterId',
          );
        }
        if (item.scheduleId != null) {
          final schedule = scheduleById[item.scheduleId];
          if (schedule == null || schedule.subjectId != item.subjectId) {
            throw ArgumentError(
              'Schedule ${item.scheduleId} does not match subject '
              '${item.subjectId} in semester $semesterId',
            );
          }
        }
        if (item.attendanceId != null) {
          final row = await _isar.attendances.get(item.attendanceId!);
          if (row == null ||
              row.semesterId != semesterId ||
              row.subjectId != item.subjectId ||
              row.scheduleId != item.scheduleId ||
              !isSameCalendarDay(row.date, day)) {
            throw ArgumentError(
              'Attendance ${item.attendanceId} does not match the selected '
              'class on this day',
            );
          }
        }
      }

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

        final attendance =
            existing ??
            (Attendance()
              ..semesterId = semesterId
              ..scheduleId = item.scheduleId
              ..subjectId = item.subjectId
              ..date = day
              ..createdAt = DateTime.now());

        attendance.date = day;
        stampIdentity(attendance);
        attendance.slotKey ??= _nextManualSlotKey(
          existingAttendances,
          subjectId: item.subjectId,
          dateKey: attendance.dateKey!,
          excludeId: attendance.id,
        );
        attendance.status = status;
        attendance.examType = examType;
        attendance.updatedAt = DateTime.now();
        await _isar.attendances.put(attendance);

        final history = AttendanceHistory()
          ..semesterId = semesterId
          ..attendanceId = attendance.id
          ..subjectId = item.subjectId
          ..date = attendance.date
          ..dateKey = attendance.dateKey
          ..previousStatus = previousStatus
          ..newStatus = status
          ..changedAt = attendance.updatedAt;

        await _isar.attendanceHistorys.put(history);
        if (existing == null) existingAttendances.add(attendance);
      }
    });

    WidgetRefresh.request();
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
  AttendanceChange._(
    this._store,
    this._before,
    this._id,
    this._marked,
    this._stamp,
    this._historyId,
  );
}

class _FullDayEntry {
  final Attendance? before;
  final int id;
  final AttendanceStatus marked;
  final int stamp;
  final int historyId;
  const _FullDayEntry(
    this.before,
    this.id,
    this.marked,
    this.stamp,
    this.historyId,
  );
}

/// Opaque undo token returned by [AttendanceRepository.markFullDayStatus].
class FullDayChange {
  final Isar _store;
  final List<_FullDayEntry> _entries;

  /// Number of rows the full-day mark changed.
  int get changedCount => _entries.length;
  const FullDayChange._(this._store, this._entries);
}

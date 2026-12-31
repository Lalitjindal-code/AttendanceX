import 'package:attendify/core/enums/attendance_status.dart';
import 'package:attendify/core/errors/app_exception.dart';
import 'package:attendify/database/collections/attendance_collection.dart';
import 'package:attendify/database/collections/attendance_history_collection.dart';
import 'package:attendify/database/collections/schedule_collection.dart';
import 'package:attendify/database/collections/subject_collection.dart';
import 'package:attendify/database/repositories/attendance_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:isar_community/isar.dart';
import '../../helpers/isar_test_core.dart';

void main() {
  late Isar isar;
  late AttendanceRepository repository;

  setUpAll(() async {
    await initializeTestIsar();
    isar = await Isar.open(
      [
        AttendanceSchema,
        AttendanceHistorySchema,
        ScheduleSchema,
        SubjectSchema,
      ],
      directory: await testIsarDirectory(),
      name: 'attendance_test_db_${DateTime.now().microsecondsSinceEpoch}',
    );
    repository = AttendanceRepository(isar);
  });

  tearDown(() async {
    await isar.writeTxn(() async {
      await isar.clear();
    });
  });

  tearDownAll(() async {
    await isar.close(deleteFromDisk: true);
  });

  group('AttendanceRepository Audit Trail', () {
    test('upserting new attendance creates history log', () async {
      final date = DateTime.now();
      final attendance = Attendance()
        ..subjectId = 1
        ..scheduleId = 1
        ..date = date
        ..status = AttendanceStatus.present;

      await repository.upsertAttendance(attendance);

      // Verify attendance created
      final saved = await repository.getById(attendance.id);
      expect(saved, isNotNull);
      expect(saved!.status, AttendanceStatus.present);

      // Verify history created
      final histories = await isar.attendanceHistorys.where().findAll();
      expect(histories.length, 1);

      final history = histories.first;
      expect(history.attendanceId, attendance.id);
      expect(history.previousStatus, AttendanceStatus.pending);
      expect(history.newStatus, AttendanceStatus.present);
    });

    test(
      'upserting existing attendance with same status does NOT create duplicate history',
      () async {
        final date = DateTime.now();
        final attendance = Attendance()
          ..subjectId = 1
          ..scheduleId = 1
          ..date = date
          ..status = AttendanceStatus.present;

        // First insert
        await repository.upsertAttendance(attendance);

        // Update with SAME status
        final toUpdate = await repository.getById(attendance.id);
        toUpdate!.notes = 'Same status update';
        await repository.upsertAttendance(toUpdate);

        // History should still only have 1 entry from the first insert
        final histories = await isar.attendanceHistorys.where().findAll();
        expect(histories.length, 1);
      },
    );

    test(
      'upserting existing attendance with DIFFERENT status creates new history',
      () async {
        final date = DateTime.now();
        final attendance = Attendance()
          ..subjectId = 1
          ..scheduleId = 1
          ..date = date
          ..status = AttendanceStatus.present;

        // First insert
        await repository.upsertAttendance(attendance);

        // Update with DIFFERENT status
        final toUpdate = await repository.getById(attendance.id);
        toUpdate!.status = AttendanceStatus.absent;
        await repository.upsertAttendance(toUpdate);

        // History should now have 2 entries
        final histories = await isar.attendanceHistorys
            .where()
            .sortByChangedAt()
            .findAll();
        expect(histories.length, 2);

        expect(histories[0].previousStatus, AttendanceStatus.pending);
        expect(histories[0].newStatus, AttendanceStatus.present);

        expect(histories[1].previousStatus, AttendanceStatus.present);
        expect(histories[1].newStatus, AttendanceStatus.absent);
      },
    );

    test(
      'upserting new attendance matching unique constraints updates existing and logs history',
      () async {
        final date = DateTime.utc(2023, 1, 1);
        final a1 = Attendance()
          ..subjectId = 1
          ..scheduleId = 2
          ..date = date
          ..status = AttendanceStatus.present;

        await repository.upsertAttendance(a1);

        // Create new instance with SAME composite key but different status
        final a2 = Attendance()
          ..subjectId = 1
          ..scheduleId = 2
          ..date = date
          ..status = AttendanceStatus.absent;

        await repository.upsertAttendance(a2);

        // Should be 1 record total
        final records = await isar.attendances.where().findAll();
        expect(records.length, 1);
        expect(records.first.status, AttendanceStatus.absent);

        // Should be 2 histories
        final histories = await isar.attendanceHistorys.where().findAll();
        expect(histories.length, 2);
      },
    );
  });

  Attendance mark(AttendanceStatus status) => Attendance()
    ..semesterId = 1
    ..subjectId = 2
    ..scheduleId = 3
    ..date = DateTime.utc(2026, 1, 1)
    ..status = status;
  test('undo a first mark once and keep the audit trail', () async {
    final row = mark(AttendanceStatus.present);
    final change = await repository.markWithUndo(row);
    expect(await repository.undoMark(change!), isTrue);
    expect(
      (await repository.getById(row.id))!.status,
      AttendanceStatus.pending,
    );
    expect(await repository.undoMark(change), isFalse);
    expect(await isar.attendanceHistorys.count(), 2);
  });
  test('undo restores original notes and holiday reason', () async {
    final row = mark(AttendanceStatus.holiday)
      ..notes = 'notes'
      ..holidayReason = 'Break';
    await repository.upsertAttendance(row);
    final change = await repository.markWithUndo(mark(AttendanceStatus.absent));
    expect(await repository.undoMark(change!), isTrue);
    final restored = await repository.getById(row.id);
    expect(restored!.status, AttendanceStatus.holiday);
    expect(restored.notes, 'notes');
    expect(restored.holidayReason, 'Break');
  });
  test('an old undo cannot overwrite a later edit', () async {
    final first = await repository.markWithUndo(mark(AttendanceStatus.present));
    await repository.markWithUndo(mark(AttendanceStatus.absent));
    await repository.markWithUndo(mark(AttendanceStatus.present));
    expect(await repository.undoMark(first!), isFalse);
  });

  group('Manual Attendance & Duplicate Prevention', () {
    test('addManualAttendance creates record and history entry', () async {
      final manual = Attendance()
        ..semesterId = 1
        ..subjectId = 10
        ..date = DateTime(2026, 2, 10)
        ..status = AttendanceStatus.present;

      await repository.addManualAttendance(manual);

      final saved = await repository.getById(manual.id);
      expect(saved, isNotNull);
      expect(saved!.scheduleId, isNull);
      expect(saved.status, AttendanceStatus.present);
      expect(AttendanceRepository.isExtraClass(saved), isFalse);
      expect(await isar.attendanceHistorys.count(), 1);
    });

    test(
      'prevents duplicate manual attendance on same calendar day (local vs UTC)',
      () async {
        final first = Attendance()
          ..semesterId = 1
          ..subjectId = 10
          ..date = DateTime(2026, 2, 10)
          ..status = AttendanceStatus.present;
        await repository.addManualAttendance(first);

        final duplicate = Attendance()
          ..semesterId = 1
          ..subjectId = 10
          ..date = DateTime.utc(2026, 2, 10)
          ..status = AttendanceStatus.absent;

        expect(
          () => repository.addManualAttendance(duplicate),
          throwsA(isA<DuplicateException>()),
        );
        expect(await isar.attendances.count(), 1);
      },
    );

    test(
      'prevents duplicate extra class attendance and tags extra class',
      () async {
        final extra = Attendance()
          ..semesterId = 1
          ..subjectId = 20
          ..date = DateTime(2026, 2, 12)
          ..status = AttendanceStatus.present;

        await repository.addManualAttendance(extra, isExtraClass: true);

        final saved = await repository.getById(extra.id);
        expect(saved, isNotNull);
        expect(AttendanceRepository.isExtraClass(saved!), isTrue);

        final duplicateExtra = Attendance()
          ..semesterId = 1
          ..subjectId = 20
          ..date = DateTime(2026, 2, 12)
          ..status = AttendanceStatus.present;

        expect(
          () => repository.addManualAttendance(
            duplicateExtra,
            isExtraClass: true,
          ),
          throwsA(isA<DuplicateException>()),
        );
      },
    );

    test('upsertAttendance prevents duplicate new manual record', () async {
      final scheduled = Attendance()
        ..semesterId = 1
        ..subjectId = 30
        ..scheduleId = 5
        ..date = DateTime(2026, 2, 14)
        ..status = AttendanceStatus.present;
      await repository.upsertAttendance(scheduled);

      final duplicateManual = Attendance()
        ..semesterId = 1
        ..subjectId = 30
        ..scheduleId = null
        ..date = DateTime(2026, 2, 14)
        ..status = AttendanceStatus.absent;

      expect(
        () => repository.upsertAttendance(duplicateManual),
        throwsA(isA<DuplicateException>()),
      );
    });

    test(
      'findExistingForSubjectOnDate ignores pending records by default',
      () async {
        final pending = Attendance()
          ..semesterId = 1
          ..subjectId = 40
          ..scheduleId = 7
          ..date = DateTime(2026, 2, 15)
          ..status = AttendanceStatus.pending;
        await repository.upsertAttendance(pending);

        final foundDefault = await repository.findExistingForSubjectOnDate(
          semesterId: 1,
          subjectId: 40,
          date: DateTime(2026, 2, 15),
        );
        expect(foundDefault, isNull);

        final foundIncludingPending = await repository
            .findExistingForSubjectOnDate(
              semesterId: 1,
              subjectId: 40,
              date: DateTime(2026, 2, 15),
              includePending: true,
            );
        expect(foundIncludingPending, isNotNull);
      },
    );
  });

  group('deleteOrphanedAttendances safety', () {
    test(
      'never deletes manual or marked records, only orphaned pending',
      () async {
        final manual = Attendance()
          ..semesterId = 1
          ..subjectId = 1
          ..scheduleId = null
          ..date = DateTime(2026, 1, 5)
          ..status = AttendanceStatus.present;
        final markedOrphan = Attendance()
          ..semesterId = 1
          ..subjectId = 1
          ..scheduleId = 999
          ..date = DateTime(2026, 1, 5)
          ..status = AttendanceStatus.absent;
        final pendingOrphan = Attendance()
          ..semesterId = 1
          ..subjectId = 1
          ..scheduleId = 998
          ..date = DateTime(2026, 1, 6)
          ..status = AttendanceStatus.pending;
        await isar.writeTxn(() async {
          await isar.attendances.putAll([manual, markedOrphan, pendingOrphan]);
        });

        final deleted = await repository.deleteOrphanedAttendances(1);

        expect(deleted, 1);
        expect(await repository.getById(manual.id), isNotNull);
        expect(await repository.getById(markedOrphan.id), isNotNull);
        expect(await repository.getById(pendingOrphan.id), isNull);
      },
    );
  });

  group('canonical calendar dates (local/UTC split)', () {
    test(
      'UTC-midnight mark updates local-midnight row, no duplicate',
      () async {
        final local = Attendance()
          ..semesterId = 1
          ..subjectId = 1
          ..scheduleId = 7
          ..date = DateTime(2026, 1, 5)
          ..status = AttendanceStatus.present;
        await isar.writeTxn(() async => isar.attendances.put(local));

        final utcMark = Attendance()
          ..semesterId = 1
          ..subjectId = 1
          ..scheduleId = 7
          ..date = DateTime.utc(2026, 1, 5)
          ..status = AttendanceStatus.absent;
        await repository.upsertAttendance(utcMark);

        final rows = await isar.attendances.where().findAll();
        expect(rows, hasLength(1));
        expect(rows.single.id, local.id);
        expect(rows.single.status, AttendanceStatus.absent);
        expect(rows.single.date, DateTime(2026, 1, 5));
        expect(rows.single.date.isUtc, isFalse);
      },
    );

    test('deleteAttendancesByDate removes both stored forms', () async {
      final local = Attendance()
        ..semesterId = 1
        ..subjectId = 1
        ..scheduleId = 7
        ..date = DateTime(2026, 1, 5)
        ..status = AttendanceStatus.present;
      final utc = Attendance()
        ..semesterId = 1
        ..subjectId = 2
        ..scheduleId = 8
        ..date = DateTime.utc(2026, 1, 5)
        ..status = AttendanceStatus.absent;
      final otherDay = Attendance()
        ..semesterId = 1
        ..subjectId = 1
        ..scheduleId = 7
        ..date = DateTime(2026, 1, 6)
        ..status = AttendanceStatus.present;
      await isar.writeTxn(
        () async => isar.attendances.putAll([local, utc, otherDay]),
      );

      await repository.deleteAttendancesByDate(DateTime(2026, 1, 5, 15, 30), 1);

      final rows = await isar.attendances.where().findAll();
      // In timezones west of UTC the UTC-midnight row displays as Jan 4,
      // so it belongs to that calendar day and must survive a Jan 5 clear.
      final utcDisplaysJan5 = DateTime.utc(2026, 1, 5).toLocal().day == 5;
      expect(rows.map((r) => r.id), contains(otherDay.id));
      expect(rows.map((r) => r.id), isNot(contains(local.id)));
      expect(rows.map((r) => r.id).contains(utc.id), isNot(utcDisplaysJan5));
    });

    test('fromMap canonicalizes restored dates to local midnight', () {
      final restored = Attendance.fromMap({
        'id': 3,
        'semesterId': 1,
        'subjectId': 1,
        'date': DateTime.utc(2026, 1, 5).millisecondsSinceEpoch,
        'status': 'present',
      });
      expect(restored.date.isUtc, isFalse);
      expect(restored.date.hour, 0);
      expect(restored.date.minute, 0);
    });
    test('markSelected rejects foreign subject/schedule (CORE-07)', () async {
      final subject = Subject()
        ..semesterId = 1
        ..name = 'Maths';
      await isar.writeTxn(() async => isar.subjects.put(subject));
      await expectLater(
        repository.markSelectedClassesStatus(
          date: DateTime(2026, 1, 5),
          semesterId: 2,
          status: AttendanceStatus.present,
          items: [
            (subjectId: subject.id, scheduleId: null, attendanceId: null),
          ],
        ),
        throwsArgumentError,
      );
      final schedule = Schedule()
        ..semesterId = 1
        ..subjectId = 999
        ..dayOfWeek = 1
        ..startTime = '09:00'
        ..endTime = '10:00';
      await isar.writeTxn(() async => isar.schedules.put(schedule));
      await expectLater(
        repository.markSelectedClassesStatus(
          date: DateTime(2026, 1, 5),
          semesterId: 1,
          status: AttendanceStatus.present,
          items: [
            (
              subjectId: subject.id,
              scheduleId: schedule.id,
              attendanceId: null,
            ),
          ],
        ),
        throwsArgumentError,
      );
      expect(await isar.attendances.where().findAll(), isEmpty);
      await repository.markSelectedClassesStatus(
        date: DateTime(2026, 1, 5),
        semesterId: 1,
        status: AttendanceStatus.present,
        items: [(subjectId: subject.id, scheduleId: null, attendanceId: null)],
      );
      expect(await isar.attendances.where().findAll(), hasLength(1));
    });
  });
  group('CORE2-08/09 merge and full-day undo', () {
    test('fresh status-change object preserves stored notes', () async {
      final date = DateTime(2026, 1, 5);
      final row = Attendance()
        ..semesterId = 1
        ..subjectId = 1
        ..scheduleId = 7
        ..date = date
        ..status = AttendanceStatus.present
        ..notes = 'lab shifted';
      await repository.upsertAttendance(row);
      final fresh = Attendance()
        ..semesterId = 1
        ..subjectId = 1
        ..scheduleId = 7
        ..date = date
        ..status = AttendanceStatus.absent;
      await repository.upsertAttendance(fresh);
      final saved = await repository.getById(row.id);
      expect(saved!.status, AttendanceStatus.absent);
      expect(saved.notes, 'lab shifted');
      expect(saved.createdAt, row.createdAt);
    });

    test('markFullDayStatus undo restores previous marks', () async {
      final monday = DateTime(2026, 1, 5);
      final subject = Subject()
        ..semesterId = 1
        ..name = 'Physics';
      final schedule = Schedule()
        ..semesterId = 1
        ..dayOfWeek = monday.weekday
        ..startTime = '09:00'
        ..endTime = '10:00';
      await isar.writeTxn(() async {
        await isar.subjects.put(subject);
        schedule.subjectId = subject.id;
        await isar.schedules.put(schedule);
      });
      final marked = Attendance()
        ..semesterId = 1
        ..subjectId = subject.id
        ..scheduleId = schedule.id
        ..date = monday
        ..status = AttendanceStatus.present
        ..notes = 'keep me';
      await repository.upsertAttendance(marked);

      final change = await repository.markFullDayStatus(
        monday,
        1,
        AttendanceStatus.holiday,
      );
      expect(change, isNotNull);
      expect(change!.changedCount, 1);
      expect(
        (await repository.getById(marked.id))!.status,
        AttendanceStatus.holiday,
      );

      expect(await repository.undoFullDay(change), isTrue);
      final restored = await repository.getById(marked.id);
      expect(restored!.status, AttendanceStatus.present);
      expect(restored.notes, 'keep me');
      // Second undo is a no-op: stamps moved on.
      expect(await repository.undoFullDay(change), isFalse);
    });

    test('full-day undo refuses after a later individual change', () async {
      final monday = DateTime(2026, 1, 5);
      final subject = Subject()
        ..semesterId = 1
        ..name = 'Chemistry';
      final schedule = Schedule()
        ..semesterId = 1
        ..dayOfWeek = monday.weekday
        ..startTime = '11:00'
        ..endTime = '12:00';
      await isar.writeTxn(() async {
        await isar.subjects.put(subject);
        schedule.subjectId = subject.id;
        await isar.schedules.put(schedule);
      });
      final change = await repository.markFullDayStatus(
        monday,
        1,
        AttendanceStatus.gt,
      );
      expect(change, isNotNull);
      final row = (await isar.attendances.where().findAll()).single;
      row.status = AttendanceStatus.absent;
      await repository.upsertAttendance(row);
      expect(await repository.undoFullDay(change!), isFalse);
      expect(
        (await repository.getById(row.id))!.status,
        AttendanceStatus.absent,
      );
    });
  });
}

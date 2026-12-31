import 'package:attendify/database/collections/subject_collection.dart';
import 'package:attendify/core/errors/app_exception.dart';
import 'package:attendify/database/collections/attendance_collection.dart';
import 'package:attendify/core/enums/attendance_status.dart';
import 'package:attendify/database/collections/schedule_collection.dart';
import 'package:attendify/database/repositories/schedule_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:isar_community/isar.dart';
import '../../helpers/isar_test_core.dart';

void main() {
  late Isar isar;
  late ScheduleRepository repository;

  setUpAll(() async {
    await initializeTestIsar();
    isar = await Isar.open(
      [ScheduleSchema, AttendanceSchema, SubjectSchema],
      directory: await testIsarDirectory(),
      name: 'schedule_test_db_${DateTime.now().microsecondsSinceEpoch}',
    );
    repository = ScheduleRepository(isar);
  });

  setUp(() async {
    await isar.writeTxn(
      () => isar.subjects.put(
        Subject()
          ..id = 1
          ..semesterId = 1
          ..name = 'Maths',
      ),
    );
  });
  tearDown(() async {
    await isar.writeTxn(() async {
      await isar.clear();
    });
  });

  tearDownAll(() async {
    await isar.close(deleteFromDisk: true);
  });

  Schedule slot(String start, String end) => Schedule()
    ..startTime = start
    ..endTime = end
    ..subjectId = 1
    ..semesterId = 1
    ..dayOfWeek = 2;

  test('rejects wrong semester and missing subject', () async {
    await expectLater(
      repository.create(slot('09:00', '10:00')..semesterId = 2),
      throwsA(isA<ValidationException>()),
    );
    await expectLater(
      repository.create(slot('09:00', '10:00')..subjectId = 2),
      throwsA(isA<ValidationException>()),
    );
  });
  test('conflicting photo import rolls back all rows', () async {
    await expectLater(
      repository.importClasses([
        slot('09:00', '10:00'),
        slot('09:59', '11:00'),
      ]),
      throwsA(isA<TimeConflictException>()),
    );
    expect(await repository.getByDay(1, 2), isEmpty);
  });
  test('concurrent overlapping saves only commit once', () async {
    Future<bool> attempt() async {
      try {
        await repository.create(slot('09:00', '10:00'));
        return true;
      } on TimeConflictException {
        return false;
      }
    }

    expect(
      await Future.wait([attempt(), attempt()]),
      unorderedEquals([true, false]),
    );
  });
  test(
    'removing a recurring class keeps attendance as a manual mark',
    () async {
      final entry = slot('10:00', '11:00');
      await repository.create(entry);
      final mark = Attendance()
        ..semesterId = 1
        ..subjectId = 1
        ..date = DateTime.utc(2026, 12, 1)
        ..scheduleId = entry.id
        ..status = AttendanceStatus.present;
      await isar.writeTxn(() => isar.attendances.put(mark));
      await repository.delete(entry.id);
      final saved = await isar.attendances.get(mark.id);
      expect(saved!.status, AttendanceStatus.present);
      expect(saved.scheduleId, isNull);
    },
  );
  group('ScheduleRepository CRUD', () {
    test('creates and fetches a schedule', () async {
      final schedule = Schedule()
        ..semesterId = 1
        ..subjectId = 1
        ..dayOfWeek = 1
        ..startTime = '09:00'
        ..endTime = '10:00'
        ..order = 0;

      await repository.create(schedule);

      final fetched = await repository.getById(schedule.id);
      expect(fetched, isNotNull);
      expect(fetched!.startTime, '09:00');
    });

    test('updateOrder reorders schedules correctly', () async {
      final s1 = Schedule()
        ..semesterId = 1
        ..subjectId = 1
        ..dayOfWeek = 1
        ..startTime = '09:00'
        ..endTime = '10:00'
        ..order = 0;
      final s2 = Schedule()
        ..semesterId = 1
        ..subjectId = 1
        ..dayOfWeek = 1
        ..startTime = '10:00'
        ..endTime = '11:00'
        ..order = 1;

      await repository.create(s1);
      await repository.create(s2);

      // Swap orders: s2 becomes 0, s1 becomes 1
      await repository.updateOrder([s2.id, s1.id]);

      final fetchedS1 = await repository.getById(s1.id);
      final fetchedS2 = await repository.getById(s2.id);

      expect(fetchedS1!.order, 1);
      expect(fetchedS2!.order, 0);
    });
  });
}

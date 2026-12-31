import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:isar_community/isar.dart';
import '../helpers/isar_test_core.dart';
import 'package:qr/qr.dart';
import 'package:attendify/core/enums/lecture_type.dart';
import 'package:attendify/database/collections/subject_collection.dart';
import 'package:attendify/database/collections/semester_collection.dart';
import 'package:attendify/database/collections/schedule_collection.dart';
import 'package:attendify/features/schedule/services/timetable_qr.dart';
import 'package:attendify/features/schedule/screens/timetable_qr_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const row = SharedClass(
    'Physics',
    1,
    '09:00',
    '10:00',
    LectureType.lab,
    'B2',
  );
  const second = SharedClass(
    'गणित',
    7,
    '11:00',
    '12:00',
    LectureType.lecture,
    '',
  );
  final rows = [row, second];
  test('round trip and split large timetables', () {
    final pages = TimetableQr.pages(List.generate(180, (i) => rows[i % 2]));
    expect(pages.length, greaterThan(1));
    final decoded = pages.expand(TimetableQr.decode).toList();
    expect(decoded.length, 180);
    expect(decoded[1].fields, second.fields);
    expect(decoded.first.fields, row.fields);
  });
  test('share only public class fields', () {
    final sub = Subject()
      ..id = 1
      ..semesterId = 1
      ..name = 'Physics'
      ..notes = 'private'
      ..facultyPhone = 'private';
    final slot = Schedule()
      ..semesterId = 1
      ..subjectId = 1
      ..startTime = '09:00'
      ..endTime = '10:00'
      ..facultyOverride = 'private';
    final data = TimetableQr.pages(
      TimetableQr.exportRows([sub], [slot], 1),
    ).single;
    expect(
      utf8.decode(
        zlib.decode(
          base64Url.decode(data.substring(TimetableQr.prefix.length)),
        ),
      ),
      isNot(contains('private')),
    );
  });
  test('pages carry set identity and export skips invalid rows', () {
    final pages = TimetableQr.pages(List.generate(180, (i) => rows[i % 2]));
    final first = TimetableQr.decodePage(pages.first);
    final last = TimetableQr.decodePage(pages.last);
    expect(first.setId, isNotNull);
    expect(first.setId, last.setId);
    expect(first.page, 1);
    expect(last.page, pages.length);
    expect(first.pages, pages.length);

    final good = Subject()
      ..id = 1
      ..semesterId = 1
      ..name = 'Physics';
    final bad = Subject()
      ..id = 2
      ..semesterId = 1
      ..name = 'x' * 61;
    Schedule slot(int subjectId) => Schedule()
      ..semesterId = 1
      ..subjectId = subjectId
      ..startTime = '09:00'
      ..endTime = '10:00';
    final exported = TimetableQr.exportResult(
      [good, bad],
      [slot(1), slot(2)],
      1,
    );
    expect(exported.rows.length, 1);
    expect(exported.skipped, 1);
  });
  test('reject invalid scans, oversized content and times', () {
    for (final raw in [
      'https://example.org',
      'ATTENDIFY:TT1:bad',
      TimetableQr.prefix +
          base64Url.encode(zlib.encode(List.filled(70000, 65))),
    ]) {
      expect(() => TimetableQr.decode(raw), throwsFormatException);
    }
    expect(
      () => SharedClass.parse(['A', 2, '24:10', '25:00', 'lab', '']),
      throwsFormatException,
    );
    expect(
      () => SharedClass.parse(['A', 2, '11:00', '10:00', 'lab', '']),
      throwsFormatException,
    );
  });
  test('overlap, repeat and archived subject are skipped', () {
    final result = TimetablePreview.plan(
      1,
      [
        row,
        row,
        const SharedClass('A', 1, '09:15', '10:15', LectureType.lab, ''),
        second,
      ],
      [
        Subject()
          ..semesterId = 1
          ..name = 'गणित'
          ..isActive = false,
      ],
      [],
    );
    expect(result.items.map((i) => i.decision), [
      SlotDecision.add,
      SlotDecision.duplicate,
      SlotDecision.conflict,
      SlotDecision.archived,
    ]);
  });
  test('Isar preview, rollback, merge and repeated scan', () async {
    await initializeTestIsar();
    final db = await Isar.open(
      [SubjectSchema, SemesterSchema, ScheduleSchema],
      directory: await testIsarDirectory(),
      name: 'qr_test_db_${DateTime.now().microsecondsSinceEpoch}',
    );
    addTearDown(() => db.close(deleteFromDisk: true));
    await db.writeTxn(() async {
      await db.semesters.put(
        Semester()
          ..id = 1
          ..name = 'Semester'
          ..startDate = DateTime(2026),
      );
      await db.subjects.put(
        Subject()
          ..name = 'physics'
          ..semesterId = 1
          ..goalPercentage = 90,
      );
    });
    final plan = TimetablePreview.load(
      db,
      1,
      TimetableQr.decode(TimetableQr.pages(rows).single),
    );
    expect(plan.newSubjects.length, 1);
    expect(await db.schedules.count(), 0);
    var n = 0;
    await expectLater(
      plan.save(db, goal: 80, stillActive: () => ++n == 1),
      throwsStateError,
    );
    expect(await db.schedules.count(), 0);
    expect(await db.subjects.count(), 1);
    expect(await plan.save(db, goal: 80, stillActive: () => true), 2);
    expect(await db.subjects.count(), 2);
    expect(
      (await db.subjects.where().findAll()).map((s) => s.goalPercentage),
      unorderedEquals([90, 80]),
    );
    expect(TimetablePreview.load(db, 1, rows).added, 0);
    await expectLater(
      plan.save(db, goal: 80, stillActive: () => true),
      throwsStateError,
    );
    expect(await db.schedules.count(), 2);
  });
  test('render a shareable full-week PNG', () async {
    final payload = TimetableQr.pages(
      List.generate(
        35,
        (i) => SharedClass(
          'Course ${i % 7}',
          i ~/ 7 + 1,
          '${(9 + i % 7).toString().padLeft(2, '0')}:00',
          '${10 + i % 7}:00',
          LectureType.lecture,
          'Room ${i % 5}',
        ),
      ),
    ).single;
    final bytes = await TimetablePainter(
      QrImage(
        QrCode.fromData(
          data: payload,
          errorCorrectLevel: QrErrorCorrectLevel.M,
        ),
      ),
    ).png();
    expect(bytes.take(4), [137, 80, 78, 71]);
    if (Platform.environment['ATTENDIFY_QR_FIXTURE'] == '1') {
      await File('qr_verify/sample.png').writeAsBytes(bytes);
      await File('qr_verify/sample.txt').writeAsString(payload);
    }
  });
}

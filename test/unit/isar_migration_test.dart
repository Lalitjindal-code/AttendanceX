import 'dart:io';

import 'package:attendify/database/collections/attendance_collection.dart';
import 'package:attendify/database/isar_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:isar_community/isar.dart';
import '../helpers/isar_test_core.dart';

void main() {
  test('pre-v2 store migrates: rows kept, dateKey/slotKey assigned', () async {
    await initializeTestIsar();
    final dir = await testIsarDirectory();
    final name = 'legacy_migration_${DateTime.now().microsecondsSinceEpoch}';

    // Build a genuine pre-v2 store: legacy schema, rows imported as
    // JSON (the legacy Dart serializer no longer exists).
    final legacy = await Isar.open(
      [legacyAttendanceSchemaV1],
      directory: dir,
      name: name,
    );
    await legacy.writeTxn(() async {
      await legacy.attendances.importJson([
        {
          'id': 1,
          'semesterId': 1,
          'subjectId': 10,
          'scheduleId': 5,
          'date': DateTime(2026, 1, 5).microsecondsSinceEpoch,
          'status': 'present',
          'createdAt': DateTime(2026, 1, 5, 9).microsecondsSinceEpoch,
          'updatedAt': DateTime(2026, 1, 5, 9).microsecondsSinceEpoch,
        },
        {
          'id': 2,
          'semesterId': 1,
          'subjectId': 10,
          'scheduleId': null,
          'date': DateTime(2026, 1, 5).microsecondsSinceEpoch,
          'status': 'absent',
          'createdAt': DateTime(2026, 1, 5, 10).microsecondsSinceEpoch,
          'updatedAt': DateTime(2026, 1, 5, 10).microsecondsSinceEpoch,
        },
        {
          'id': 3,
          'semesterId': 1,
          'subjectId': 10,
          'scheduleId': 5,
          'date': DateTime(2026, 1, 6).microsecondsSinceEpoch,
          'status': 'medical',
          'createdAt': DateTime(2026, 1, 6, 9).microsecondsSinceEpoch,
          'updatedAt': DateTime(2026, 1, 6, 9).microsecondsSinceEpoch,
        },
      ]);
    });
    await legacy.close();

    // Opening through IsarService must migrate instead of failing on
    // the new unique index.
    await IsarService.instance.initialize(directory: dir, name: name);
    try {
      final rows = await IsarService.instance.isar.attendances.where().findAll()
        ..sort((a, b) => a.id.compareTo(b.id));
      expect(rows, hasLength(3));
      expect(rows.map((r) => r.dateKey), [
        '2026-01-05',
        '2026-01-05',
        '2026-01-06',
      ]);
      expect(rows.map((r) => r.slotKey), ['s5', 'm0', 's5']);
      expect(rows.every((r) => !r.date.isUtc), isTrue);
      // Rescue file cleaned up after successful import.
      expect(
        File('$dir/$name-attendance-v1-rescue.json').existsSync(),
        isFalse,
      );
    } finally {
      await IsarService.instance.close();
      await Directory(dir).delete(recursive: true);
    }
  });
}

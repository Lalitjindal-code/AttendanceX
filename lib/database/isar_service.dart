import 'dart:convert';
import 'dart:io' show File;

import 'package:isar_community/isar.dart';
import 'package:path_provider/path_provider.dart';
import '../core/config/app_config.dart';
import '../core/utils/date_key.dart';
import 'attendance_identity.dart';
import 'collections/attendance_collection.dart';
import 'collections/attendance_history_collection.dart';
import 'collections/schedule_collection.dart';
import 'collections/subject_collection.dart';
import 'collections/academic_task_collection.dart';
import 'collections/profile_collection.dart';
import 'collections/semester_collection.dart';

/// Singleton service that manages the Isar database instance lifecycle.
///
/// Call [initialize] once in [main] before [runApp].
/// Access the database via [isar] from anywhere after initialization.
///
/// The singleton pattern prevents multiple database instances from being
/// opened simultaneously, which Isar does not support.
class IsarService {
  IsarService._();

  static final IsarService _instance = IsarService._();

  /// The global singleton instance.
  static IsarService get instance => _instance;

  Isar? _isar;

  /// The open [Isar] database instance.
  ///
  /// Throws [StateError] if accessed before [initialize] completes.
  Isar get isar {
    final db = _isar;
    if (db == null || !db.isOpen) {
      throw StateError(
        'IsarService.initialize() must complete before accessing .isar.',
      );
    }
    return db;
  }

  /// Whether the database has been initialized and is currently open.
  bool get isOpen => _isar != null && _isar!.isOpen;

  // Lifecycle operations are serialized: a concurrent initialize()/close()
  // (session switch racing a background widget callback) must never open
  // two stores or close a store another caller is opening.
  Future<void> _tail = Future.value();

  Future<void> _enqueue(Future<void> Function() operation) {
    final run = _tail.then((_) => operation());
    _tail = run.catchError((_) {});
    return run;
  }

  /// Opens the Isar database with all seven registered collections.
  ///
  /// Safe to call multiple times — subsequent calls are no-ops if already
  /// open with the same name, and throw if a different store is open.
  /// Stores the database in [getApplicationDocumentsDirectory].
  Future<void> initialize({String? directory, String? name}) {
    return _enqueue(() => _initializeNow(directory: directory, name: name));
  }

  Future<void> _initializeNow({String? directory, String? name}) async {
    if (isOpen) {
      final requested = name ?? AppConfig.isarDbName;
      if (_isar!.name != requested) {
        throw StateError(
          'IsarService already open as "${_isar!.name}"; '
          'close() before opening "$requested".',
        );
      }
      return;
    }

    final dirPath =
        directory ?? (await getApplicationDocumentsDirectory()).path;
    final dbName = name ?? AppConfig.isarDbName;
    final schemas = [
      ProfileSchema,
      SemesterSchema,
      SubjectSchema,
      ScheduleSchema,
      AttendanceSchema,
      AttendanceHistorySchema,
      AcademicTaskSchema,
    ];

    try {
      _isar = await Isar.open(schemas, directory: dirPath, name: dbName);
    } on IsarError {
      // A pre-v2 store cannot open under the v2 schema: building the
      // unique (subjectId, dateKey, slotKey) index over rows whose new
      // keys are still null violates uniqueness (Isar indexes nulls).
      // Migrate via the legacy schema instead of trapping the data.
      _isar = await _migrateLegacyAttendance(
        schemas: schemas,
        directory: dirPath,
        name: dbName,
      );
    }
    await _restoreRescueIfNeeded(_isar!, dirPath, dbName);
    await _backfillAttendanceIdentity(_isar!);
  }

  static File _rescueFile(String directory, String name) =>
      File('$directory/$name-attendance-v1-rescue.json');

  /// Pre-v2 -> v2 attendance migration.
  ///
  /// Opens the store with the legacy Attendance schema (no dateKey /
  /// slotKey, no unique index), exports every attendance row to a rescue
  /// file, clears the collection, then reopens with the v2 schema and
  /// re-imports the rows with identities assigned. The rescue file is
  /// written before anything is cleared and only deleted after a
  /// successful import, so a crash mid-migration is recovered by
  /// [_restoreRescueIfNeeded] on the next launch. No row is dropped:
  /// duplicate legacy slots are demoted to manual slots.
  static Future<Isar> _migrateLegacyAttendance({
    required List<CollectionSchema<dynamic>> schemas,
    required String directory,
    required String name,
  }) async {
    final legacySchemas = [
      for (final schema in schemas)
        if (schema.name == 'Attendance') legacyAttendanceSchemaV1 else schema,
    ];
    final legacy = await Isar.open(
      legacySchemas,
      directory: directory,
      name: name,
    );
    try {
      final exported = await legacy.attendances.where().exportJson();
      await _rescueFile(
        directory,
        name,
      ).writeAsString(jsonEncode(exported), flush: true);
      await legacy.writeTxn(() async {
        await legacy.attendances.clear();
      });
    } finally {
      await legacy.close();
    }
    final migrated = await Isar.open(schemas, directory: directory, name: name);
    await _importRescue(migrated, directory, name);
    return migrated;
  }

  static Future<void> _restoreRescueIfNeeded(
    Isar isar,
    String directory,
    String name,
  ) async {
    // Only an empty collection can be a crashed migration; never
    // overwrite live rows with a stale rescue file.
    if (!await _rescueFile(directory, name).exists()) return;
    if (await isar.attendances.count() > 0) return;
    await _importRescue(isar, directory, name);
  }

  static Future<void> _importRescue(
    Isar isar,
    String directory,
    String name,
  ) async {
    final file = _rescueFile(directory, name);
    if (!await file.exists()) return;
    final decoded = jsonDecode(await file.readAsString()) as List<dynamic>;
    final rows = <Attendance>[];
    for (final entry in decoded) {
      final map = Map<String, dynamic>.from(entry as Map);
      // Isar exportJson writes DateTimes as epoch microseconds; fromMap
      // speaks epoch milliseconds.
      for (final field in const ['date', 'createdAt', 'updatedAt']) {
        final value = map[field];
        if (value is num) {
          map[field] = value ~/ 1000;
        } else if (value is String) {
          map[field] = DateTime.parse(value).millisecondsSinceEpoch;
        }
      }
      rows.add(Attendance.fromMap(map));
    }
    // Legacy duplicates of one scheduled slot must not fail the import:
    // keep the first, demote later ones to manual slots.
    final taken = <String>{};
    for (final row in rows) {
      final slot = row.slotKey;
      if (slot != null && !taken.add('${row.subjectId}|${row.dateKey}|$slot')) {
        row.slotKey = null;
      }
    }
    assignMissingAttendanceSlotKeys(rows);
    await isar.writeTxn(() async {
      await isar.attendances.putAll(rows);
    });
    await file.delete();
  }

  /// Schema v2 backfill: pre-v2 attendance rows have no dateKey/slotKey.
  /// Assign the canonical local dateKey and a slot identity (scheduled
  /// slot, or the next free manual slot for that subject + date) so the
  /// unique (subjectId, dateKey, slotKey) index covers every row. Rows
  /// that already carry both keys are untouched; if legacy duplicates of
  /// the same scheduled slot exist, later ones are demoted to manual
  /// slots instead of failing the open. Nothing is deleted.
  static Future<void> _backfillAttendanceIdentity(Isar isar) async {
    final rows = await isar.attendances.where().findAll();
    final needsWork = rows.any((r) => r.dateKey == null || r.slotKey == null);
    final history = await isar.attendanceHistorys.where().findAll();
    final historyNeedsWork = history.any((h) => h.dateKey == null);
    if (!needsWork && !historyNeedsWork) return;
    await isar.writeTxn(() async {
      final taken = <String>{
        for (final r in rows)
          if (r.dateKey != null && r.slotKey != null)
            '${r.subjectId}|${r.dateKey}|${r.slotKey}',
      };
      final changed = <Attendance>[];
      for (final r in rows) {
        if (r.dateKey != null && r.slotKey != null) continue;
        r.date = localCalendarDay(r.date);
        r.dateKey ??= localDateKey(r.date);
        var slot =
            r.slotKey ?? (r.scheduleId != null ? 's${r.scheduleId}' : null);
        if (slot == null ||
            taken.contains('${r.subjectId}|${r.dateKey}|$slot')) {
          var n = 0;
          while (taken.contains('${r.subjectId}|${r.dateKey}|m$n')) {
            n++;
          }
          slot = 'm$n';
        }
        r.slotKey = slot;
        taken.add('${r.subjectId}|${r.dateKey}|$slot');
        changed.add(r);
      }
      if (changed.isNotEmpty) await isar.attendances.putAll(changed);
      final changedHistory = <AttendanceHistory>[];
      for (final h in history) {
        if (h.dateKey != null) continue;
        h.date = localCalendarDay(h.date);
        h.dateKey = localDateKey(h.date);
        changedHistory.add(h);
      }
      if (changedHistory.isNotEmpty) {
        await isar.attendanceHistorys.putAll(changedHistory);
      }
    });
  }

  /// Closes the database connection.
  ///
  /// Should only be called during app disposal or test teardown.
  /// After calling this, [initialize] must be called again before use.
  Future<void> close() => _enqueue(_closeNow);

  Future<void> _closeNow() async {
    await _isar?.close();
    _isar = null;
  }

  /// Deletes a named store from disk (account-deletion local wipe).
  Future<void> wipeStore(String name) {
    return _enqueue(() async {
      await _closeNow();
      await _initializeNow(name: name);
      await _isar?.close(deleteFromDisk: true);
      _isar = null;
    });
  }
}

/// The pre-v2 Attendance schema (no dateKey/slotKey, no unique index),
/// used only to open and export a legacy store during migration.
/// Serialize/deserialize are never called: migration reads via
/// exportJson and clears the collection, both native operations.
/// Property/index ids match the last v1 generated schema exactly.
/// Exposed so migration tests can build a genuine pre-v2 store.
final CollectionSchema<Attendance> legacyAttendanceSchemaV1 = CollectionSchema(
  name: 'Attendance',
  id: 4618409064190326501,
  properties: const {
    'createdAt': PropertySchema(
      id: 0,
      name: 'createdAt',
      type: IsarType.dateTime,
    ),
    'date': PropertySchema(id: 1, name: 'date', type: IsarType.dateTime),
    'examType': PropertySchema(
      id: 2,
      name: 'examType',
      type: IsarType.string,
      enumMap: {
        'midSem1': 'midSem1',
        'midSem2': 'midSem2',
        'endSem': 'endSem',
        'practicalExam': 'practicalExam',
      },
    ),
    'holidayReason': PropertySchema(
      id: 3,
      name: 'holidayReason',
      type: IsarType.string,
    ),
    'notes': PropertySchema(id: 4, name: 'notes', type: IsarType.string),
    'scheduleId': PropertySchema(
      id: 5,
      name: 'scheduleId',
      type: IsarType.long,
    ),
    'semesterId': PropertySchema(
      id: 6,
      name: 'semesterId',
      type: IsarType.long,
    ),
    'status': PropertySchema(
      id: 7,
      name: 'status',
      type: IsarType.string,
      enumMap: {
        'present': 'present',
        'absent': 'absent',
        'medical': 'medical',
        'gt': 'gt',
        'holiday': 'holiday',
        'exam': 'exam',
        'pending': 'pending',
      },
    ),
    'subjectId': PropertySchema(id: 8, name: 'subjectId', type: IsarType.long),
    'updatedAt': PropertySchema(
      id: 9,
      name: 'updatedAt',
      type: IsarType.dateTime,
    ),
  },
  estimateSize: (_, __, ___) => throw UnimplementedError(),
  serialize: (_, __, ___, ____) => throw UnimplementedError(),
  deserialize: (_, __, ___, ____) => throw UnimplementedError(),
  deserializeProp: (_, __, ___, ____) => throw UnimplementedError(),
  idName: 'id',
  indexes: const {
    'semesterId': IndexSchema(
      id: -4385212551819087598,
      name: 'semesterId',
      unique: false,
      replace: false,
      properties: [
        IndexPropertySchema(
          name: 'semesterId',
          type: IndexType.value,
          caseSensitive: false,
        ),
      ],
    ),
    'date': IndexSchema(
      id: -7552997827385218417,
      name: 'date',
      unique: false,
      replace: false,
      properties: [
        IndexPropertySchema(
          name: 'date',
          type: IndexType.value,
          caseSensitive: false,
        ),
      ],
    ),
    'subjectId': IndexSchema(
      id: 440306668014799972,
      name: 'subjectId',
      unique: false,
      replace: false,
      properties: [
        IndexPropertySchema(
          name: 'subjectId',
          type: IndexType.value,
          caseSensitive: false,
        ),
      ],
    ),
    'scheduleId': IndexSchema(
      id: 1899306264659753312,
      name: 'scheduleId',
      unique: false,
      replace: false,
      properties: [
        IndexPropertySchema(
          name: 'scheduleId',
          type: IndexType.value,
          caseSensitive: false,
        ),
      ],
    ),
  },
  links: const {},
  embeddedSchemas: const {},
  getId: (attendance) => attendance.id,
  getLinks: (_) => const [],
  attach: (_, __, ___) {},
  version: '3.3.2',
);

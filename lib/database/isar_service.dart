import 'package:isar_community/isar.dart';
import 'package:path_provider/path_provider.dart';
import '../core/config/app_config.dart';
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

    _isar = await Isar.open(
      [
        ProfileSchema,
        SemesterSchema,
        SubjectSchema,
        ScheduleSchema,
        AttendanceSchema,
        AttendanceHistorySchema,
        AcademicTaskSchema,
      ],
      directory: dirPath,
      name: name ?? AppConfig.isarDbName,
    );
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

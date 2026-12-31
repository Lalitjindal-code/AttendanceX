import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import '../models/backup_model.dart';
import '../repositories/backup_repository.dart';
import '../../../database/collections/academic_task_collection.dart';
import '../../../database/collections/attendance_collection.dart';
import '../../../database/collections/attendance_history_collection.dart';
import '../../../database/collections/schedule_collection.dart';
import '../../../database/collections/subject_collection.dart';
import '../../../database/collections/profile_collection.dart';
import '../../../database/collections/semester_collection.dart';
import 'package:attendify/core/models/app_settings.dart';

class BackupEngine {
  BackupEngine(this._repository);

  final BackupRepository _repository;

  /// Generates a complete backup and writes it to [path].
  Future<void> exportBackup({
    required String path,
    required List<Profile> profiles,
    required List<Semester> semesters,
    required List<Subject> subjects,
    required List<Schedule> schedules,
    required List<Attendance> attendanceRecords,
    required List<AttendanceHistory> attendanceHistory,
    required List<AcademicTask> tasks,
    required AppSettings settings,
    required String appVersion,
    required int databaseVersion,
    int? activeProfileId,
    int? activeSemesterId,
    void Function(double)? onProgress,
  }) async {
    onProgress?.call(0.1);

    // Create the uncompressed payload
    final backupModel = BackupModel(
      metadata: BackupMetadata(
        version: 1, // Backup format version
        appVersion: appVersion,
        databaseVersion: databaseVersion,
        createdAt: DateTime.now(),
        platform: kIsWeb ? 'web' : Platform.operatingSystem,
        checksum: '', // Placeholder, will be computed later
        compressionType: 'gzip',
        activeProfileId: activeProfileId,
        activeSemesterId: activeSemesterId,
      ),
      profiles: profiles,
      semesters: semesters,
      subjects: subjects,
      schedules: schedules,
      attendanceRecords: attendanceRecords,
      attendanceHistory: attendanceHistory,
      tasks: tasks,
      settings: settings,
    );

    onProgress?.call(0.3);

    // Compute in background isolate
    final compressedBytes = await compute(_compressBackup, backupModel.toMap());

    onProgress?.call(0.8);

    // Write to repository
    await _repository.writeBackup(path, compressedBytes);

    onProgress?.call(1.0);
  }

  /// Dry-run reads a backup and returns its metadata for preview.
  /// Throws an Exception if the file is invalid, corrupted, or unsupported.
  Future<BackupMetadata> getRestorePreview(String path) async {
    final bytes = await _repository.readBackup(path);
    final map = await compute(_decompressBackup, bytes);

    if (!map.containsKey('metadata')) {
      throw Exception('Invalid backup format: Missing metadata.');
    }

    final metadata = BackupMetadata.fromMap(map['metadata']);
    return metadata;
  }

  /// Validates and parses the backup. Returns the complete BackupModel.
  /// Does NOT write to the database. The caller handles the transactional restore.
  Future<BackupModel> parseAndValidateBackup(String path) async {
    final bytes = await _repository.readBackup(path);
    final map = await compute(_decompressBackup, bytes);

    if (!map.containsKey('metadata') || !map.containsKey('data')) {
      throw Exception('Invalid backup format: Corrupted structure.');
    }

    final data = map['data'];
    if (data is! Map ||
        map['metadata']['version'] != 1 ||
        ![
          'subjects',
          'schedules',
          'attendanceRecords',
        ].every((key) => data[key] is List) ||
        data.containsKey('profiles') != data.containsKey('semesters')) {
      throw const FormatException('Invalid backup data or unsupported version');
    }
    final backupModel = BackupModel.fromMap(map);
    return backupModel;
  }

  /// Generates a readable JSON backup and writes it to [path].
  Future<void> exportJsonBackup({
    required String path,
    required List<Profile> profiles,
    required List<Semester> semesters,
    required List<Subject> subjects,
    required List<Schedule> schedules,
    required List<Attendance> attendanceRecords,
    required List<AttendanceHistory> attendanceHistory,
    required List<AcademicTask> tasks,
    required AppSettings settings,
    required String appVersion,
    required int databaseVersion,
    int? activeProfileId,
    int? activeSemesterId,
    void Function(double)? onProgress,
  }) async {
    onProgress?.call(0.1);

    final backupModel = BackupModel(
      metadata: BackupMetadata(
        version: 1,
        appVersion: appVersion,
        databaseVersion: databaseVersion,
        createdAt: DateTime.now(),
        platform: kIsWeb ? 'web' : Platform.operatingSystem,
        checksum: '',
        compressionType: 'none',
        activeProfileId: activeProfileId,
        activeSemesterId: activeSemesterId,
      ),
      profiles: profiles,
      semesters: semesters,
      subjects: subjects,
      schedules: schedules,
      attendanceRecords: attendanceRecords,
      attendanceHistory: attendanceHistory,
      tasks: tasks,
      settings: settings,
    );

    onProgress?.call(0.3);

    final jsonBytes = await compute(_serializeJson, backupModel.toMap());

    onProgress?.call(0.8);

    await _repository.writeBackup(path, jsonBytes);

    onProgress?.call(1.0);
  }

  Future<Uint8List> getJsonBackupBytes({
    required List<Profile> profiles,
    required List<Semester> semesters,
    required List<Subject> subjects,
    required List<Schedule> schedules,
    required List<Attendance> attendanceRecords,
    required List<AttendanceHistory> attendanceHistory,
    required List<AcademicTask> tasks,
    required AppSettings settings,
    required String appVersion,
    required int databaseVersion,
    int? activeProfileId,
    int? activeSemesterId,
    void Function(double)? onProgress,
  }) async {
    onProgress?.call(0.1);

    final backupModel = BackupModel(
      metadata: BackupMetadata(
        version: 1,
        appVersion: appVersion,
        databaseVersion: databaseVersion,
        createdAt: DateTime.now(),
        platform: kIsWeb ? 'web' : Platform.operatingSystem,
        checksum: '',
        compressionType: 'none',
        activeProfileId: activeProfileId,
        activeSemesterId: activeSemesterId,
      ),
      profiles: profiles,
      semesters: semesters,
      subjects: subjects,
      schedules: schedules,
      attendanceRecords: attendanceRecords,
      attendanceHistory: attendanceHistory,
      tasks: tasks,
      settings: settings,
    );

    onProgress?.call(0.5);

    final jsonBytes = await compute(_serializeJson, backupModel.toMap());

    onProgress?.call(1.0);
    return Uint8List.fromList(jsonBytes);
  }

  Future<Uint8List> getBackupBytes({
    required List<Profile> profiles,
    required List<Semester> semesters,
    required List<Subject> subjects,
    required List<Schedule> schedules,
    required List<Attendance> attendanceRecords,
    required List<AttendanceHistory> attendanceHistory,
    required List<AcademicTask> tasks,
    required AppSettings settings,
    required String appVersion,
    required int databaseVersion,
    int? activeProfileId,
    int? activeSemesterId,
    void Function(double)? onProgress,
  }) async {
    onProgress?.call(0.1);

    final backupModel = BackupModel(
      metadata: BackupMetadata(
        version: 1,
        appVersion: appVersion,
        databaseVersion: databaseVersion,
        createdAt: DateTime.now(),
        platform: kIsWeb ? 'web' : Platform.operatingSystem,
        checksum: '',
        compressionType: 'gzip',
        activeProfileId: activeProfileId,
        activeSemesterId: activeSemesterId,
      ),
      profiles: profiles,
      semesters: semesters,
      subjects: subjects,
      schedules: schedules,
      attendanceRecords: attendanceRecords,
      attendanceHistory: attendanceHistory,
      tasks: tasks,
      settings: settings,
    );

    onProgress?.call(0.3);

    final compressedBytes = await compute(_compressBackup, backupModel.toMap());

    onProgress?.call(1.0);
    return Uint8List.fromList(compressedBytes);
  }
}

// ── Isolates ─────────────────────────────────────────────────────────────────

List<int> _serializeJson(Map<String, dynamic> rawMap) {
  rawMap['metadata']['checksum'] = sha256
      .convert(utf8.encode(json.encode(rawMap)))
      .toString();
  final jsonString = const JsonEncoder.withIndent('  ').convert(rawMap);
  return utf8.encode(jsonString);
}

List<int> _compressBackup(Map<String, dynamic> rawMap) {
  // First, serialize to JSON string
  final jsonString = json.encode(rawMap);
  final jsonBytes = utf8.encode(jsonString);

  // Compute checksum of the raw JSON
  final checksum = sha256.convert(jsonBytes).toString();

  // Inject the checksum into the metadata
  rawMap['metadata']['checksum'] = checksum;

  // Re-encode with checksum
  final finalJsonString = json.encode(rawMap);
  final finalJsonBytes = utf8.encode(finalJsonString);

  // Compress using GZIP
  final compressedBytes = gzip.encode(finalJsonBytes);
  return compressedBytes;
}

Map<String, dynamic> _decompressBackup(List<int> compressedBytes) {
  const maxSize = 32 * 1024 * 1024;
  if (compressedBytes.length > maxSize) {
    throw const FormatException('File too large');
  }
  final binary =
      compressedBytes.length >= 2 &&
      compressedBytes[0] == 31 &&
      compressedBytes[1] == 139;
  String jsonString;

  try {
    // Try to Decompress GZIP
    final sink = _LimitedBytes(maxSize);
    final decoder = gzip.decoder.startChunkedConversion(sink);
    decoder.add(compressedBytes);
    decoder.close();
    final decompressedBytes = sink.bytes;
    jsonString = utf8.decode(decompressedBytes);
  } catch (e) {
    if (binary) rethrow;
    // Fallback to plain JSON (for .json backups)
    try {
      jsonString = utf8.decode(compressedBytes);
    } catch (_) {
      throw Exception(
        'Invalid backup format: Not GZIP and not valid UTF-8 JSON.',
      );
    }
  }

  // Decode JSON
  final map = json.decode(jsonString) as Map<String, dynamic>;

  // Check if it has metadata
  if (!map.containsKey('metadata')) {
    throw Exception('Invalid backup format: Missing metadata.');
  }

  // Validate checksum only if compressionType is 'gzip' or checksum exists and is not empty
  final metadata = map['metadata'] as Map<String, dynamic>;
  final compressionType = metadata['compressionType'] as String? ?? 'gzip';
  final storedChecksum = metadata['checksum'] as String? ?? '';

  if (storedChecksum.isEmpty) {
    // Every current backup format writes a checksum; a missing one means
    // the file was tampered with or hand-crafted. Reject instead of
    // restoring unverified data.
    throw const FormatException(
      'Missing backup checksum. This backup cannot be verified.',
    );
  }
  if (binary && compressionType != 'gzip') {
    throw const FormatException('Missing backup checksum');
  }
  if (storedChecksum.isNotEmpty) {
    // Temporarily clear checksum to re-calculate
    map['metadata']['checksum'] = '';
    final rawJsonBytes = utf8.encode(json.encode(map));
    final computedChecksum = sha256.convert(rawJsonBytes).toString();

    // Put it back
    map['metadata']['checksum'] = storedChecksum;

    if (storedChecksum != computedChecksum) {
      throw Exception(
        'Backup checksum validation failed. The file may be corrupted.',
      );
    }
  }

  return map;
}

class _LimitedBytes implements Sink<List<int>> {
  final int limit;
  final bytes = <int>[];
  _LimitedBytes(this.limit);
  @override
  void add(List<int> chunk) {
    if (chunk.length + bytes.length > limit) {
      throw const FormatException('Backup too large');
    }
    bytes.addAll(chunk);
  }

  @override
  void close() {}
}

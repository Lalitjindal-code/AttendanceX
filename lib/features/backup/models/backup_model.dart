import 'dart:convert';
import '../../../database/collections/academic_task_collection.dart';
import '../../../database/collections/attendance_collection.dart';
import '../../../database/collections/attendance_history_collection.dart';
import '../../../database/collections/schedule_collection.dart';
import '../../../database/collections/subject_collection.dart';
import '../../../database/collections/profile_collection.dart';
import '../../../database/collections/semester_collection.dart';
import 'package:attendify/core/models/app_settings.dart';
import '../../../core/enums/attendance_status.dart';
import '../../../core/enums/task_type.dart';
import '../../../database/attendance_identity.dart';

/// Metadata describing the backup file.
class BackupMetadata {
  BackupMetadata({
    required this.version,
    required this.appVersion,
    required this.databaseVersion,
    required this.createdAt,
    required this.platform,
    required this.checksum,
    required this.compressionType,
    this.activeProfileId,
    this.activeSemesterId,
    this.reservedFutureFields = const {},
    this.cloudMetadata = const {},
  });

  final int version;
  final String appVersion;
  final int databaseVersion;
  final DateTime createdAt;
  final String platform;
  final String checksum;
  final String compressionType;
  final int? activeProfileId;
  final int? activeSemesterId;
  final Map<String, dynamic> reservedFutureFields;
  final Map<String, dynamic> cloudMetadata;

  Map<String, dynamic> toMap() {
    return {
      'version': version,
      'appVersion': appVersion,
      'databaseVersion': databaseVersion,
      'createdAt': createdAt.toIso8601String(),
      'platform': platform,
      'checksum': checksum,
      'compressionType': compressionType,
      'activeProfileId': activeProfileId,
      'activeSemesterId': activeSemesterId,
      'reservedFutureFields': reservedFutureFields,
      'cloudMetadata': cloudMetadata,
    };
  }

  factory BackupMetadata.fromMap(Map<String, dynamic> map) {
    // Restore must never invent metadata: a backup missing any of these
    // is rejected with the field named, not silently defaulted.
    for (final field in const [
      'version',
      'appVersion',
      'databaseVersion',
      'createdAt',
      'platform',
      'checksum',
      'compressionType',
    ]) {
      if (map[field] == null) {
        throw FormatException(
          'Invalid backup: metadata is missing required field "$field".',
        );
      }
    }
    final createdAt = DateTime.tryParse(map['createdAt'].toString());
    if (createdAt == null) {
      throw const FormatException(
        'Invalid backup: metadata field "createdAt" is not a valid date.',
      );
    }
    return BackupMetadata(
      version: (map['version'] as num).toInt(),
      appVersion: map['appVersion'].toString(),
      databaseVersion: (map['databaseVersion'] as num).toInt(),
      createdAt: createdAt,
      platform: map['platform'].toString(),
      checksum: map['checksum'].toString(),
      compressionType: map['compressionType'].toString(),
      activeProfileId: map['activeProfileId'] is num
          ? (map['activeProfileId'] as num).toInt()
          : null,
      activeSemesterId: map['activeSemesterId'] is num
          ? (map['activeSemesterId'] as num).toInt()
          : null,
      reservedFutureFields: map['reservedFutureFields'] is Map
          ? Map<String, dynamic>.from(map['reservedFutureFields'] as Map)
          : const {},
      cloudMetadata: map['cloudMetadata'] is Map
          ? Map<String, dynamic>.from(map['cloudMetadata'] as Map)
          : const {},
    );
  }
}

/// The complete backup payload including metadata and data.
class BackupModel {
  BackupModel({
    required this.metadata,
    required this.profiles,
    required this.semesters,
    required this.subjects,
    required this.schedules,
    required this.attendanceRecords,
    required this.attendanceHistory,
    required this.tasks,
    required this.settings,
  });

  final BackupMetadata metadata;
  final List<Profile> profiles;
  final List<Semester> semesters;
  final List<Subject> subjects;
  final List<Schedule> schedules;
  final List<Attendance> attendanceRecords;
  final List<AttendanceHistory> attendanceHistory;
  final List<AcademicTask> tasks;
  final AppSettings settings;

  Map<String, dynamic> toMap() {
    return {
      'metadata': metadata.toMap(),
      'data': {
        'profiles': profiles.map((x) => x.toMap()).toList(),
        'semesters': semesters.map((x) => x.toMap()).toList(),
        'subjects': subjects.map((x) => x.toMap()).toList(),
        'schedules': schedules.map((x) => x.toMap()).toList(),
        'attendanceRecords': attendanceRecords.map((x) => x.toMap()).toList(),
        'attendanceHistory': attendanceHistory.map((x) => x.toMap()).toList(),
        'tasks': tasks.map((x) => x.toMap()).toList(),
        'settings': settings.toMap(),
      },
    };
  }

  factory BackupModel.fromMap(Map<String, dynamic> map) {
    if (map['metadata'] is! Map) {
      throw const FormatException(
        'Invalid backup: missing required "metadata" section.',
      );
    }
    if (map['data'] is! Map) {
      throw const FormatException(
        'Invalid backup: missing required "data" section.',
      );
    }
    final metadata = BackupMetadata.fromMap(
      Map<String, dynamic>.from(map['metadata'] as Map),
    );
    final data = Map<String, dynamic>.from(map['data'] as Map);
    _validateBackupData(data);

    // Handle V1 legacy backups
    List<Profile> profiles = [];
    List<Semester> semesters = [];
    final settings = AppSettings.fromMap(
      Map<String, dynamic>.from(data['settings'] as Map),
    );

    if (data.containsKey('profiles') && data.containsKey('semesters')) {
      profiles = List<Profile>.from(
        (data['profiles'] as List).map((x) => Profile.fromMap(x)),
      );
      semesters = List<Semester>.from(
        (data['semesters'] as List).map((x) => Semester.fromMap(x)),
      );
    } else {
      // Legacy V1 import: Create default profile and semester
      final p = Profile()
        ..id = 1
        ..name = 'Default Profile'
        ..isDefault = true
        ..defaultGoalPercentage = settings.defaultGoalPercentage
        ..medicalCountsAsPresent = settings.medicalCountsAsPresent
        ..gtMode = settings.gtMode
        ..notificationsEnabled = settings.notificationsEnabled
        ..dailyReminderEnabled = settings.dailyReminderEnabled
        ..dailyReminderTime = settings.dailyReminderTime
        ..lectureReminderMinutes = settings.lectureReminderMinutes
        ..defaultTaskReminderOffsets = settings.defaultTaskReminderOffsets;

      final s = Semester()
        ..id = 1
        ..profileId = 1
        ..name = 'Imported Semester'
        ..startDate = settings.semesterStartDate ?? DateTime(2020, 1, 1)
        ..endDate = settings.semesterEndDate;

      profiles.add(p);
      semesters.add(s);
    }

    final subjects = List<Subject>.from(
      (data['subjects'] as List).map((x) => Subject.fromMap(x)),
    );
    final schedules = List<Schedule>.from(
      (data['schedules'] as List).map((x) => Schedule.fromMap(x)),
    );
    final attendanceRecords = List<Attendance>.from(
      (data['attendanceRecords'] as List).map((x) => Attendance.fromMap(x)),
    );
    final attendanceHistory = List<AttendanceHistory>.from(
      (data['attendanceHistory'] as List).map(
        (x) => AttendanceHistory.fromMap(x),
      ),
    );
    final tasks = List<AcademicTask>.from(
      (data['tasks'] as List).map((x) => AcademicTask.fromMap(x)),
    );

    // Ensure all imported records belong to the default semester if not set
    if (!data.containsKey('semesters')) {
      for (var sub in subjects) {
        sub.semesterId = 1;
      }
      for (var sch in schedules) {
        sch.semesterId = 1;
      }
      for (var att in attendanceRecords) {
        att.semesterId = 1;
      }
      for (var hist in attendanceHistory) {
        hist.semesterId = 1;
      }
      for (var t in tasks) {
        t.semesterId = 1;
      }
    }

    // Complete/check (subjectId, dateKey, slotKey) identity so restore
    // cannot die on the unique index mid-transaction.
    assignMissingAttendanceSlotKeys(attendanceRecords);

    return BackupModel(
      metadata: metadata,
      profiles: profiles,
      semesters: semesters,
      subjects: subjects,
      schedules: schedules,
      attendanceRecords: attendanceRecords,
      attendanceHistory: attendanceHistory,
      tasks: tasks,
      settings: settings,
    );
  }

  String toJson() => json.encode(toMap());

  factory BackupModel.fromJson(String source) =>
      BackupModel.fromMap(json.decode(source));
}

/// Required-field validation for a backup `data` section.
///
/// Every collection list and `settings` must be present (profiles and
/// semesters are the one legacy exception: both present, or both absent
/// in a pre-profile v1 backup). Each record must carry its identity and
/// core fields; a missing field rejects the whole backup with the
/// collection, index, and field named — restore never fills in silent
/// defaults for required data. Optional fields (notes, room, ...) may be
/// absent.
void _validateBackupData(Map<String, dynamic> data) {
  if (data.containsKey('profiles') != data.containsKey('semesters')) {
    throw const FormatException(
      'Invalid backup: "profiles" and "semesters" must appear together.',
    );
  }
  for (final key in const [
    'subjects',
    'schedules',
    'attendanceRecords',
    'attendanceHistory',
    'tasks',
  ]) {
    if (data[key] is! List) {
      throw FormatException(
        'Invalid backup: data is missing required list "$key".',
      );
    }
  }
  if (data['settings'] is! Map) {
    throw const FormatException(
      'Invalid backup: data is missing required "settings".',
    );
  }

  void records(
    String key,
    List<String> required, {
    Map<String, List<String>> enumFields = const {},
  }) {
    final list = data[key];
    if (list == null) return; // legacy profiles/semesters absence
    if (list is! List) {
      throw FormatException('Invalid backup: "$key" must be a list.');
    }
    for (var i = 0; i < list.length; i++) {
      final record = list[i];
      if (record is! Map) {
        throw FormatException('Invalid backup: $key[$i] is not an object.');
      }
      for (final field in required) {
        if (record[field] == null) {
          throw FormatException(
            'Invalid backup: $key[$i] is missing required field "$field".',
          );
        }
      }
      for (final entry in enumFields.entries) {
        final value = record[entry.key];
        if (value != null && !entry.value.contains(value)) {
          throw FormatException(
            'Invalid backup: $key[$i] field "${entry.key}" has unknown '
            'value "$value".',
          );
        }
      }
    }
  }

  records('profiles', const ['id', 'name']);
  records('semesters', const ['id', 'profileId', 'name', 'startDate']);
  records('subjects', const ['id', 'semesterId', 'name']);
  records('schedules', const [
    'id',
    'semesterId',
    'dayOfWeek',
    'subjectId',
    'startTime',
    'endTime',
  ]);
  records(
    'attendanceRecords',
    const ['id', 'semesterId', 'subjectId', 'status'],
    enumFields: {'status': AttendanceStatus.values.map((e) => e.name).toList()},
  );
  // Attendance date: new backups carry dateKey, legacy ones the epoch.
  final attendance = data['attendanceRecords'] as List;
  for (var i = 0; i < attendance.length; i++) {
    final record = attendance[i] as Map;
    if (record['dateKey'] == null && record['date'] == null) {
      throw FormatException(
        'Invalid backup: attendanceRecords[$i] is missing required '
        'field "dateKey" (or legacy "date").',
      );
    }
  }
  records(
    'attendanceHistory',
    const [
      'id',
      'semesterId',
      'attendanceId',
      'subjectId',
      'previousStatus',
      'newStatus',
    ],
    enumFields: {
      'previousStatus': AttendanceStatus.values.map((e) => e.name).toList(),
      'newStatus': AttendanceStatus.values.map((e) => e.name).toList(),
    },
  );
  final history = data['attendanceHistory'] as List;
  for (var i = 0; i < history.length; i++) {
    final record = history[i] as Map;
    if (record['dateKey'] == null && record['date'] == null) {
      throw FormatException(
        'Invalid backup: attendanceHistory[$i] is missing required '
        'field "dateKey" (or legacy "date").',
      );
    }
  }
  records(
    'tasks',
    const ['id', 'semesterId', 'title', 'subjectId', 'type', 'dueDate'],
    enumFields: {'type': TaskType.values.map((e) => e.name).toList()},
  );
}

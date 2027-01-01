import 'package:isar_community/isar.dart';
import '../../core/enums/attendance_status.dart';
import '../../core/enums/exam_type.dart';
import '../../core/utils/date_key.dart';
import '../../core/utils/map_coercion.dart';

part 'attendance_collection.g.dart';

/// Isar collection for a single attendance record.
///
/// Each record corresponds to one [Schedule] slot on one specific [date].
///
/// **Critical Rule:** Only raw [status] data is stored here.
/// Percentages, safe bunks, predictions — all derived values — are computed
/// by [AttendanceEngine] on demand and are NEVER persisted.
@collection
class Attendance {
  Attendance();

  /// Auto-incremented primary key.
  Id id = Isar.autoIncrement;

  /// Foreign key referencing [Semester.id].
  @Index()
  int semesterId = 0;

  /// The local calendar date this record belongs to, stored as local
  /// midnight. Derived from [dateKey]; kept for range queries and UI.
  @Index()
  late DateTime date;

  /// Canonical `yyyy-MM-dd` local calendar-date key (see date_key.dart).
  /// Nullable only so pre-v2 rows can open before the backfill in
  /// IsarService assigns keys; every write path sets it.
  String? dateKey;

  /// Slot identity within (subject, date): `s<scheduleId>` for a scheduled
  /// class, `m<n>` for the n-th manual/extra class that day. This is what
  /// lets a second legitimate class for the same subject on the same day
  /// exist as its own record. Nullable only for pre-v2 rows awaiting
  /// backfill; every write path sets it.
  String? slotKey;

  /// Foreign key referencing [Subject.id]. Together with [dateKey] and
  /// [slotKey] this forms the unique identity of an attendance record:
  /// one record per subject, per local date, per slot.
  @Index(
    composite: [CompositeIndex('dateKey'), CompositeIndex('slotKey')],
    unique: true,
  )
  int subjectId = 0;

  /// Foreign key referencing [Schedule.id]. Nullable for manual attendance.
  @Index()
  int? scheduleId;

  /// The student-chosen attendance status for this slot.
  @Enumerated(EnumType.name)
  AttendanceStatus status = AttendanceStatus.pending;

  /// Optional note (e.g., reason for absence). Max 300 characters.
  String? notes;

  /// Reason for the holiday if [status] is [AttendanceStatus.holiday].
  String? holidayReason;

  /// Type of exam if [status] is [AttendanceStatus.exam].
  @Enumerated(EnumType.name)
  ExamType? examType;

  /// Timestamp when this record was first created.
  DateTime createdAt = DateTime.now();

  /// Timestamp of the most recent status change.
  ///
  /// Updated on every [upsertAttendance] call. Used for audit trail
  /// correlation with [AttendanceHistory] and for backup delta detection.
  DateTime updatedAt = DateTime.now();

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'semesterId': semesterId,
      'date': date.millisecondsSinceEpoch,
      'dateKey': dateKey ?? localDateKey(date),
      'slotKey': slotKey,
      'subjectId': subjectId,
      'scheduleId': scheduleId,
      'status': status.name,
      'notes': notes,
      'holidayReason': holidayReason,
      'examType': examType?.name,
      'createdAt': createdAt.millisecondsSinceEpoch,
      'updatedAt': updatedAt.millisecondsSinceEpoch,
    };
  }

  factory Attendance.fromMap(Map<String, dynamic> map) {
    final attendance = Attendance()
      ..id = mapInt(map, 'id', Isar.autoIncrement)
      ..semesterId = mapInt(map, 'semesterId', 0)
      ..date = () {
        final key = mapStringOrNull(map, 'dateKey');
        if (key != null) return dateFromKey(key);
        // Legacy payloads carry only an epoch; take its calendar
        // components (no timezone shift) as the local date.
        final d = mapEpoch(map, 'date');
        return DateTime(d.year, d.month, d.day);
      }()
      ..dateKey = mapStringOrNull(map, 'dateKey')
      ..slotKey = mapStringOrNull(map, 'slotKey')
      ..subjectId = mapInt(map, 'subjectId', 0)
      ..scheduleId = mapIntOrNull(map, 'scheduleId')
      ..status = AttendanceStatus.values.firstWhere(
        (e) => e.name == map['status'],
        orElse: () => AttendanceStatus.pending,
      )
      ..notes = mapStringOrNull(map, 'notes')
      ..holidayReason = mapStringOrNull(map, 'holidayReason')
      ..examType = ExamType.values
          .where((e) => e.name == map['examType'])
          .firstOrNull
      ..createdAt = mapEpoch(map, 'createdAt')
      ..updatedAt = mapEpoch(map, 'updatedAt');
    attendance.dateKey ??= localDateKey(attendance.date);
    attendance.slotKey ??= attendance.scheduleId != null
        ? 's${attendance.scheduleId}'
        : null;
    return attendance;
  }
}

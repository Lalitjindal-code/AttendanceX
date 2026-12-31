import 'package:isar_community/isar.dart';
import '../../core/enums/task_type.dart';
import '../../core/enums/task_priority.dart';
import '../../core/enums/task_status.dart';
import '../../core/utils/map_coercion.dart';

part 'academic_task_collection.g.dart';

@collection
class AcademicTask {
  AcademicTask();

  /// Auto-incremented primary key.
  Id id = Isar.autoIncrement;

  /// Foreign key referencing [Semester.id].
  @Index()
  int semesterId = 0;

  /// The title of the task. Max 100 characters.
  late String title;

  String? description;

  @Index()
  int subjectId = 0;

  int? facultyId;

  @Enumerated(EnumType.name)
  late TaskType type;

  @Enumerated(EnumType.name)
  TaskPriority priority = TaskPriority.medium;

  @Enumerated(EnumType.name)
  TaskStatus status = TaskStatus.pending;

  @Index()
  late DateTime dueDate;

  /// Stored as 'HH:mm' format
  String? dueTime;

  /// Estimated duration in minutes
  int? estimatedDuration;

  /// Future-ready: Cron string or simple rules like 'weekly'
  String? repeatRule;

  String? notes;

  DateTime createdAt = DateTime.now();

  DateTime updatedAt = DateTime.now();

  DateTime? completedAt;

  /// Future-ready: File paths or URIs
  List<String> attachments = [];

  /// Future-ready: Checklist, URLs, etc.
  List<String> submissionUrls = [];

  /// List of minutes before the due date/time to trigger a reminder
  List<int> notificationOffsets = [];

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'semesterId': semesterId,
      'title': title,
      'description': description,
      'subjectId': subjectId,
      'facultyId': facultyId,
      'type': type.name,
      'priority': priority.name,
      'status': status.name,
      'dueDate': dueDate.millisecondsSinceEpoch,
      'dueTime': dueTime,
      'estimatedDuration': estimatedDuration,
      'repeatRule': repeatRule,
      'notes': notes,
      'createdAt': createdAt.millisecondsSinceEpoch,
      'updatedAt': updatedAt.millisecondsSinceEpoch,
      'completedAt': completedAt?.millisecondsSinceEpoch,
      'attachments': attachments,
      'submissionUrls': submissionUrls,
      'notificationOffsets': notificationOffsets,
    };
  }

  factory AcademicTask.fromMap(Map<String, dynamic> map) {
    return AcademicTask()
      ..id = mapInt(map, 'id', Isar.autoIncrement)
      ..semesterId = mapInt(map, 'semesterId', 0)
      ..title = mapString(map, 'title', 'Untitled Task')
      ..description = mapStringOrNull(map, 'description')
      ..subjectId = mapInt(map, 'subjectId', 0)
      ..facultyId = mapIntOrNull(map, 'facultyId')
      ..type = TaskType.values.firstWhere(
        (e) => e.name == map['type'],
        orElse: () => TaskType.assignment,
      )
      ..priority = TaskPriority.values.firstWhere(
        (e) => e.name == map['priority'],
        orElse: () => TaskPriority.medium,
      )
      ..status = TaskStatus.values.firstWhere(
        (e) => e.name == map['status'],
        orElse: () => TaskStatus.pending,
      )
      ..dueDate = mapEpoch(map, 'dueDate')
      ..dueTime = mapStringOrNull(map, 'dueTime')
      ..estimatedDuration = mapIntOrNull(map, 'estimatedDuration')
      ..repeatRule = mapStringOrNull(map, 'repeatRule')
      ..notes = mapStringOrNull(map, 'notes')
      ..createdAt = mapEpoch(map, 'createdAt')
      ..updatedAt = mapEpoch(map, 'updatedAt')
      ..completedAt = mapEpochOrNull(map, 'completedAt')
      ..attachments = mapStringList(map, 'attachments')
      ..submissionUrls = mapStringList(map, 'submissionUrls')
      ..notificationOffsets = mapIntList(
        map,
        'notificationOffsets',
        fallback: [],
      );
  }
}

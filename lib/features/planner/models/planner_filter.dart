import '../../../core/enums/task_priority.dart';
import '../../../core/enums/task_status.dart';
import '../../../core/enums/task_type.dart';

enum DueDateFilter {
  overdue,
  today,
  thisWeek,
  upcoming;

  String get label => switch (this) {
        DueDateFilter.overdue => 'Overdue',
        DueDateFilter.today => 'Today',
        DueDateFilter.thisWeek => 'This Week',
        DueDateFilter.upcoming => 'Upcoming',
      };
}

class PlannerFilter {
  final int? subjectId;
  final TaskPriority? priority;
  final TaskStatus? status;
  final TaskType? type;
  final DueDateFilter? dueFilter;
  final bool hideCompleted;

  const PlannerFilter({
    this.subjectId,
    this.priority,
    this.status,
    this.type,
    this.dueFilter,
    this.hideCompleted = true,
  });

  PlannerFilter copyWith({
    int? subjectId,
    bool clearSubject = false,
    TaskPriority? priority,
    bool clearPriority = false,
    TaskStatus? status,
    bool clearStatus = false,
    TaskType? type,
    bool clearType = false,
    DueDateFilter? dueFilter,
    bool clearDueFilter = false,
    bool? hideCompleted,
  }) {
    return PlannerFilter(
      subjectId: clearSubject ? null : (subjectId ?? this.subjectId),
      priority: clearPriority ? null : (priority ?? this.priority),
      status: clearStatus ? null : (status ?? this.status),
      type: clearType ? null : (type ?? this.type),
      dueFilter: clearDueFilter ? null : (dueFilter ?? this.dueFilter),
      hideCompleted: hideCompleted ?? this.hideCompleted,
    );
  }

  bool get isEmpty =>
      subjectId == null &&
      priority == null &&
      status == null &&
      type == null &&
      dueFilter == null;
}

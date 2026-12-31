import 'package:intl/intl.dart';
import '../core/enums/task_status.dart';
import '../database/collections/academic_task_collection.dart';
import '../features/notifications/models/scheduled_notification.dart';
import '../database/collections/subject_collection.dart';

class PlannerEngine {
  static bool active(AcademicTask t) =>
      t.status != TaskStatus.completed && t.status != TaskStatus.cancelled;
  static final _time = RegExp(r'^(?:[01]\d|2[0-3]):[0-5]\d$');
  static bool timed(AcademicTask t) => _time.hasMatch(t.dueTime ?? '');
  static DateTime deadline(AcademicTask t) {
    final d = t.dueDate;
    final parts = timed(t) ? t.dueTime!.split(':') : const ['23', '59'];
    return DateTime(
      d.year,
      d.month,
      d.day,
      int.parse(parts.first),
      int.parse(parts.last),
    );
  }

  static int daysUntil(AcademicTask task, DateTime now) {
    final d = task.dueDate;
    return DateTime.utc(
      d.year,
      d.month,
      d.day,
    ).difference(DateTime.utc(now.year, now.month, now.day)).inDays;
  }

  static bool isOverdue(AcademicTask task, {DateTime? now}) {
    if (!active(task)) return false;
    final current = now ?? DateTime.now();
    return timed(task)
        ? deadline(task).isBefore(current)
        : daysUntil(task, current) < 0;
  }

  static List<AcademicTask> sortTasks(List<AcademicTask> tasks) {
    final sorted = [...tasks];
    sorted.sort((a, b) {
      if (active(a) != active(b)) return active(a) ? -1 : 1;
      final cmp = deadline(a).compareTo(deadline(b));
      if (cmp != 0) return cmp;
      final priority = b.priority.index.compareTo(a.priority.index);
      return priority != 0 ? priority : a.id.compareTo(b.id);
    });
    return sorted;
  }

  static List<AcademicTask> getDashboardUpcomingDeadlines(
    List<AcademicTask> tasks,
  ) => sortTasks(tasks.where(active).toList()).take(5).toList();
  static String generateDueLabel(AcademicTask task, {DateTime? now}) {
    if (task.status == TaskStatus.completed) return 'Completed';
    if (task.status == TaskStatus.cancelled) return 'Cancelled';
    final current = now ?? DateTime.now();
    final diff = daysUntil(task, current);
    if (diff < 0) {
      return diff == -1 ? 'Overdue by 1 Day' : 'Overdue by ${-diff} Days';
    }
    if (diff == 0) return isOverdue(task, now: current) ? 'Overdue' : 'Today';
    if (diff == 1) return 'Tomorrow';
    if (diff <= 7) return 'In $diff Days';
    final d = task.dueDate;
    return '${d.day}/${d.month}/${d.year}';
  }

  static List<ScheduledNotification> generateTaskNotifications(
    List<AcademicTask> tasks,
    List<Subject> subjects,
    DateTime now, {
    List<String>? enabledTaskTypes,
  }) {
    final notifications = <ScheduledNotification>[];
    final byId = {for (final s in subjects) s.id: s};
    for (final task in tasks.where(active)) {
      final subject = byId[task.subjectId];
      if (subject == null ||
          !subject.isActive ||
          !subject.plannerNotificationsEnabled) {
        continue;
      }
      if (enabledTaskTypes != null &&
          !enabledTaskTypes.contains(task.type.name)) {
        continue;
      }
      final due = deadline(task);
      for (final minutes in task.notificationOffsets.toSet()) {
        // Cap offsets at 30 days: larger values are data errors and can
        // overflow Duration/DateTime arithmetic.
        if (minutes < 0 || minutes > 30 * 24 * 60) continue;
        final at = due.subtract(Duration(minutes: minutes));
        if (!at.isAfter(now) || at.difference(now) > const Duration(days: 30)) {
          continue;
        }
        final amount = minutes % 1440 == 0
            ? '${minutes ~/ 1440}d'
            : minutes % 60 == 0
            ? '${minutes ~/ 60}h'
            : '$minutes min';
        notifications.add(
          ScheduledNotification(
            id: 1000000 + ((task.id * 65537 + minutes) & 0x3fffffff),
            title: '${task.type.name.toUpperCase()} Reminder: ${subject.name}',
            body:
                '${task.title} is due ${minutes == 0 ? 'now' : 'in $amount'} · ${DateFormat('d MMM yyyy, HH:mm').format(due)}',
            scheduledDate: at,
            payload: 'task_${task.id}',
          ),
        );
      }
    }
    return notifications;
  }
}

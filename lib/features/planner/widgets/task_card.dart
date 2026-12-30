import 'package:flutter/material.dart';
import '../../../core/widgets/app_dialog.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_durations.dart';
import '../../../core/constants/app_radius.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../core/enums/task_priority.dart';
import '../../../core/enums/task_status.dart';
import '../../../database/collections/academic_task_collection.dart';
import '../../../database/collections/subject_collection.dart';
import '../../../engines/planner_engine.dart';
import '../providers/planner_provider.dart';
import '../../../core/utils/haptics.dart';

class TaskCard extends ConsumerWidget {
  final AcademicTask task;
  final Subject? subject;
  final VoidCallback? onEdit;
  final DateTime? now;
  const TaskCard(
      {super.key, required this.task, this.subject, this.onEdit, this.now});

  Future<void> _act(BuildContext context, WidgetRef ref,
      {bool delete = false}) async {
    if (delete) {
      final confirm = await showDialog<bool>(
          context: context,
          builder: (dialog) => AlertDialog(
                  scrollable: true,
                  title: appDialogTitle(dialog,
                      icon: Icons.delete_outline_rounded,
                      title: 'Delete task?',
                      destructive: true),
                  content: Text(
                      '“${task.title}” and its reminders will be removed.'),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(dialog, false),
                        child: const Text('Cancel')),
                    FilledButton(
                        onPressed: () => Navigator.pop(dialog, true),
                        child: const Text('Delete'))
                  ]));
      if (!context.mounted || confirm != true) return;
    }
    final messenger = ScaffoldMessenger.of(context);
    final notifier = ref.read(plannerNotifierProvider.notifier);
    final ok = await (delete
        ? notifier.deleteTask(task)
        : notifier.toggleTaskCompletion(task));
    if (ok) {
      Haptics.selection();
    } else if (messenger.mounted) {
      messenger.showSnackBar(const SnackBar(
          content: Text('Could not update this task. Refresh and try again.')));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final busy = ref.watch(plannerNotifierProvider.select((v) => v.isLoading));
    final t = Theme.of(context), c = t.colorScheme;
    final done = task.status == TaskStatus.completed,
        lateTask = PlannerEngine.isOverdue(task, now: now);
    final date = DateFormat('d MMM').format(task.dueDate);
    final due = [
      PlannerEngine.generateDueLabel(task, now: now),
      if (lateTask || done) date,
      if (PlannerEngine.timed(task)) task.dueTime!
    ].join(' · ');
    final high = task.priority == TaskPriority.high ||
        task.priority == TaskPriority.critical;
    final type =
        task.type.name.replaceAllMapped(RegExp('[A-Z]'), (m) => ' ${m[0]}');
    final muted = t.textTheme.bodySmall?.copyWith(color: c.onSurfaceVariant);
    return Material(
        color: t.cardTheme.color,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.card),
            side: BorderSide(color: c.outlineVariant.withValues(alpha: .55))),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
            onTap: onEdit,
            onLongPress: busy ? null : () => _act(context, ref, delete: true),
            child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      IconButton(
                          tooltip: done ? 'Reopen task' : 'Mark complete',
                          onPressed: busy || task.status == TaskStatus.cancelled
                              ? null
                              : () => _act(context, ref),
                          icon: AnimatedSwitcher(
                              duration: MediaQuery.disableAnimationsOf(context)
                                  ? Duration.zero
                                  : AppDurations.fast,
                              child: Icon(
                                  done
                                      ? Icons.check_circle_rounded
                                      : Icons.circle_outlined,
                                  key: ValueKey(done),
                                  color: done
                                      ? (t.brightness == Brightness.dark
                                          ? AppColors.presentDark
                                          : AppColors.present)
                                      : c.onSurfaceVariant))),
                      Expanded(
                          child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 5),
                              child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(children: [
                                      CircleAvatar(
                                          radius: 4,
                                          backgroundColor: Color(
                                              subject?.colorValue ??
                                                  0xff8279cf)),
                                      const SizedBox(width: 7),
                                      Expanded(
                                          child: Text(
                                              subject?.name ??
                                                  'Subject unavailable',
                                              style: muted,
                                              maxLines: 2,
                                              overflow: TextOverflow.ellipsis))
                                    ]),
                                    const SizedBox(height: 5),
                                    Text(task.title,
                                        style: t.textTheme.titleMedium
                                            ?.copyWith(
                                                fontWeight: FontWeight.w800,
                                                decoration: done
                                                    ? TextDecoration.lineThrough
                                                    : null,
                                                color: done
                                                    ? c.onSurfaceVariant
                                                    : c.onSurface)),
                                    const SizedBox(height: 6),
                                    Wrap(
                                        crossAxisAlignment:
                                            WrapCrossAlignment.center,
                                        spacing: 7,
                                        runSpacing: 4,
                                        children: [
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                                horizontal: 8, vertical: 3),
                                            decoration: BoxDecoration(
                                              color: lateTask
                                                  ? c.errorContainer
                                                  : done
                                                      ? c.surfaceContainerHighest
                                                          .withValues(alpha: .6)
                                                      : c.primaryContainer
                                                          .withValues(
                                                              alpha: .7),
                                              borderRadius:
                                                  BorderRadius.circular(999),
                                            ),
                                            child: Text(due,
                                                style: t.textTheme.labelSmall?.copyWith(
                                                    color: lateTask
                                                        ? c.onErrorContainer
                                                        : done
                                                            ? c.onSurfaceVariant
                                                            : c.onPrimaryContainer,
                                                    fontWeight: FontWeight.w700)),
                                          ),
                                          if (high && !done)
                                            Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                      horizontal: 8,
                                                      vertical: 3),
                                              decoration: BoxDecoration(
                                                color: c.errorContainer
                                                    .withValues(alpha: .7),
                                                borderRadius:
                                                    BorderRadius.circular(999),
                                              ),
                                              child: Text(
                                                '${task.priority.name[0].toUpperCase()}${task.priority.name.substring(1)}',
                                                style: t.textTheme.labelSmall
                                                    ?.copyWith(
                                                  color: c.onErrorContainer,
                                                  fontWeight: FontWeight.w700,
                                                ),
                                              ),
                                            ),
                                          if (task.notificationOffsets
                                                  .isNotEmpty &&
                                              PlannerEngine.active(task))
                                            Icon(
                                                Icons
                                                    .notifications_none_rounded,
                                                size: 16,
                                                semanticLabel:
                                                    'Reminder selected',
                                                color: c.onSurfaceVariant)
                                        ]),
                                    const SizedBox(height: 5),
                                    Wrap(spacing: 8, runSpacing: 4, children: [
                                      Text(
                                          type[0].toUpperCase() +
                                              type.substring(1),
                                          style: muted),
                                      if (!high || done)
                                        Text(
                                            '·  ${task.priority.name[0].toUpperCase()}${task.priority.name.substring(1)} priority',
                                            style: muted),
                                      if (task.status == TaskStatus.inProgress)
                                        Text('·  In progress', style: muted)
                                    ])
                                  ]))),
                      PopupMenuButton<String>(
                          enabled: !busy,
                          tooltip: 'Task options',
                          icon: const Icon(Icons.more_horiz_rounded),
                          onSelected: (choice) {
                            if (choice == 'edit') {
                              onEdit?.call();
                            } else {
                              _act(context, ref, delete: true);
                            }
                          },
                          itemBuilder: (_) => [
                                if (onEdit != null)
                                  const PopupMenuItem(
                                      value: 'edit', child: Text('Edit task')),
                                const PopupMenuItem(
                                    value: 'delete', child: Text('Delete task'))
                              ])
                    ]))));
  }
}

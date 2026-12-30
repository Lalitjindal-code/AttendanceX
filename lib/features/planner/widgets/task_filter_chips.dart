import 'package:flutter/material.dart';
import '../../../core/enums/task_priority.dart';
import '../../../core/enums/task_status.dart';
import '../../../core/enums/task_type.dart';
import '../../../database/collections/subject_collection.dart';
import '../models/planner_filter.dart';

String _cap(String raw) =>
    raw.isEmpty ? raw : '${raw[0].toUpperCase()}${raw.substring(1)}';

String _statusLabel(TaskStatus s) => switch (s) {
  TaskStatus.pending => 'Pending',
  TaskStatus.inProgress => 'In Progress',
  TaskStatus.completed => 'Completed',
  TaskStatus.cancelled => 'Cancelled',
  TaskStatus.overdue => 'Overdue',
};

String _typeLabel(TaskType t) => switch (t) {
  TaskType.labFile => 'Lab File',
  TaskType.midSem => 'Mid Sem',
  TaskType.endSem => 'End Sem',
  _ => _cap(t.name),
};

Future<PlannerFilter?> showTaskFilters(
  BuildContext context,
  PlannerFilter filter,
  List<Subject> subjects,
) {
  var draft = filter;
  return showModalBottomSheet<PlannerFilter>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (sheet) => StatefulBuilder(
      builder: (_, update) {
        final theme = Theme.of(sheet);
        final c = theme.colorScheme;
        return Container(
          decoration: BoxDecoration(
            color: c.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          ),
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(sheet).size.height * 0.88,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.symmetric(vertical: 12),
                  decoration: BoxDecoration(
                    color: c.outlineVariant,
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 12, 12),
                child: Row(
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: c.primaryContainer,
                        borderRadius: BorderRadius.circular(11),
                      ),
                      child: Icon(
                        Icons.tune_rounded,
                        size: 20,
                        color: c.onPrimaryContainer,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Builder(
                        builder: (context) {
                          final count = [
                            draft.subjectId != null,
                            draft.status != null,
                            draft.priority != null,
                            draft.type != null,
                            draft.dueFilter != null,
                          ].where((e) => e).length;
                          return Row(
                            children: [
                              Flexible(
                                child: Text(
                                  'Filter Tasks',
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.titleLarge?.copyWith(
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                              if (count > 0) ...[
                                const SizedBox(width: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: c.primaryContainer,
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  child: Text(
                                    '$count',
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      color: c.onPrimaryContainer,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          );
                        },
                      ),
                    ),
                    TextButton(
                      onPressed: () =>
                          update(() => draft = const PlannerFilter()),
                      child: const Text('Reset'),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close_rounded),
                      tooltip: 'Cancel',
                      onPressed: () => Navigator.pop(sheet),
                    ),
                  ],
                ),
              ),
              Divider(
                height: 1,
                color: c.outlineVariant.withValues(alpha: 0.6),
              ),
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      DropdownButtonFormField<int>(
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'Subject',
                          prefixIcon: Icon(Icons.auto_stories_outlined),
                        ),
                        initialValue:
                            subjects.any((s) => s.id == draft.subjectId)
                            ? draft.subjectId
                            : 0,
                        items: [
                          const DropdownMenuItem(
                            value: 0,
                            child: Text('All subjects'),
                          ),
                          for (final s in subjects)
                            DropdownMenuItem(
                              value: s.id,
                              child: Row(
                                children: [
                                  Container(
                                    width: 10,
                                    height: 10,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: Color(s.colorValue),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      s.name,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                        onChanged: (id) => update(
                          () => draft = draft.copyWith(
                            subjectId: id,
                            clearSubject: id == 0,
                          ),
                        ),
                      ),
                      const SizedBox(height: 18),
                      Text(
                        'Status',
                        style: theme.textTheme.labelLarge?.copyWith(
                          color: c.primary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          for (final s in TaskStatus.values)
                            ChoiceChip(
                              label: Text(_statusLabel(s)),
                              selected: draft.status == s,
                              onSelected: (v) => update(
                                () => draft = draft.copyWith(
                                  status: s,
                                  clearStatus: !v,
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'Priority',
                        style: theme.textTheme.labelLarge?.copyWith(
                          color: c.primary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          for (final p in TaskPriority.values)
                            ChoiceChip(
                              label: Text(_cap(p.name)),
                              selected: draft.priority == p,
                              onSelected: (v) => update(
                                () => draft = draft.copyWith(
                                  priority: p,
                                  clearPriority: !v,
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'Due Date',
                        style: theme.textTheme.labelLarge?.copyWith(
                          color: c.primary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          for (final d in DueDateFilter.values)
                            ChoiceChip(
                              label: Text(d.label),
                              selected: draft.dueFilter == d,
                              onSelected: (v) => update(
                                () => draft = draft.copyWith(
                                  dueFilter: d,
                                  clearDueFilter: !v,
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'Category',
                        style: theme.textTheme.labelLarge?.copyWith(
                          color: c.primary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          for (final t in TaskType.values)
                            ChoiceChip(
                              label: Text(_typeLabel(t)),
                              selected: draft.type == t,
                              onSelected: (v) => update(
                                () => draft = draft.copyWith(
                                  type: t,
                                  clearType: !v,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
                decoration: BoxDecoration(
                  color: c.surface,
                  border: Border(
                    top: BorderSide(
                      color: c.outlineVariant.withValues(alpha: 0.6),
                    ),
                  ),
                ),
                child: SafeArea(
                  top: false,
                  child: Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () => Navigator.pop(sheet),
                          child: const Text('Cancel'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        flex: 2,
                        child: FilledButton(
                          onPressed: () => Navigator.pop(sheet, draft),
                          child: const Text('Apply Filters'),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    ),
  );
}

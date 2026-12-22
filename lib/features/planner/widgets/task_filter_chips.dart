import 'package:flutter/material.dart';
import '../../../core/enums/task_priority.dart';
import '../../../database/collections/subject_collection.dart';
import '../models/planner_filter.dart';

Future<PlannerFilter?> showTaskFilters(
    BuildContext context, PlannerFilter filter, List<Subject> subjects) {
  var draft = filter;
  return showModalBottomSheet<PlannerFilter>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (sheet) => StatefulBuilder(
          builder: (_, update) => SafeArea(
              child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(children: [
                          Expanded(
                              child: Text('Filter tasks',
                                  style:
                                      Theme.of(context).textTheme.titleLarge)),
                          TextButton(
                              onPressed: () =>
                                  Navigator.pop(sheet, const PlannerFilter()),
                              child: const Text('Reset'))
                        ]),
                        const SizedBox(height: 16),
                        DropdownButtonFormField<int>(
                            isExpanded: true,
                            decoration:
                                const InputDecoration(labelText: 'Subject'),
                            initialValue:
                                subjects.any((s) => s.id == draft.subjectId)
                                    ? draft.subjectId
                                    : 0,
                            items: [
                              const DropdownMenuItem(
                                  value: 0, child: Text('All subjects')),
                              for (final s in subjects)
                                DropdownMenuItem(
                                    value: s.id,
                                    child: Text(s.name,
                                        overflow: TextOverflow.ellipsis))
                            ],
                            onChanged: (id) => update(() => draft =
                                draft.copyWith(
                                    subjectId: id, clearSubject: id == 0))),
                        const SizedBox(height: 18),
                        Text('Priority',
                            style: Theme.of(context).textTheme.titleMedium),
                        Wrap(spacing: 8, children: [
                          for (final p in TaskPriority.values)
                            ChoiceChip(
                                label: Text(p.name[0].toUpperCase() +
                                    p.name.substring(1)),
                                selected: draft.priority == p,
                                onSelected: (v) => update(() => draft = draft
                                    .copyWith(priority: p, clearPriority: !v)))
                        ]),
                        const SizedBox(height: 16),
                        FilledButton(
                            onPressed: () => Navigator.pop(sheet, draft),
                            child: const Text('Apply filters'))
                      ])))));
}

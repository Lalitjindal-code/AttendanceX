import '../../settings/providers/settings_provider.dart';
import '../../settings/providers/semester_provider.dart';
import '../../../engines/planner_engine.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/constants/app_spacing.dart';
import '../../../core/enums/task_priority.dart';
import '../../../core/enums/task_type.dart';
import '../../../database/collections/academic_task_collection.dart';
import '../../subjects/providers/subject_providers.dart';
import '../providers/planner_provider.dart';
import '../../../core/ads/interstitial_ad_manager.dart';

class TaskFormSheet extends ConsumerStatefulWidget {
  final int? taskId;

  const TaskFormSheet({super.key, this.taskId});

  @override
  ConsumerState<TaskFormSheet> createState() => _TaskFormSheetState();
}

class _TaskFormSheetState extends ConsumerState<TaskFormSheet> {
  final _formKey = GlobalKey<FormState>();

  late TextEditingController _titleController;
  late TextEditingController _descController;
  late TextEditingController _notesController;

  TaskType _selectedType = TaskType.assignment;
  TaskPriority _selectedPriority = TaskPriority.medium;
  int? _selectedSubjectId;

  DateTime _dueDate = DateTime.now();
  TimeOfDay? _dueTime;

  int? _semesterId;
  bool _saving = false;
  String? _error;
  List<int> _reminderOffsets = [60, 1440]; // 1 hour and 1 day before

  bool _isLoading = false;
  AcademicTask? _existingTask;

  @override
  void initState() {
    super.initState();
    _semesterId = ref.read(semesterStateProvider)?.id;
    _reminderOffsets =
        List.of(ref.read(settingsProvider).defaultTaskReminderOffsets);
    _titleController = TextEditingController();
    _descController = TextEditingController();
    _notesController = TextEditingController();

    if (widget.taskId != null) {
      _loadTask();
    }
  }

  Future<void> _loadTask() async {
    setState(() => _isLoading = true);
    final repo = ref.read(plannerRepositoryProvider);
    try {
      _existingTask = await repo.getById(widget.taskId!);
      if (!mounted) return;
      if (_existingTask == null || _existingTask!.semesterId != _semesterId) {
        throw StateError('Task unavailable');
      }

      if (_existingTask != null) {
        _titleController.text = _existingTask!.title;
        _descController.text = _existingTask!.description ?? '';
        _notesController.text = _existingTask!.notes ?? '';
        _selectedType = _existingTask!.type;
        _selectedPriority = _existingTask!.priority;
        _dueDate = _existingTask!.dueDate;
        _reminderOffsets = List.from(_existingTask!.notificationOffsets);

        if (PlannerEngine.timed(_existingTask!)) {
          final parts = _existingTask!.dueTime!.split(':');
          if (parts.length == 2) {
            _dueTime = TimeOfDay(
                hour: int.parse(parts[0]), minute: int.parse(parts[1]));
          }
        }

        // Load subjects to ensure it is available in UI
        await ref.read(subjectsProvider.future);
        _selectedSubjectId = _existingTask!.subjectId;
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Unable to open this task.')));
        Navigator.pop(context);
      }
      return;
    }
    if (mounted) setState(() => _isLoading = false);
  }

  @override
  void dispose() {
    _titleController.dispose();
    _descController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _selectDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _dueDate,
      firstDate: DateTime(_dueDate.year < DateTime.now().year - 1
          ? _dueDate.year
          : DateTime.now().year - 1),
      lastDate: DateTime(
          _dueDate.year > DateTime.now().year + 5
              ? _dueDate.year
              : DateTime.now().year + 5,
          12,
          31),
    );
    if (picked != null && mounted) {
      setState(() => _dueDate = picked);
    }
  }

  Future<void> _selectTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _dueTime ?? TimeOfDay.now(),
    );
    if (picked != null && mounted) {
      setState(() => _dueTime = picked);
    }
  }

  Future<void> _saveTask() async {
    if (_saving) return;
    if (!_formKey.currentState!.validate()) return;
    if (_selectedSubjectId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Please select a subject')));
      return;
    }

    if (_semesterId == null ||
        _semesterId != ref.read(semesterStateProvider)?.id ||
        ref
                .read(subjectsProvider)
                .valueOrNull
                ?.any((s) => s.id == _selectedSubjectId) !=
            true) {
      setState(() => _error = 'Select a subject in the current semester.');
      return;
    }
    final task = _existingTask == null
        ? AcademicTask()
        : AcademicTask.fromMap(_existingTask!.toMap());
    task.semesterId = _semesterId!;
    task.title = _titleController.text.trim();
    task.description = _descController.text.trim().isEmpty
        ? null
        : _descController.text.trim();
    task.notes = _notesController.text.trim().isEmpty
        ? null
        : _notesController.text.trim();
    task.type = _selectedType;
    task.priority = _selectedPriority;
    task.subjectId = _selectedSubjectId!;
    task.dueDate = DateTime(_dueDate.year, _dueDate.month, _dueDate.day);

    if (_dueTime != null) {
      task.dueTime =
          '${_dueTime!.hour.toString().padLeft(2, '0')}:${_dueTime!.minute.toString().padLeft(2, '0')}';
    } else {
      task.dueTime = null;
    }

    task.notificationOffsets = _reminderOffsets;

    setState(() {
      _saving = true;
      _error = null;
    });
    final ok = await ref.read(plannerNotifierProvider.notifier).saveTask(task);
    if (!mounted) return;
    if (!ok) {
      setState(() {
        _saving = false;
        _error =
            'Task not saved. Check your subject or reopen the task if it changed.';
      });
      return;
    }
    InterstitialAdManager.instance.showAdIfAvailable(
      feature: 'task_save',
      onNavigation: () {
        if (mounted) Navigator.of(context).pop();
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final isEditing = widget.taskId != null;
    final settings = ref.watch(settingsProvider);
    final stack = MediaQuery.sizeOf(context).width < 380 ||
        MediaQuery.textScalerOf(context).scale(16) > 18;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final subjectsAsync = ref.watch(subjectsProvider);

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: Container(
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        ),
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.9,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
                child: Container(
                    width: 42,
                    height: 5,
                    margin: const EdgeInsets.symmetric(vertical: 12),
                    decoration: BoxDecoration(
                        color: Theme.of(context).colorScheme.outlineVariant,
                        borderRadius: BorderRadius.circular(8)))),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
              child: Row(
                children: [
                  CircleAvatar(
                      radius: 18,
                      backgroundColor:
                          Theme.of(context).colorScheme.primaryContainer,
                      foregroundColor:
                          Theme.of(context).colorScheme.onPrimaryContainer,
                      child: const Icon(Icons.task_alt, size: 20)),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      isEditing ? 'Edit Task' : 'New Task',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    tooltip: 'Close',
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),
            const Divider(),
            if (_error != null)
              Padding(
                  padding: const EdgeInsets.all(12),
                  child: Semantics(
                      liveRegion: true,
                      child: Text(_error!,
                          style: TextStyle(
                              color: Theme.of(context).colorScheme.error)))),
            Flexible(
              child: _isLoading
                  ? const Center(
                      child: Padding(
                      padding: EdgeInsets.all(AppSpacing.xxl),
                      child: CircularProgressIndicator(),
                    ))
                  : SingleChildScrollView(
                      keyboardDismissBehavior:
                          ScrollViewKeyboardDismissBehavior.onDrag,
                      padding: const EdgeInsets.only(
                        left: AppSpacing.lg,
                        right: AppSpacing.lg,
                        top: AppSpacing.md,
                        bottom: AppSpacing.xl,
                      ),
                      child: Form(
                        key: _formKey,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            TextFormField(
                              controller: _titleController,
                              maxLength: 100,
                              decoration: const InputDecoration(
                                  labelText: 'Task Title *',
                                  hintText: 'e.g. Chapter 4 Reading'),
                              textCapitalization: TextCapitalization.sentences,
                              textInputAction: TextInputAction.next,
                              validator: (val) =>
                                  val == null || val.trim().isEmpty
                                      ? 'Required'
                                      : null,
                            ),
                            const SizedBox(height: AppSpacing.lg),
                            subjectsAsync.when(
                              data: (subjects) => DropdownButtonFormField<int>(
                                decoration: const InputDecoration(
                                    labelText: 'Subject *'),
                                initialValue: subjects
                                        .any((s) => s.id == _selectedSubjectId)
                                    ? _selectedSubjectId
                                    : null,
                                isExpanded: true,
                                items: subjects
                                    .map((s) => DropdownMenuItem<int>(
                                          value: s.id,
                                          child: Text(s.name,
                                              overflow: TextOverflow.ellipsis),
                                        ))
                                    .toList(),
                                onChanged: (val) =>
                                    setState(() => _selectedSubjectId = val),
                              ),
                              loading: () => const LinearProgressIndicator(),
                              error: (e, _) => const Text(
                                  'Unable to load subjects. Reopen this form to retry.'),
                            ),
                            const SizedBox(height: AppSpacing.lg),
                            Flex(
                              direction:
                                  stack ? Axis.vertical : Axis.horizontal,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Flexible(
                                  flex: stack ? 0 : 1,
                                  fit: stack ? FlexFit.loose : FlexFit.tight,
                                  child: DropdownButtonFormField<TaskType>(
                                    decoration: const InputDecoration(
                                        labelText: 'Task Type'),
                                    initialValue: _selectedType,
                                    isExpanded: true,
                                    items: TaskType.values
                                        .map((t) => DropdownMenuItem(
                                              value: t,
                                              child: Text(t.name.toUpperCase(),
                                                  overflow:
                                                      TextOverflow.ellipsis),
                                            ))
                                        .toList(),
                                    onChanged: (val) =>
                                        setState(() => _selectedType = val!),
                                  ),
                                ),
                                SizedBox(
                                    width: stack ? 0 : 12,
                                    height: stack ? 16 : 0),
                                Flexible(
                                  flex: stack ? 0 : 1,
                                  fit: stack ? FlexFit.loose : FlexFit.tight,
                                  child: DropdownButtonFormField<TaskPriority>(
                                    decoration: const InputDecoration(
                                        labelText: 'Priority'),
                                    initialValue: _selectedPriority,
                                    isExpanded: true,
                                    items: TaskPriority.values
                                        .map((p) => DropdownMenuItem(
                                              value: p,
                                              child: Text(p.name.toUpperCase(),
                                                  overflow:
                                                      TextOverflow.ellipsis),
                                            ))
                                        .toList(),
                                    onChanged: (val) => setState(
                                        () => _selectedPriority = val!),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: AppSpacing.lg),
                            Flex(
                              direction:
                                  stack ? Axis.vertical : Axis.horizontal,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Flexible(
                                  flex: stack ? 0 : 1,
                                  fit: stack ? FlexFit.loose : FlexFit.tight,
                                  child: InkWell(
                                    onTap: _selectDate,
                                    borderRadius: BorderRadius.circular(8),
                                    child: InputDecorator(
                                      decoration: const InputDecoration(
                                        labelText: 'Due Date *',
                                        suffixIcon:
                                            Icon(Icons.calendar_today_outlined),
                                      ),
                                      child: Text(DateFormat('MMM dd, yyyy')
                                          .format(_dueDate)),
                                    ),
                                  ),
                                ),
                                SizedBox(
                                    width: stack ? 0 : 12,
                                    height: stack ? 16 : 0),
                                Flexible(
                                  flex: stack ? 0 : 1,
                                  fit: stack ? FlexFit.loose : FlexFit.tight,
                                  child: InkWell(
                                    onTap: _selectTime,
                                    borderRadius: BorderRadius.circular(8),
                                    child: InputDecorator(
                                      decoration: const InputDecoration(
                                        labelText: 'Time (Opt)',
                                        suffixIcon:
                                            Icon(Icons.access_time_outlined),
                                      ),
                                      child: Text(
                                          _dueTime?.format(context) ?? 'None'),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: AppSpacing.lg),
                            if (_dueTime != null)
                              Align(
                                  alignment: Alignment.centerRight,
                                  child: TextButton(
                                      onPressed: () =>
                                          setState(() => _dueTime = null),
                                      child: const Text('Clear time'))),
                            Text('Remind me',
                                style: Theme.of(context).textTheme.titleMedium),
                            Wrap(spacing: 8, children: [
                              for (final minutes in {
                                15,
                                60,
                                1440,
                                ..._reminderOffsets
                              })
                                FilterChip(
                                    label: Text(minutes == 1440
                                        ? '1 day'
                                        : minutes == 60
                                            ? '1 hour'
                                            : minutes == 0
                                                ? 'At deadline'
                                                : '$minutes min'),
                                    selected:
                                        _reminderOffsets.contains(minutes),
                                    onSelected: (v) => setState(() {
                                          if (v) {
                                            _reminderOffsets.add(minutes);
                                          } else {
                                            _reminderOffsets.removeWhere(
                                                (e) => e == minutes);
                                          }
                                        }))
                            ]),
                            Text(
                                !settings.notificationsEnabled ||
                                        !settings.enabledTaskTypes
                                            .contains(_selectedType.name) ||
                                        subjectsAsync.valueOrNull?.any((s) =>
                                                s.id == _selectedSubjectId &&
                                                !s.plannerNotificationsEnabled) ==
                                            true
                                    ? 'Reminders disabled in settings.'
                                    : _dueTime == null
                                        ? 'Without a time, reminders count back from 11:59 PM.'
                                        : 'Only future reminders will be scheduled.',
                                style: Theme.of(context).textTheme.bodySmall),
                            const SizedBox(height: 18),
                            TextFormField(
                              controller: _descController,
                              decoration: const InputDecoration(
                                  labelText: 'Description (Optional)'),
                              maxLines: 3,
                            ),
                            const SizedBox(height: AppSpacing.lg),
                            TextFormField(
                              controller: _notesController,
                              decoration: const InputDecoration(
                                  labelText: 'Private Notes (Optional)'),
                              maxLines: 2,
                            ),
                            const SizedBox(height: AppSpacing.xxl),
                            FilledButton(
                              onPressed: _saving ? null : _saveTask,
                              child: Text(
                                  isEditing ? 'Save Changes' : 'Create Task'),
                            ),
                          ],
                        ),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Helper function to show the task form as a bottom sheet
Future<void> showTaskFormSheet(BuildContext context, {int? taskId}) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor:
        Colors.transparent, // Required to show container border radius
    builder: (context) => TaskFormSheet(taskId: taskId),
  );
}

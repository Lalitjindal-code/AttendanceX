import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../core/ads/interstitial_ad_manager.dart';
import '../../../core/constants/app_spacing.dart';
import '../../../core/theme/app_color_scheme.dart';
import '../../../core/enums/task_priority.dart';
import '../../../core/enums/task_type.dart';
import '../../../database/collections/academic_task_collection.dart';
import '../../../engines/planner_engine.dart';
import '../../settings/providers/semester_provider.dart';
import '../../settings/providers/settings_provider.dart';
import '../../subjects/providers/subject_providers.dart';
import '../providers/planner_provider.dart';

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
  List<int> _reminderOffsets = [60, 1440];

  bool _isLoading = false;
  AcademicTask? _existingTask;

  @override
  void initState() {
    super.initState();
    _semesterId = ref.read(semesterStateProvider)?.id;
    _reminderOffsets = List.of(
      ref.read(settingsProvider).defaultTaskReminderOffsets,
    );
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
          final hour = int.tryParse(parts[0]);
          final minute = int.tryParse(parts[1]);
          if (hour != null &&
              minute != null &&
              hour >= 0 &&
              hour <= 23 &&
              minute >= 0 &&
              minute <= 59) {
            _dueTime = TimeOfDay(hour: hour, minute: minute);
          }
        }
      }

      await ref.read(subjectsProvider.future);
      _selectedSubjectId = _existingTask!.subjectId;
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Unable to open this task.')),
        );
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
      firstDate: DateTime(
        _dueDate.year < DateTime.now().year - 1
            ? _dueDate.year
            : DateTime.now().year - 1,
      ),
      lastDate: DateTime(
        _dueDate.year > DateTime.now().year + 5
            ? _dueDate.year
            : DateTime.now().year + 5,
        12,
        31,
      ),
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
      setState(() => _error = 'Please select a subject.');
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

  Widget _sectionCard(BuildContext context, {required Widget child}) {
    final c = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: c.surfaceContainerLow,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: c.outlineVariant.withValues(alpha: 0.6)),
      ),
      child: child,
    );
  }

  String _typeLabel(TaskType t) => switch (t) {
    TaskType.labFile => 'Lab File',
    TaskType.midSem => 'Mid Sem',
    TaskType.endSem => 'End Sem',
    _ => '${t.name[0].toUpperCase()}${t.name.substring(1)}',
  };

  Color _priorityColor(TaskPriority p, ColorScheme c) => switch (p) {
    TaskPriority.critical => c.error,
    TaskPriority.high => AppColorScheme.taskHigh,
    TaskPriority.medium => c.primary,
    TaskPriority.low => AppColorScheme.taskLow,
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    final isEditing = widget.taskId != null;
    final settings = ref.watch(settingsProvider);
    final stack =
        MediaQuery.sizeOf(context).width < 380 ||
        MediaQuery.textScalerOf(context).scale(16) > 18;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final subjectsAsync = ref.watch(subjectsProvider);
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final tomorrow = today.add(const Duration(days: 1));
    final nextWeek = today.add(const Duration(days: 7));
    final dueDay = DateTime(_dueDate.year, _dueDate.month, _dueDate.day);

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: Container(
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        ),
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.92,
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
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: c.primaryContainer,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      Icons.task_alt_rounded,
                      size: 20,
                      color: c.onPrimaryContainer,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          isEditing ? 'Edit Task' : 'New Task',
                          style: theme.textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          isEditing
                              ? 'Update deadline, priority & reminders'
                              : 'Add an assignment, exam, or lab deadline',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: c.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded),
                    tooltip: 'Close',
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),
            Divider(height: 1, color: c.outlineVariant.withValues(alpha: 0.6)),
            if (_error != null)
              Container(
                margin: const EdgeInsets.fromLTRB(20, 12, 20, 0),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: c.errorContainer,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Semantics(
                  liveRegion: true,
                  child: Text(
                    _error!,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: c.onErrorContainer,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            Flexible(
              child: _isLoading
                  ? const Center(
                      child: Padding(
                        padding: EdgeInsets.all(AppSpacing.xxl),
                        child: CircularProgressIndicator(),
                      ),
                    )
                  : SingleChildScrollView(
                      keyboardDismissBehavior:
                          ScrollViewKeyboardDismissBehavior.onDrag,
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
                      child: Form(
                        key: _formKey,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _sectionCard(
                              context,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Task & Subject',
                                    style: theme.textTheme.labelLarge?.copyWith(
                                      color: c.primary,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  TextFormField(
                                    controller: _titleController,
                                    maxLength: 100,
                                    decoration: const InputDecoration(
                                      labelText: 'Task Title *',
                                      hintText: 'e.g. Chapter 4 Assignment',
                                      prefixIcon: Icon(Icons.edit_outlined),
                                    ),
                                    textCapitalization:
                                        TextCapitalization.sentences,
                                    textInputAction: TextInputAction.next,
                                    validator: (val) =>
                                        val == null || val.trim().isEmpty
                                        ? 'Required'
                                        : null,
                                  ),
                                  const SizedBox(height: 12),
                                  subjectsAsync.when(
                                    data: (subjects) =>
                                        DropdownButtonFormField<int>(
                                          decoration: const InputDecoration(
                                            labelText: 'Subject *',
                                            prefixIcon: Icon(
                                              Icons.auto_stories_outlined,
                                            ),
                                          ),
                                          initialValue:
                                              subjects.any(
                                                (s) =>
                                                    s.id == _selectedSubjectId,
                                              )
                                              ? _selectedSubjectId
                                              : null,
                                          isExpanded: true,
                                          items: subjects
                                              .map(
                                                (s) => DropdownMenuItem<int>(
                                                  value: s.id,
                                                  child: Row(
                                                    children: [
                                                      Container(
                                                        width: 10,
                                                        height: 10,
                                                        decoration:
                                                            BoxDecoration(
                                                              shape: BoxShape
                                                                  .circle,
                                                              color: Color(
                                                                s.colorValue,
                                                              ),
                                                            ),
                                                      ),
                                                      const SizedBox(width: 10),
                                                      Expanded(
                                                        child: Text(
                                                          s.name,
                                                          overflow: TextOverflow
                                                              .ellipsis,
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                              )
                                              .toList(),
                                          onChanged: (val) => setState(
                                            () => _selectedSubjectId = val,
                                          ),
                                        ),
                                    loading: () =>
                                        const LinearProgressIndicator(),
                                    error: (e, _) => const Text(
                                      'Unable to load subjects. Reopen this form to retry.',
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 12),
                            _sectionCard(
                              context,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Category & Priority',
                                    style: theme.textTheme.labelLarge?.copyWith(
                                      color: c.primary,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  DropdownButtonFormField<TaskType>(
                                    decoration: const InputDecoration(
                                      labelText: 'Category',
                                      prefixIcon: Icon(Icons.category_outlined),
                                    ),
                                    initialValue: _selectedType,
                                    isExpanded: true,
                                    items: TaskType.values
                                        .map(
                                          (t) => DropdownMenuItem(
                                            value: t,
                                            child: Text(
                                              _typeLabel(t),
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ),
                                        )
                                        .toList(),
                                    onChanged: (val) =>
                                        setState(() => _selectedType = val!),
                                  ),
                                  const SizedBox(height: 14),
                                  Text(
                                    'Priority',
                                    style: theme.textTheme.labelMedium
                                        ?.copyWith(
                                          color: c.onSurfaceVariant,
                                          fontWeight: FontWeight.w600,
                                        ),
                                  ),
                                  const SizedBox(height: 8),
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 6,
                                    children: [
                                      for (final p in TaskPriority.values)
                                        ChoiceChip(
                                          label: Text(
                                            '${p.name[0].toUpperCase()}${p.name.substring(1)}',
                                          ),
                                          selected: _selectedPriority == p,
                                          selectedColor: _priorityColor(
                                            p,
                                            c,
                                          ).withValues(alpha: 0.18),
                                          onSelected: (_) => setState(
                                            () => _selectedPriority = p,
                                          ),
                                        ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 12),
                            _sectionCard(
                              context,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Deadline & Reminders',
                                    style: theme.textTheme.labelLarge?.copyWith(
                                      color: c.primary,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(height: 10),
                                  Wrap(
                                    spacing: 8,
                                    children: [
                                      ChoiceChip(
                                        label: const Text('Today'),
                                        selected: dueDay == today,
                                        visualDensity: VisualDensity.compact,
                                        onSelected: (_) =>
                                            setState(() => _dueDate = today),
                                      ),
                                      ChoiceChip(
                                        label: const Text('Tomorrow'),
                                        selected: dueDay == tomorrow,
                                        visualDensity: VisualDensity.compact,
                                        onSelected: (_) =>
                                            setState(() => _dueDate = tomorrow),
                                      ),
                                      ChoiceChip(
                                        label: const Text('Next Week'),
                                        selected: dueDay == nextWeek,
                                        visualDensity: VisualDensity.compact,
                                        onSelected: (_) =>
                                            setState(() => _dueDate = nextWeek),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 12),
                                  Flex(
                                    direction: stack
                                        ? Axis.vertical
                                        : Axis.horizontal,
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Flexible(
                                        flex: stack ? 0 : 1,
                                        fit: stack
                                            ? FlexFit.loose
                                            : FlexFit.tight,
                                        child: InkWell(
                                          onTap: _selectDate,
                                          borderRadius: BorderRadius.circular(
                                            12,
                                          ),
                                          child: InputDecorator(
                                            decoration: const InputDecoration(
                                              labelText: 'Due Date *',
                                              suffixIcon: Icon(
                                                Icons.calendar_today_outlined,
                                              ),
                                            ),
                                            child: Text(
                                              DateFormat(
                                                'EEE, MMM d, yyyy',
                                              ).format(_dueDate),
                                            ),
                                          ),
                                        ),
                                      ),
                                      SizedBox(
                                        width: stack ? 0 : 12,
                                        height: stack ? 12 : 0,
                                      ),
                                      Flexible(
                                        flex: stack ? 0 : 1,
                                        fit: stack
                                            ? FlexFit.loose
                                            : FlexFit.tight,
                                        child: InkWell(
                                          onTap: _selectTime,
                                          borderRadius: BorderRadius.circular(
                                            12,
                                          ),
                                          child: InputDecorator(
                                            decoration: InputDecoration(
                                              labelText: 'Time (Opt)',
                                              suffixIcon: _dueTime != null
                                                  ? IconButton(
                                                      icon: const Icon(
                                                        Icons.close_rounded,
                                                        size: 18,
                                                      ),
                                                      tooltip: 'Clear time',
                                                      onPressed: () => setState(
                                                        () => _dueTime = null,
                                                      ),
                                                    )
                                                  : const Icon(
                                                      Icons
                                                          .access_time_outlined,
                                                    ),
                                            ),
                                            child: Text(
                                              _dueTime?.format(context) ??
                                                  'None',
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 14),
                                  Text(
                                    'Remind me',
                                    style: theme.textTheme.labelMedium
                                        ?.copyWith(
                                          color: c.onSurfaceVariant,
                                          fontWeight: FontWeight.w600,
                                        ),
                                  ),
                                  const SizedBox(height: 8),
                                  Wrap(
                                    spacing: 8,
                                    children: [
                                      for (final minutes in {
                                        0,
                                        15,
                                        60,
                                        1440,
                                        ..._reminderOffsets,
                                      })
                                        FilterChip(
                                          label: Text(
                                            minutes == 1440
                                                ? '1 day'
                                                : minutes == 60
                                                ? '1 hour'
                                                : minutes == 0
                                                ? 'At deadline'
                                                : '$minutes min',
                                          ),
                                          selected: _reminderOffsets.contains(
                                            minutes,
                                          ),
                                          onSelected: (v) => setState(() {
                                            if (v) {
                                              _reminderOffsets.add(minutes);
                                            } else {
                                              _reminderOffsets.removeWhere(
                                                (e) => e == minutes,
                                              );
                                            }
                                          }),
                                        ),
                                    ],
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    !settings.notificationsEnabled ||
                                            !settings.enabledTaskTypes.contains(
                                              _selectedType.name,
                                            ) ||
                                            subjectsAsync.valueOrNull?.any(
                                                  (s) =>
                                                      s.id ==
                                                          _selectedSubjectId &&
                                                      !s.plannerNotificationsEnabled,
                                                ) ==
                                                true
                                        ? 'Reminders disabled in settings.'
                                        : _dueTime == null
                                        ? 'Without a time, reminders count back from 11:59 PM.'
                                        : 'Only future reminders will be scheduled.',
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: c.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 12),
                            _sectionCard(
                              context,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Details (Optional)',
                                    style: theme.textTheme.labelLarge?.copyWith(
                                      color: c.primary,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  TextFormField(
                                    controller: _descController,
                                    decoration: const InputDecoration(
                                      labelText: 'Description',
                                      hintText:
                                          'Submission instructions or scope',
                                      prefixIcon: Icon(Icons.subject_rounded),
                                    ),
                                    maxLines: 2,
                                  ),
                                  const SizedBox(height: 12),
                                  TextFormField(
                                    controller: _notesController,
                                    decoration: const InputDecoration(
                                      labelText: 'Private Notes',
                                      prefixIcon: Icon(Icons.notes_rounded),
                                    ),
                                    maxLines: 2,
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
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
                        onPressed: _saving
                            ? null
                            : () => Navigator.of(context).pop(),
                        child: const Text('Cancel'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      flex: 2,
                      child: FilledButton(
                        onPressed: _saving ? null : _saveTask,
                        child: Text(isEditing ? 'Save Changes' : 'Create Task'),
                      ),
                    ),
                  ],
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
    backgroundColor: Colors.transparent,
    builder: (context) => TaskFormSheet(taskId: taskId),
  );
}

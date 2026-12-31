import '../../../core/widgets/app_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/constants/app_spacing.dart';
import '../../../core/enums/day_of_week.dart';
import '../../../core/enums/lecture_type.dart';
import '../../../core/errors/app_exception.dart';
import '../../../database/collections/schedule_collection.dart';
import '../../../engines/schedule_engine.dart';
import '../../settings/providers/semester_provider.dart';
import '../../subjects/providers/subject_providers.dart';
import '../providers/schedule_providers.dart';

class ScheduleFormSheet extends ConsumerStatefulWidget {
  final int? scheduleId;
  final int? dayOfWeek;

  const ScheduleFormSheet({super.key, this.scheduleId, this.dayOfWeek});

  @override
  ConsumerState<ScheduleFormSheet> createState() => _ScheduleFormSheetState();
}

class _ScheduleFormSheetState extends ConsumerState<ScheduleFormSheet> {
  final _formKey = GlobalKey<FormState>();

  int? _selectedSubjectId;
  LectureType _selectedType = LectureType.lecture;
  TimeOfDay? _startTime;
  TimeOfDay? _endTime;
  final _roomController = TextEditingController();
  final _facultyController = TextEditingController();
  late int _dayOfWeek;

  bool _isLoading = true;
  bool _saving = false;
  String? _error;
  int? _semesterId;
  Schedule? _existingSchedule;

  @override
  void initState() {
    super.initState();
    _dayOfWeek = widget.dayOfWeek ?? DayOfWeek.monday.value;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _loadData();
    });
  }

  Future<void> _loadData() async {
    try {
      _semesterId = ref.read(semesterStateProvider)?.id;
      if (_semesterId == null) {
        throw const ValidationException('Choose a semester first.');
      }
      if (widget.scheduleId != null) {
        _existingSchedule = await ref
            .read(scheduleRepositoryProvider)
            .getById(widget.scheduleId!);
        if (!mounted) return;
        if (_existingSchedule == null ||
            _existingSchedule!.semesterId != _semesterId) {
          throw const ValidationException('Class no longer available.');
        }
        _selectedSubjectId = _existingSchedule!.subjectId;
        _dayOfWeek = _existingSchedule!.dayOfWeek;
        _selectedType = _existingSchedule!.type;
        _startTime = _parseTime(_existingSchedule!.startTime);
        _endTime = _parseTime(_existingSchedule!.endTime);
        _roomController.text = _existingSchedule!.room ?? '';
        _facultyController.text = _existingSchedule!.facultyOverride ?? '';
      }
      if (mounted) setState(() => _isLoading = false);
    } catch (e) {
      if (mounted) {
        _showError(
          e is AppException ? e.message : 'Unable to open this class.',
        );
        Navigator.of(context).pop();
      }
    }
  }

  TimeOfDay _parseTime(String time) {
    // Stored times can be malformed (legacy/imported rows); never crash
    // the form or roll 99:99 into a different time of day.
    final parts = time.split(':');
    final hour = parts.length == 2 ? int.tryParse(parts[0]) : null;
    final minute = parts.length == 2 ? int.tryParse(parts[1]) : null;
    if (hour == null ||
        minute == null ||
        hour < 0 ||
        hour > 23 ||
        minute < 0 ||
        minute > 59) {
      return const TimeOfDay(hour: 9, minute: 0);
    }
    return TimeOfDay(hour: hour, minute: minute);
  }

  String _formatTime(TimeOfDay time) {
    return '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';
  }

  int _toMinutes(TimeOfDay t) => t.hour * 60 + t.minute;

  @override
  void dispose() {
    _roomController.dispose();
    _facultyController.dispose();
    super.dispose();
  }

  Future<void> _selectTime(BuildContext context, bool isStart) async {
    final initialTime = isStart
        ? (_startTime ?? const TimeOfDay(hour: 9, minute: 0))
        : (_endTime ?? const TimeOfDay(hour: 10, minute: 0));

    final picked = await showTimePicker(
      context: context,
      initialTime: initialTime,
      builder: (context, child) {
        return MediaQuery(
          data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
          child: child!,
        );
      },
    );

    if (picked != null && mounted) {
      setState(() {
        _error = null;
        if (isStart) {
          _startTime = picked;
          if (_endTime == null && picked.hour < 23) {
            _endTime = TimeOfDay(hour: picked.hour + 1, minute: picked.minute);
          }
        } else {
          _endTime = picked;
        }
      });
    }
  }

  void _applyQuickDuration(int hours) {
    final start = _startTime ?? const TimeOfDay(hour: 9, minute: 0);
    final endMinutes = (_toMinutes(start) + hours * 60).clamp(0, 23 * 60 + 59);
    setState(() {
      _error = null;
      _startTime ??= start;
      _endTime = TimeOfDay(hour: endMinutes ~/ 60, minute: endMinutes % 60);
    });
  }

  Future<void> _save() async {
    if (_saving || !_formKey.currentState!.validate()) return;

    if (_selectedSubjectId == null) {
      _showError('Please select a subject');
      return;
    }
    if (_startTime == null || _endTime == null) {
      _showError('Please select both start and end times');
      return;
    }

    final startStr = _formatTime(_startTime!);
    final endStr = _formatTime(_endTime!);

    try {
      setState(() {
        _saving = true;
        _error = null;
      });
      ScheduleEngine.validateTimeRange(startStr, endStr);

      // Never treat loading/error as an empty day: overlap validation
      // must see the real slots or block the save.
      final daySlots = await ref.read(
        schedulesForDayProvider(_dayOfWeek).future,
      );
      final newStart = _toMinutes(_startTime!);
      final newEnd = _toMinutes(_endTime!);
      for (final existing in daySlots) {
        if (existing.id == _existingSchedule?.id) continue;
        final exStart = _toMinutes(_parseTime(existing.startTime));
        final exEnd = _toMinutes(_parseTime(existing.endTime));
        if (newStart < exEnd && newEnd > exStart) {
          throw ValidationException(
            'Overlaps with an existing class (${existing.startTime} – ${existing.endTime}).',
          );
        }
      }

      final repo = ref.read(scheduleRepositoryProvider);

      final schedule = _existingSchedule ?? Schedule();
      schedule.subjectId = _selectedSubjectId!;
      schedule.dayOfWeek = _dayOfWeek;
      schedule.type = _selectedType;
      schedule.startTime = startStr;
      schedule.endTime = endStr;
      schedule.room = _roomController.text.trim().isEmpty
          ? null
          : _roomController.text.trim();
      schedule.facultyOverride = _facultyController.text.trim().isEmpty
          ? null
          : _facultyController.text.trim();

      if (_semesterId != ref.read(semesterStateProvider)?.id ||
          ref
                  .read(subjectsProvider)
                  .valueOrNull
                  ?.any((s) => s.id == schedule.subjectId) !=
              true) {
        throw const ValidationException(
          'Select an active subject in this semester.',
        );
      }
      schedule.semesterId = _semesterId!;
      if (widget.scheduleId == null) {
        await repo.create(schedule);
      } else {
        await repo.update(schedule);
      }
      if (mounted) Navigator.of(context).pop();
    } on AppException catch (e) {
      _showError(e.message);
    } catch (_) {
      _showError('Could not save class. Please try again.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _showError(String message) {
    if (!mounted) return;
    if (!_isLoading) {
      setState(() => _error = message);
      return;
    }
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _delete() async {
    if (_saving || _existingSchedule == null) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: appDialogTitle(
          dialog,
          icon: Icons.event_busy_outlined,
          title: 'Remove recurring class?',
          destructive: true,
        ),
        content: const Text(
          'This removes the weekly time slot. Recorded attendance will be kept.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (!mounted ||
        ok != true ||
        ref.read(semesterStateProvider)?.id != _semesterId) {
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref.read(scheduleRepositoryProvider).delete(widget.scheduleId!);
      if (mounted) Navigator.of(context).pop();
    } catch (_) {
      _showError('Unable to remove class.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    final isEditing = widget.scheduleId != null;
    final stack =
        MediaQuery.sizeOf(context).width < 370 ||
        MediaQuery.textScalerOf(context).scale(16) > 18;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final subjectsAsync = ref.watch(subjectsProvider);

    final durationMinutes = (_startTime != null && _endTime != null)
        ? _toMinutes(_endTime!) - _toMinutes(_startTime!)
        : null;
    final invalidRange = durationMinutes != null && durationMinutes <= 0;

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
                      Icons.schedule_rounded,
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
                          isEditing ? 'Edit Class' : 'Add Class',
                          style: theme.textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          isEditing
                              ? 'Update weekly timetable slot'
                              : 'Add a recurring class to your timetable',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: c.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (isEditing)
                    IconButton(
                      icon: Icon(Icons.delete_outline_rounded, color: c.error),
                      tooltip: 'Delete Class',
                      onPressed: _saving || _isLoading ? null : _delete,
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
                                    'Subject & Format',
                                    style: theme.textTheme.labelLarge?.copyWith(
                                      color: c.primary,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  subjectsAsync.when(
                                    data: (subjects) {
                                      if (subjects.isEmpty) {
                                        return Text(
                                          'You need to create a subject first.',
                                          style: TextStyle(color: c.error),
                                        );
                                      }
                                      return DropdownButtonFormField<int>(
                                        decoration: const InputDecoration(
                                          labelText: 'Subject *',
                                          prefixIcon: Icon(
                                            Icons.auto_stories_outlined,
                                          ),
                                        ),
                                        initialValue:
                                            subjects.any(
                                              (s) => s.id == _selectedSubjectId,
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
                                                      decoration: BoxDecoration(
                                                        shape: BoxShape.circle,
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
                                        validator: (val) =>
                                            val == null ? 'Required' : null,
                                      );
                                    },
                                    loading: () =>
                                        const LinearProgressIndicator(),
                                    error: (_, __) =>
                                        const Text('Failed to load subjects'),
                                  ),
                                  const SizedBox(height: 14),
                                  Text(
                                    'Day of Week',
                                    style: theme.textTheme.labelMedium
                                        ?.copyWith(
                                          color: c.onSurfaceVariant,
                                          fontWeight: FontWeight.w600,
                                        ),
                                  ),
                                  const SizedBox(height: 8),
                                  Row(
                                    children: [
                                      for (final d in DayOfWeek.values)
                                        Expanded(
                                          child: Padding(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 2,
                                            ),
                                            child: ChoiceChip(
                                              label: Text(
                                                d.shortLabel.substring(0, 1),
                                                style: const TextStyle(
                                                  fontWeight: FontWeight.w700,
                                                ),
                                              ),
                                              tooltip: d.label,
                                              showCheckmark: false,
                                              padding: EdgeInsets.zero,
                                              selected: _dayOfWeek == d.value,
                                              onSelected: (_) => setState(
                                                () => _dayOfWeek = d.value,
                                              ),
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                  const SizedBox(height: 14),
                                  Text(
                                    'Class Type',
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
                                      for (final t in LectureType.values)
                                        ChoiceChip(
                                          label: Text(
                                            t.name[0].toUpperCase() +
                                                t.name.substring(1),
                                          ),
                                          selected: _selectedType == t,
                                          onSelected: (_) =>
                                              setState(() => _selectedType = t),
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
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          'Time Slot',
                                          style: theme.textTheme.labelLarge
                                              ?.copyWith(
                                                color: c.primary,
                                                fontWeight: FontWeight.w700,
                                              ),
                                        ),
                                      ),
                                      if (durationMinutes != null)
                                        Text(
                                          invalidRange
                                              ? 'Invalid range'
                                              : durationMinutes < 60
                                              ? '${durationMinutes}m'
                                              : '${durationMinutes ~/ 60}h${durationMinutes % 60 == 0 ? '' : ' ${durationMinutes % 60}m'}',
                                          style: theme.textTheme.labelMedium
                                              ?.copyWith(
                                                color: invalidRange
                                                    ? c.error
                                                    : c.onSurfaceVariant,
                                                fontWeight: FontWeight.w700,
                                              ),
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
                                          onTap: () =>
                                              _selectTime(context, true),
                                          borderRadius: BorderRadius.circular(
                                            12,
                                          ),
                                          child: InputDecorator(
                                            decoration: const InputDecoration(
                                              labelText: 'Start Time *',
                                              suffixIcon: Icon(
                                                Icons.access_time_outlined,
                                              ),
                                            ),
                                            child: Text(
                                              _startTime != null
                                                  ? _formatTime(_startTime!)
                                                  : 'Select Time',
                                            ),
                                          ),
                                        ),
                                      ),
                                      SizedBox(
                                        width: stack ? 0 : 12,
                                        height: stack ? 14 : 0,
                                      ),
                                      Flexible(
                                        flex: stack ? 0 : 1,
                                        fit: stack
                                            ? FlexFit.loose
                                            : FlexFit.tight,
                                        child: InkWell(
                                          onTap: () =>
                                              _selectTime(context, false),
                                          borderRadius: BorderRadius.circular(
                                            12,
                                          ),
                                          child: InputDecorator(
                                            decoration: InputDecoration(
                                              labelText: 'End Time *',
                                              errorText: invalidRange
                                                  ? 'Must be after start'
                                                  : null,
                                              suffixIcon: const Icon(
                                                Icons.access_time_outlined,
                                              ),
                                            ),
                                            child: Text(
                                              _endTime != null
                                                  ? _formatTime(_endTime!)
                                                  : 'Select Time',
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 10),
                                  Wrap(
                                    spacing: 8,
                                    children: [
                                      ActionChip(
                                        label: const Text('+1h duration'),
                                        visualDensity: VisualDensity.compact,
                                        onPressed: () => _applyQuickDuration(1),
                                      ),
                                      ActionChip(
                                        label: const Text('+2h lab'),
                                        visualDensity: VisualDensity.compact,
                                        onPressed: () => _applyQuickDuration(2),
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
                                    'Location & Instructor (Optional)',
                                    style: theme.textTheme.labelLarge?.copyWith(
                                      color: c.primary,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  TextFormField(
                                    controller: _roomController,
                                    decoration: const InputDecoration(
                                      labelText: 'Room / Lab',
                                      hintText: 'e.g. Room 209 or CSE Lab',
                                      prefixIcon: Icon(
                                        Icons.location_on_outlined,
                                      ),
                                    ),
                                    textInputAction: TextInputAction.next,
                                  ),
                                  const SizedBox(height: 12),
                                  TextFormField(
                                    controller: _facultyController,
                                    decoration: const InputDecoration(
                                      labelText: 'Faculty Override',
                                      prefixIcon: Icon(Icons.person_outline),
                                    ),
                                    textCapitalization:
                                        TextCapitalization.words,
                                    textInputAction: TextInputAction.done,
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
                        onPressed: _saving ? null : _save,
                        child: Text(isEditing ? 'Save Changes' : 'Add Class'),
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

/// Helper function to show the schedule form as a bottom sheet
Future<void> showScheduleFormSheet(
  BuildContext context, {
  int? scheduleId,
  int? dayOfWeek,
}) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (context) =>
        ScheduleFormSheet(scheduleId: scheduleId, dayOfWeek: dayOfWeek),
  );
}

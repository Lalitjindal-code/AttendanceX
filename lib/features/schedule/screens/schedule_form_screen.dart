import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/app_spacing.dart';
import '../../../core/enums/day_of_week.dart';
import '../../../core/enums/lecture_type.dart';
import '../../../core/errors/app_exception.dart';
import '../../../database/collections/schedule_collection.dart';
import '../../../engines/schedule_engine.dart';
import 'package:attendify/features/schedule/providers/schedule_providers.dart';
import 'package:attendify/features/settings/providers/semester_provider.dart';
import '../../subjects/providers/subject_providers.dart';

class ScheduleFormSheet extends ConsumerStatefulWidget {
  final int? scheduleId;
  final int? dayOfWeek;

  const ScheduleFormSheet({
    super.key,
    this.scheduleId,
    this.dayOfWeek,
  });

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
            e is AppException ? e.message : 'Unable to open this class.');
        Navigator.of(context).pop();
      }
    }
  }

  TimeOfDay _parseTime(String time) {
    final parts = time.split(':');
    return TimeOfDay(hour: int.parse(parts[0]), minute: int.parse(parts[1]));
  }

  String _formatTime(TimeOfDay time) {
    return '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';
  }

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
            'Select an active subject in this semester.');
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
    } catch (e) {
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
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  Future<void> _delete() async {
    if (_saving || _existingSchedule == null) return;
    final ok = await showDialog<bool>(
        context: context,
        builder: (dialog) => AlertDialog(
                title: const Text('Remove recurring class?'),
                content: const Text(
                    'This removes the weekly time slot. Recorded attendance will be kept.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(dialog, false),
                      child: const Text('Cancel')),
                  FilledButton(
                      onPressed: () => Navigator.pop(dialog, true),
                      child: const Text('Remove'))
                ]));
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

  @override
  Widget build(BuildContext context) {
    final isEditing = widget.scheduleId != null;
    final stack = MediaQuery.sizeOf(context).width < 370 ||
        MediaQuery.textScalerOf(context).scale(16) > 18;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final subjectsAsync = ref.watch(subjectsProvider);

    return Container(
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
                    child: const Icon(Icons.schedule, size: 20)),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    isEditing ? 'Edit Class' : 'Add Class',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
                if (isEditing)
                  IconButton(
                    icon: Icon(Icons.delete_outline,
                        color: Theme.of(context).colorScheme.error),
                    tooltip: 'Delete Class',
                    onPressed: _saving || _isLoading ? null : _delete,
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
                padding:
                    const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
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
                    padding: EdgeInsets.only(
                      left: AppSpacing.lg,
                      right: AppSpacing.lg,
                      top: AppSpacing.md,
                      bottom: AppSpacing.xl + bottomInset,
                    ),
                    child: Form(
                      key: _formKey,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          subjectsAsync.when(
                            data: (subjects) {
                              if (subjects.isEmpty) {
                                return Text(
                                  'You need to create a subject first.',
                                  style: TextStyle(
                                      color:
                                          Theme.of(context).colorScheme.error),
                                );
                              }
                              return DropdownButtonFormField<int>(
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
                                validator: (val) =>
                                    val == null ? 'Required' : null,
                              );
                            },
                            loading: () => const LinearProgressIndicator(),
                            error: (_, __) =>
                                const Text('Failed to load subjects'),
                          ),
                          const SizedBox(height: AppSpacing.lg),
                          Flex(
                            direction: stack ? Axis.vertical : Axis.horizontal,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Flexible(
                                flex: stack ? 0 : 1,
                                fit: stack ? FlexFit.loose : FlexFit.tight,
                                child: DropdownButtonFormField<DayOfWeek>(
                                  isExpanded: true,
                                  decoration:
                                      const InputDecoration(labelText: 'Day'),
                                  initialValue: DayOfWeek.fromInt(_dayOfWeek),
                                  items: DayOfWeek.values
                                      .map((d) => DropdownMenuItem(
                                          value: d,
                                          child: Text(d.label,
                                              overflow: TextOverflow.ellipsis)))
                                      .toList(),
                                  onChanged: (val) {
                                    if (val != null) {
                                      setState(() => _dayOfWeek = val.value);
                                    }
                                  },
                                ),
                              ),
                              SizedBox(
                                  width: stack ? 0 : 12,
                                  height: stack ? 16 : 0),
                              Flexible(
                                flex: stack ? 0 : 1,
                                fit: stack ? FlexFit.loose : FlexFit.tight,
                                child: DropdownButtonFormField<LectureType>(
                                  isExpanded: true,
                                  decoration:
                                      const InputDecoration(labelText: 'Type'),
                                  initialValue: _selectedType,
                                  items: LectureType.values
                                      .map((t) => DropdownMenuItem(
                                          value: t,
                                          child: Text(
                                              t.name[0].toUpperCase() +
                                                  t.name.substring(1),
                                              overflow: TextOverflow.ellipsis)))
                                      .toList(),
                                  onChanged: (val) {
                                    if (val != null) {
                                      setState(() => _selectedType = val);
                                    }
                                  },
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: AppSpacing.lg),
                          Flex(
                            direction: stack ? Axis.vertical : Axis.horizontal,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Flexible(
                                flex: stack ? 0 : 1,
                                fit: stack ? FlexFit.loose : FlexFit.tight,
                                child: InkWell(
                                  onTap: () => _selectTime(context, true),
                                  borderRadius: BorderRadius.circular(8),
                                  child: InputDecorator(
                                    decoration: const InputDecoration(
                                      labelText: 'Start Time *',
                                      suffixIcon:
                                          Icon(Icons.access_time_outlined),
                                    ),
                                    child: Text(_startTime != null
                                        ? _formatTime(_startTime!)
                                        : 'Select Time'),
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
                                  onTap: () => _selectTime(context, false),
                                  borderRadius: BorderRadius.circular(8),
                                  child: InputDecorator(
                                    decoration: const InputDecoration(
                                      labelText: 'End Time *',
                                      suffixIcon:
                                          Icon(Icons.access_time_outlined),
                                    ),
                                    child: Text(_endTime != null
                                        ? _formatTime(_endTime!)
                                        : 'Select Time'),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: AppSpacing.lg),
                          TextFormField(
                            controller: _roomController,
                            decoration: const InputDecoration(
                              labelText: 'Room (Optional)',
                              prefixIcon: Icon(Icons.location_on_outlined),
                            ),
                            textInputAction: TextInputAction.next,
                          ),
                          const SizedBox(height: AppSpacing.lg),
                          TextFormField(
                            controller: _facultyController,
                            decoration: const InputDecoration(
                              labelText: 'Faculty Override (Optional)',
                              prefixIcon: Icon(Icons.person_outline),
                            ),
                            textInputAction: TextInputAction.done,
                          ),
                          const SizedBox(height: AppSpacing.xxl),
                          FilledButton(
                            onPressed: _saving ? null : _save,
                            child:
                                Text(isEditing ? 'Save Changes' : 'Add Class'),
                          ),
                        ],
                      ),
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

/// Helper function to show the schedule form as a bottom sheet
Future<void> showScheduleFormSheet(BuildContext context,
    {int? scheduleId, int? dayOfWeek}) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (context) => ScheduleFormSheet(
      scheduleId: scheduleId,
      dayOfWeek: dayOfWeek,
    ),
  );
}

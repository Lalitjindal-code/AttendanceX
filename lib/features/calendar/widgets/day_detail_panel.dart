import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_spacing.dart';
import '../../../core/widgets/app_dialog.dart';
import '../../../core/enums/attendance_status.dart';
import '../../../core/enums/exam_type.dart';
import '../../../core/utils/haptics.dart';
import '../../attendance/providers/attendance_providers.dart';
import '../../planner/widgets/task_card.dart';
import '../../settings/providers/semester_provider.dart';
import '../models/calendar_state.dart';
import '../models/daily_attendance_item.dart';
import '../providers/calendar_provider.dart';
import 'daily_attendance_card.dart';

class DayDetailPanel extends ConsumerWidget {
  final CalendarState state;

  const DayDetailPanel({super.key, required this.state});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final items = state.selectedDayDetails.items;
    final tasks = state.selectedDayTasks;

    if (items.isEmpty && tasks.isEmpty) {
      return SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.md,
            AppSpacing.lg,
            AppSpacing.md,
            AppSpacing.xl,
          ),
          child: Container(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.xl,
              vertical: AppSpacing.xxl,
            ),
            decoration: BoxDecoration(
              color: colorScheme.surfaceContainerLow,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: colorScheme.outlineVariant.withValues(alpha: 0.6),
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.event_busy_outlined,
                  size: 48,
                  color: colorScheme.onSurfaceVariant.withValues(alpha: 0.45),
                ),
                const SizedBox(height: AppSpacing.md),
                Text(
                  'No classes or tasks scheduled for',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  DateFormat('MMMM d, yyyy').format(state.selectedDate),
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: colorScheme.onSurface,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final children = <Widget>[];

    if (items.isNotEmpty) {
      final markedCount = items
          .where(
            (i) => i.status != null && i.status != AttendanceStatus.pending,
          )
          .length;
      final unmarkedCount = items.length - markedCount;

      children.add(
        Padding(
          padding: const EdgeInsets.only(
            bottom: AppSpacing.md,
            left: AppSpacing.xs,
            right: AppSpacing.xs,
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Classes',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                        color: colorScheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      unmarkedCount == 0
                          ? '$markedCount marked · all done'
                          : '$markedCount marked · $unmarkedCount unmarked',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    const SizedBox(height: 6),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(999),
                      child: LinearProgressIndicator(
                        value: markedCount / items.length,
                        minHeight: 3,
                        color: colorScheme.primary,
                        backgroundColor: colorScheme.surfaceContainerHighest,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              FilledButton.tonalIcon(
                onPressed: () => _showMarkDaySheet(context, ref, state),
                icon: const Icon(Icons.edit_calendar_rounded, size: 17),
                label: const Text('Mark Day'),
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 8,
                  ),
                  minimumSize: const Size(0, 38),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
      children.addAll(
        items.map(
          (item) => DailyAttendanceCard(item: item, date: state.selectedDate),
        ),
      );
      children.add(const SizedBox(height: AppSpacing.lg));
    }

    if (tasks.isNotEmpty) {
      children.add(
        Padding(
          padding: const EdgeInsets.only(
            bottom: AppSpacing.sm,
            left: AppSpacing.xs,
          ),
          child: Text(
            'Tasks & Deadlines',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w800,
              color: colorScheme.onSurface,
            ),
          ),
        ),
      );
      children.addAll(
        tasks.map((task) {
          final subject = state.allSubjects
              .where((s) => s.id == task.subjectId)
              .firstOrNull;
          return Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.sm),
            child: TaskCard(task: task, subject: subject),
          );
        }),
      );
    }

    return SliverPadding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm,
      ),
      sliver: SliverList.list(children: children),
    );
  }

  void _showMarkDaySheet(
    BuildContext context,
    WidgetRef ref,
    CalendarState initialState,
  ) {
    final parentMessenger = ScaffoldMessenger.of(context);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      useRootNavigator: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _MarkDaySheet(
        initialState: initialState,
        parentMessenger: parentMessenger,
      ),
    );
  }
}

class _MarkDaySheet extends ConsumerStatefulWidget {
  final CalendarState initialState;
  final ScaffoldMessengerState parentMessenger;

  const _MarkDaySheet({
    required this.initialState,
    required this.parentMessenger,
  });

  @override
  ConsumerState<_MarkDaySheet> createState() => _MarkDaySheetState();
}

class _MarkDaySheetState extends ConsumerState<_MarkDaySheet> {
  static final DateFormat _dateFormat = DateFormat('EEEE, MMMM d, yyyy');

  AttendanceStatus? _selectedStatus;
  ExamType _selectedExamType = ExamType.midSem1;
  final Set<String> _selectedKeys = {};
  DateTime? _initializedForDate;
  bool _saving = false;
  String? _error;

  String _keyFor(DailyAttendanceItem item) => item.schedule != null
      ? 's_${item.schedule!.id}'
      : (item.attendance != null
            ? 'a_${item.attendance!.id}'
            : 'm_${item.subject.id}');

  void _syncSelectionForDate(DateTime date, List<DailyAttendanceItem> classes) {
    final normalized = DateTime(date.year, date.month, date.day);
    final validKeys = classes.map(_keyFor).toSet();
    if (_initializedForDate != normalized) {
      _initializedForDate = normalized;
      _selectedKeys
        ..clear()
        ..addAll(validKeys);
    } else {
      _selectedKeys.retainAll(validKeys);
    }
  }

  static const _statusOptions = [
    (
      status: AttendanceStatus.gt,
      label: 'GT',
      subtitle: 'Excused / duty',
      icon: Icons.stars_rounded,
    ),
    (
      status: AttendanceStatus.medical,
      label: 'Medical',
      subtitle: 'Medical leave',
      icon: Icons.local_hospital_rounded,
    ),
    (
      status: AttendanceStatus.holiday,
      label: 'Holiday',
      subtitle: 'Excluded from total',
      icon: Icons.beach_access_rounded,
    ),
    (
      status: AttendanceStatus.exam,
      label: 'Exam',
      subtitle: 'Excluded exam day',
      icon: Icons.assignment_rounded,
    ),
  ];

  Color _colorFor(BuildContext context, AttendanceStatus status) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    switch (status) {
      case AttendanceStatus.gt:
        return isDark ? AppColors.gtDark : AppColors.gt;
      case AttendanceStatus.medical:
        return isDark ? AppColors.medicalDark : AppColors.medical;
      case AttendanceStatus.holiday:
        return isDark ? AppColors.holidayDark : AppColors.holiday;
      case AttendanceStatus.exam:
        return isDark ? AppColors.examDark : AppColors.exam;
      default:
        return Theme.of(context).colorScheme.primary;
    }
  }

  Future<void> _pickDate(DateTime currentDate) async {
    final first = DateTime(1900, 1, 1);
    final last = DateTime(2200, 12, 31);
    final initial = currentDate.isBefore(first)
        ? first
        : (currentDate.isAfter(last) ? last : currentDate);
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: first,
      lastDate: last,
    );
    if (!mounted || picked == null) return;
    final normalized = DateTime(picked.year, picked.month, picked.day);
    ref.read(calendarSelectedDateProvider.notifier).setDate(normalized);
    ref.read(calendarFocusedDateProvider.notifier).setDate(normalized);
    ref.read(calendarVisibleMonthProvider.notifier).setMonth(normalized);
    setState(() => _error = null);
  }

  Future<void> _applyStatus(
    DateTime date,
    List<DailyAttendanceItem> allClasses,
  ) async {
    if (_saving) return;
    final status = _selectedStatus;
    if (status == null) {
      setState(() => _error = 'Select a status to apply.');
      return;
    }
    if (allClasses.isEmpty) {
      setState(() => _error = 'No classes scheduled for this date.');
      return;
    }
    final selectedClasses = allClasses
        .where((item) => _selectedKeys.contains(_keyFor(item)))
        .toList();
    if (selectedClasses.isEmpty) {
      setState(() => _error = 'Select at least one class to apply.');
      return;
    }
    final semester = ref.read(semesterStateProvider);
    if (semester == null) {
      setState(() => _error = 'No active semester selected.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final repo = ref.read(attendanceRepositoryProvider);
      final isFullDay = selectedClasses.length == allClasses.length;
      final examType = status == AttendanceStatus.exam
          ? _selectedExamType
          : null;
      if (isFullDay) {
        await repo.markFullDayStatus(
          date,
          semester.id,
          status,
          examType: examType,
        );
      } else {
        await repo.markSelectedClassesStatus(
          date: date,
          semesterId: semester.id,
          status: status,
          examType: examType,
          items: selectedClasses
              .map(
                (item) => (
                  subjectId: item.subject.id,
                  scheduleId: item.schedule?.id,
                  attendanceId: item.attendance?.id,
                ),
              )
              .toList(),
        );
      }
      Haptics.light();
      final statusLabel = status == AttendanceStatus.exam
          ? 'Exam (${_selectedExamType.displayName})'
          : status.name.toUpperCase();
      final count = selectedClasses.length;
      final msg = isFullDay
          ? 'Marked entire day as $statusLabel'
          : 'Marked $count ${count == 1 ? 'class' : 'classes'} as $statusLabel';
      if (mounted) {
        Navigator.of(context).pop();
      }
      widget.parentMessenger.hideCurrentSnackBar();
      widget.parentMessenger.showSnackBar(
        SnackBar(content: Text(msg), behavior: SnackBarBehavior.floating),
      );
    } catch (_) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = 'Could not update attendance. Please try again.';
        });
      }
    }
  }

  Future<void> _confirmClearDay(DateTime date) async {
    if (_saving) return;
    final semesterId = ref.read(semesterStateProvider)?.id;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        final c = Theme.of(dialogContext).colorScheme;
        return AlertDialog(
          title: appDialogTitle(
            dialogContext,
            icon: Icons.cleaning_services_outlined,
            title: 'Clear attendance for ${DateFormat.yMMMd().format(date)}?',
            destructive: true,
          ),
          content: Text(
            'This will erase all attendance entries marked for this day.',
            style: TextStyle(color: c.onSurfaceVariant),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: Text(
                'Cancel',
                style: TextStyle(color: c.onSurfaceVariant),
              ),
            ),
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: Text('Clear', style: TextStyle(color: c.error)),
            ),
          ],
        );
      },
    );

    if (confirm != true || !mounted) return;
    final semester = ref.read(semesterStateProvider);
    if (semester == null || semester.id != semesterId) return;

    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref
          .read(attendanceRepositoryProvider)
          .deleteAttendancesByDate(date, semester.id);
      Haptics.heavy();
      if (mounted) {
        Navigator.of(context).pop();
      }
      widget.parentMessenger.hideCurrentSnackBar();
      widget.parentMessenger.showSnackBar(
        const SnackBar(
          content: Text('Attendance cleared for selected date'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (_) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = 'Could not clear attendance. Please try again.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final liveState =
        ref.watch(calendarNotifierProvider).valueOrNull ?? widget.initialState;
    final date = liveState.selectedDate;
    final classes = liveState.selectedDayDetails.items;
    _syncSelectionForDate(date, classes);
    final selectedCount = classes
        .where((item) => _selectedKeys.contains(_keyFor(item)))
        .length;
    final allSelected = classes.isNotEmpty && selectedCount == classes.length;

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.9,
      ),
      decoration: BoxDecoration(
        color: colorScheme.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Center(
            child: Container(
              margin: const EdgeInsets.only(top: AppSpacing.sm),
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: colorScheme.onSurfaceVariant.withValues(alpha: 0.35),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.xl,
              AppSpacing.xs,
              AppSpacing.sm,
              0,
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Mark Entire Day',
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close_rounded),
                  tooltip: 'Close',
                  onPressed: _saving ? null : () => Navigator.of(context).pop(),
                ),
              ],
            ),
          ),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg,
                0,
                AppSpacing.lg,
                AppSpacing.md,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Date selector pill
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.md,
                      vertical: AppSpacing.xs,
                    ),
                    decoration: BoxDecoration(
                      color: colorScheme.surfaceContainerLow,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: colorScheme.outlineVariant.withValues(
                          alpha: 0.7,
                        ),
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.calendar_today_rounded,
                          size: 16,
                          color: colorScheme.primary,
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(
                          child: Text(
                            _dateFormat.format(date),
                            style: theme.textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        TextButton(
                          onPressed: _saving ? null : () => _pickDate(date),
                          style: TextButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            minimumSize: const Size(0, 30),
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          child: const Text('Change'),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  // Classes selector for the selected day
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          classes.isEmpty
                              ? 'Classes on this day (0)'
                              : 'Select classes ($selectedCount/${classes.length})',
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      if (classes.isNotEmpty)
                        TextButton(
                          onPressed: _saving
                              ? null
                              : () {
                                  setState(() {
                                    _error = null;
                                    if (allSelected) {
                                      _selectedKeys.clear();
                                    } else {
                                      _selectedKeys
                                        ..clear()
                                        ..addAll(classes.map(_keyFor));
                                    }
                                  });
                                },
                          style: TextButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            minimumSize: const Size(0, 28),
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          child: Text(
                            allSelected ? 'Clear selection' : 'Select all',
                            style: const TextStyle(fontSize: 12),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  if (classes.isEmpty)
                    Container(
                      padding: const EdgeInsets.all(AppSpacing.sm),
                      decoration: BoxDecoration(
                        color: colorScheme.surfaceContainerLow,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.info_outline_rounded,
                            size: 16,
                            color: colorScheme.onSurfaceVariant,
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          Expanded(
                            child: Text(
                              'No classes scheduled for this day. Pick another date above.',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ],
                      ),
                    )
                  else
                    Container(
                      padding: const EdgeInsets.all(AppSpacing.xs),
                      decoration: BoxDecoration(
                        color: colorScheme.surfaceContainerLow,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: classes.map((item) {
                          final key = _keyFor(item);
                          final isSelected = _selectedKeys.contains(key);
                          final color = Color(item.subject.colorValue);
                          return FilterChip(
                            selected: isSelected,
                            showCheckmark: true,
                            checkmarkColor: color,
                            avatar: isSelected
                                ? null
                                : Container(
                                    width: 7,
                                    height: 7,
                                    decoration: BoxDecoration(
                                      color: color.withValues(alpha: 0.45),
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                            label: Text(
                              item.schedule != null
                                  ? '${item.subject.name} · ${item.schedule!.startTime}'
                                  : item.subject.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: isSelected
                                    ? colorScheme.onSurface
                                    : colorScheme.onSurfaceVariant,
                                fontWeight: isSelected
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                              ),
                            ),
                            backgroundColor: colorScheme.surface,
                            selectedColor: color.withValues(alpha: 0.16),
                            side: BorderSide(
                              color: isSelected
                                  ? color
                                  : colorScheme.outlineVariant.withValues(
                                      alpha: 0.6,
                                    ),
                              width: isSelected ? 1.4 : 1,
                            ),
                            materialTapTargetSize:
                                MaterialTapTargetSize.shrinkWrap,
                            visualDensity: VisualDensity.compact,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(20),
                            ),
                            onSelected: _saving
                                ? null
                                : (selected) {
                                    setState(() {
                                      _error = null;
                                      if (selected) {
                                        _selectedKeys.add(key);
                                      } else {
                                        _selectedKeys.remove(key);
                                      }
                                    });
                                  },
                          );
                        }).toList(),
                      ),
                    ),
                  if (_error != null) ...[
                    const SizedBox(height: AppSpacing.sm),
                    Container(
                      padding: const EdgeInsets.all(AppSpacing.sm),
                      decoration: BoxDecoration(
                        color: colorScheme.errorContainer,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        _error!,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colorScheme.onErrorContainer,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: AppSpacing.md),
                  Text(
                    'Select status to apply',
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  GridView.count(
                    crossAxisCount: 2,
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    mainAxisSpacing: AppSpacing.sm,
                    crossAxisSpacing: AppSpacing.sm,
                    childAspectRatio: 3.1,
                    children: _statusOptions.map((option) {
                      final color = _colorFor(context, option.status);
                      final selected = _selectedStatus == option.status;
                      return Material(
                        color: selected
                            ? color.withValues(alpha: 0.16)
                            : colorScheme.surfaceContainerLow,
                        borderRadius: BorderRadius.circular(14),
                        child: InkWell(
                          onTap: _saving
                              ? null
                              : () {
                                  setState(() {
                                    _selectedStatus = option.status;
                                    _error = null;
                                  });
                                },
                          borderRadius: BorderRadius.circular(14),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: AppSpacing.sm,
                              vertical: AppSpacing.xs,
                            ),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: selected
                                    ? color
                                    : colorScheme.outlineVariant.withValues(
                                        alpha: 0.7,
                                      ),
                                width: selected ? 1.8 : 1,
                              ),
                            ),
                            child: Row(
                              children: [
                                Icon(option.icon, color: color, size: 20),
                                const SizedBox(width: AppSpacing.xs),
                                Expanded(
                                  child: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        option.label,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: theme.textTheme.labelMedium
                                            ?.copyWith(
                                              fontWeight: FontWeight.w700,
                                              color: selected
                                                  ? color
                                                  : colorScheme.onSurface,
                                            ),
                                      ),
                                      Text(
                                        option.subtitle,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: theme.textTheme.labelSmall
                                            ?.copyWith(
                                              color:
                                                  colorScheme.onSurfaceVariant,
                                              fontSize: 11,
                                            ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                  if (_selectedStatus == AttendanceStatus.exam) ...[
                    const SizedBox(height: AppSpacing.sm),
                    Text(
                      'Exam type',
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Wrap(
                      spacing: AppSpacing.sm,
                      runSpacing: AppSpacing.xs,
                      children: ExamType.values.map((type) {
                        return ChoiceChip(
                          label: Text(type.displayName),
                          selected: _selectedExamType == type,
                          onSelected: _saving
                              ? null
                              : (_) => setState(() => _selectedExamType = type),
                        );
                      }).toList(),
                    ),
                  ],
                  const SizedBox(height: AppSpacing.md),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(44),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    onPressed:
                        (!_saving &&
                            _selectedStatus != null &&
                            selectedCount > 0)
                        ? () => _applyStatus(date, classes)
                        : null,
                    child: _saving
                        ? const SizedBox.square(
                            dimension: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Text(
                            _selectedStatus == null
                                ? 'Select a Status'
                                : (selectedCount == 0
                                      ? 'Select at least 1 class'
                                      : (allSelected
                                            ? 'Apply to all ${classes.length} ${classes.length == 1 ? 'class' : 'classes'}'
                                            : 'Apply to $selectedCount of ${classes.length} classes')),
                          ),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: colorScheme.error,
                      side: BorderSide(
                        color: colorScheme.error.withValues(alpha: 0.4),
                      ),
                      minimumSize: const Size.fromHeight(42),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    onPressed: _saving ? null : () => _confirmClearDay(date),
                    icon: const Icon(Icons.clear_all_rounded, size: 18),
                    label: const Text('CLEAR ALL'),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

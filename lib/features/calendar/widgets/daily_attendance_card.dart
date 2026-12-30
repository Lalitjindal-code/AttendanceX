import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_radius.dart';
import '../../../core/constants/app_spacing.dart';
import '../../../core/enums/attendance_status.dart';
import '../../../core/enums/exam_type.dart';
import '../../../core/enums/lecture_type.dart';
import '../../../core/extensions/attendance_status_extension.dart';
import '../../../core/utils/haptics.dart';
import '../../../database/collections/attendance_collection.dart';
import '../../../database/repositories/attendance_repository.dart';
import '../../attendance/providers/attendance_providers.dart';
import '../../settings/providers/semester_provider.dart';
import '../models/daily_attendance_item.dart';

enum _ClassTimingState { completed, upcoming, unmarked }

class DailyAttendanceCard extends ConsumerWidget {
  final DailyAttendanceItem item;
  final DateTime date;

  const DailyAttendanceCard({
    super.key,
    required this.item,
    required this.date,
  });

  Color _statusColor(BuildContext context, AttendanceStatus? status) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    switch (status) {
      case AttendanceStatus.present:
        return isDark ? AppColors.presentDark : AppColors.present;
      case AttendanceStatus.absent:
        return isDark ? AppColors.absentDark : AppColors.absent;
      case AttendanceStatus.medical:
        return isDark ? AppColors.medicalDark : AppColors.medical;
      case AttendanceStatus.holiday:
        return isDark ? AppColors.holidayDark : AppColors.holiday;
      case AttendanceStatus.gt:
        return isDark ? AppColors.gtDark : AppColors.gt;
      case AttendanceStatus.exam:
        return isDark ? const Color(0xFFFBBF24) : Colors.amber.shade800;
      case AttendanceStatus.pending:
      case null:
        return isDark ? AppColors.pendingDark : AppColors.pending;
    }
  }

  _ClassTimingState _resolveTimingState() {
    final status = item.status;
    if (status != null && status != AttendanceStatus.pending) {
      return _ClassTimingState.completed;
    }
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final target = DateTime(date.year, date.month, date.day);

    if (target.isAfter(today)) {
      return _ClassTimingState.upcoming;
    }
    if (target.isAtSameMomentAs(today) && item.schedule != null) {
      final startMinutes = _parseMinutes(item.schedule!.startTime);
      final nowMinutes = now.hour * 60 + now.minute;
      if (startMinutes != null && startMinutes > nowMinutes) {
        return _ClassTimingState.upcoming;
      }
    }
    return _ClassTimingState.unmarked;
  }

  int? _parseMinutes(String time) {
    final parts = time.split(':');
    if (parts.length != 2) return null;
    final h = int.tryParse(parts[0]);
    final m = int.tryParse(parts[1]);
    if (h == null || m == null) return null;
    return h * 60 + m;
  }

  String _lectureTypeLabel(LectureType type) {
    switch (type) {
      case LectureType.lecture:
        return 'Lecture';
      case LectureType.lab:
        return 'Lab';
      case LectureType.tutorial:
        return 'Tutorial';
      case LectureType.internship:
        return 'Internship';
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final subjectColor = Color(item.subject.colorValue);
    final timingState = _resolveTimingState();
    final status = item.status;
    final statusColor = _statusColor(context, status);

    final faculty = item.schedule?.facultyOverride?.trim().isNotEmpty == true
        ? item.schedule!.facultyOverride!.trim()
        : (item.subject.facultyName?.trim().isNotEmpty == true
            ? item.subject.facultyName!.trim()
            : null);
    final room = item.schedule?.room?.trim().isNotEmpty == true
        ? item.schedule!.room!.trim()
        : null;

    final badgeLabel = switch (timingState) {
      _ClassTimingState.completed => status == AttendanceStatus.exam
          ? (item.attendance?.examType != null
              ? 'EXAM · ${item.attendance!.examType!.shortName.toUpperCase()}'
              : 'EXAM')
          : status!.displayName.toUpperCase(),
      _ClassTimingState.upcoming => 'UPCOMING',
      _ClassTimingState.unmarked => 'UNMARKED',
    };

    final badgeColor = switch (timingState) {
      _ClassTimingState.completed => statusColor,
      _ClassTimingState.upcoming => colorScheme.primary,
      _ClassTimingState.unmarked =>
        isDark ? AppColors.pendingDark : AppColors.pending,
    };

    final badgeIcon = switch (timingState) {
      _ClassTimingState.completed => status!.icon,
      _ClassTimingState.upcoming => Icons.schedule_rounded,
      _ClassTimingState.unmarked => Icons.radio_button_unchecked_rounded,
    };

    return Container(
      margin: const EdgeInsets.only(bottom: AppSpacing.sm),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: timingState == _ClassTimingState.completed
              ? statusColor.withValues(alpha: isDark ? 0.35 : 0.28)
              : colorScheme.outlineVariant.withValues(alpha: 0.7),
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () => _showUpdateSheet(context, ref),
          borderRadius: BorderRadius.circular(18),
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  width: 5,
                  color: subjectColor,
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.md,
                      AppSpacing.md,
                      AppSpacing.md,
                      AppSpacing.md,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Text(
                                item.subject.name,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  color: colorScheme.onSurface,
                                  height: 1.2,
                                ),
                              ),
                            ),
                            const SizedBox(width: AppSpacing.sm),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                color: badgeColor.withValues(
                                  alpha: isDark ? 0.2 : 0.12,
                                ),
                                borderRadius:
                                    BorderRadius.circular(AppRadius.circular),
                                border: Border.all(
                                  color: badgeColor.withValues(alpha: 0.28),
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(badgeIcon, size: 13, color: badgeColor),
                                  const SizedBox(width: 4),
                                  Text(
                                    badgeLabel,
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      color: badgeColor,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: 0.3,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        Wrap(
                          spacing: AppSpacing.md,
                          runSpacing: AppSpacing.xs,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            if (item.schedule != null)
                              _MetaItem(
                                icon: Icons.access_time_rounded,
                                label:
                                    '${item.schedule!.startTime} – ${item.schedule!.endTime}',
                                tabular: true,
                              )
                            else
                              const _MetaItem(
                                icon: Icons.edit_note_rounded,
                                label: 'Manual Attendance',
                                italic: true,
                              ),
                            if (item.schedule != null)
                              _TypeChip(
                                label: _lectureTypeLabel(item.schedule!.type),
                                color: subjectColor,
                              ),
                            if (room != null)
                              _MetaItem(
                                icon: Icons.location_on_outlined,
                                label: room,
                              ),
                          ],
                        ),
                        if (faculty != null) ...[
                          const SizedBox(height: AppSpacing.xs),
                          _MetaItem(
                            icon: Icons.person_outline_rounded,
                            label: faculty,
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _showUpdateSheet(BuildContext context, WidgetRef ref) {
    final repo = ref.read(attendanceRepositoryProvider);
    final semester = ref.read(semesterStateProvider);
    if (semester == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No active semester selected.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      useRootNavigator: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => _UpdateAttendanceSheet(
        item: item,
        date: date,
        semesterId: semester.id,
        repository: repo,
      ),
    );
  }
}

class _MetaItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool italic;
  final bool tabular;

  const _MetaItem({
    required this.icon,
    required this.label,
    this.italic = false,
    this.tabular = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = theme.colorScheme.onSurfaceVariant;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: color),
        const SizedBox(width: 4),
        Flexible(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall?.copyWith(
              color: color,
              fontStyle: italic ? FontStyle.italic : FontStyle.normal,
              fontFeatures:
                  tabular ? const [FontFeature.tabularFigures()] : null,
            ),
          ),
        ),
      ],
    );
  }
}

class _TypeChip extends StatelessWidget {
  final String label;
  final Color color;

  const _TypeChip({required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(AppRadius.sm),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: color,
              fontWeight: FontWeight.w600,
              fontSize: 11,
            ),
      ),
    );
  }
}

class _UpdateAttendanceSheet extends StatefulWidget {
  final DailyAttendanceItem item;
  final DateTime date;
  final int semesterId;
  final AttendanceRepository repository;

  const _UpdateAttendanceSheet({
    required this.item,
    required this.date,
    required this.semesterId,
    required this.repository,
  });

  @override
  State<_UpdateAttendanceSheet> createState() => _UpdateAttendanceSheetState();
}

class _UpdateAttendanceSheetState extends State<_UpdateAttendanceSheet> {
  static final DateFormat _dateFormat = DateFormat('EEEE, MMM d, yyyy');

  late AttendanceStatus _selectedStatus;
  ExamType? _selectedExamType;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _selectedStatus = widget.item.status ?? AttendanceStatus.pending;
    _selectedExamType = widget.item.attendance?.examType ??
        (_selectedStatus == AttendanceStatus.exam ? ExamType.midSem1 : null);
  }

  bool get _hasChanges {
    final originalStatus = widget.item.status ?? AttendanceStatus.pending;
    final originalExam = widget.item.attendance?.examType;
    if (_selectedStatus != originalStatus) return true;
    if (_selectedStatus == AttendanceStatus.exam &&
        _selectedExamType != originalExam) {
      return true;
    }
    return false;
  }

  Color _colorForStatus(BuildContext context, AttendanceStatus status) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    switch (status) {
      case AttendanceStatus.present:
        return isDark ? AppColors.presentDark : AppColors.present;
      case AttendanceStatus.absent:
        return isDark ? AppColors.absentDark : AppColors.absent;
      case AttendanceStatus.medical:
        return isDark ? AppColors.medicalDark : AppColors.medical;
      case AttendanceStatus.gt:
        return isDark ? AppColors.gtDark : AppColors.gt;
      case AttendanceStatus.holiday:
        return isDark ? AppColors.holidayDark : AppColors.holiday;
      case AttendanceStatus.exam:
        return isDark ? const Color(0xFFFBBF24) : Colors.amber.shade800;
      case AttendanceStatus.pending:
        return isDark ? AppColors.pendingDark : AppColors.pending;
    }
  }

  Future<void> _save() async {
    if (_saving || !_hasChanges) return;
    if (_selectedStatus == AttendanceStatus.exam && _selectedExamType == null) {
      setState(() => _error = 'Please choose an exam type.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final att = (widget.item.attendance == null
          ? Attendance()
          : Attendance.fromMap(widget.item.attendance!.toMap()))
        ..semesterId = widget.semesterId
        ..subjectId = widget.item.subject.id
        ..scheduleId = widget.item.schedule?.id
        ..date = DateTime(widget.date.year, widget.date.month, widget.date.day)
        ..status = _selectedStatus
        ..examType =
            _selectedStatus == AttendanceStatus.exam ? _selectedExamType : null;

      await widget.repository.upsertAttendance(att);
      Haptics.light();
      if (mounted) {
        Navigator.of(context).pop();
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = 'Could not update attendance. Please try again.';
        });
      }
    }
  }

  Future<void> _confirmRemove() async {
    final existing = widget.item.attendance;
    if (existing == null || _saving) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        final c = Theme.of(dialogContext).colorScheme;
        return AlertDialog(
          backgroundColor: c.surfaceContainerHigh,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: const Text('Remove Attendance?'),
          content: Text(
            'This will remove the attendance record for ${widget.item.subject.name} on ${DateFormat.yMMMd().format(widget.date)}.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: c.error,
                foregroundColor: c.onError,
              ),
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Remove'),
            ),
          ],
        );
      },
    );

    if (confirmed != true || !mounted) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.repository.delete(existing.id);
      Haptics.heavy();
      if (mounted) {
        Navigator.of(context).pop();
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = 'Could not remove attendance. Please try again.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final subjectColor = Color(widget.item.subject.colorValue);
    final currentStatus = widget.item.status;
    final currentStatusLabel = currentStatus == null
        ? 'Unmarked'
        : (currentStatus == AttendanceStatus.exam &&
                widget.item.attendance?.examType != null
            ? 'Exam (${widget.item.attendance!.examType!.shortName})'
            : currentStatus.displayName);

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.88,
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
              AppSpacing.md,
              AppSpacing.sm,
              AppSpacing.sm,
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Update Attendance',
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
                AppSpacing.xl,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Context summary card
                  Container(
                    padding: const EdgeInsets.all(AppSpacing.md),
                    decoration: BoxDecoration(
                      color: colorScheme.surfaceContainerLow,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color:
                            colorScheme.outlineVariant.withValues(alpha: 0.7),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              width: 10,
                              height: 10,
                              decoration: BoxDecoration(
                                color: subjectColor,
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: AppSpacing.sm),
                            Expanded(
                              child: Text(
                                widget.item.subject.name,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: AppSpacing.xs),
                        Text(
                          _dateFormat.format(widget.date),
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        Wrap(
                          spacing: AppSpacing.sm,
                          runSpacing: AppSpacing.xs,
                          children: [
                            _MetaItem(
                              icon: widget.item.schedule != null
                                  ? Icons.access_time_rounded
                                  : Icons.edit_note_rounded,
                              label: widget.item.schedule != null
                                  ? '${widget.item.schedule!.startTime} – ${widget.item.schedule!.endTime}'
                                  : 'Manual Entry',
                              tabular: widget.item.schedule != null,
                            ),
                            Text(
                              'Current: $currentStatusLabel',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: _colorForStatus(
                                  context,
                                  currentStatus ?? AttendanceStatus.pending,
                                ),
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: AppSpacing.md),
                    Container(
                      padding: const EdgeInsets.all(AppSpacing.md),
                      decoration: BoxDecoration(
                        color: colorScheme.errorContainer,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.error_outline_rounded,
                            color: colorScheme.onErrorContainer,
                            size: 18,
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          Expanded(
                            child: Text(
                              _error!,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: colorScheme.onErrorContainer,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: AppSpacing.lg),
                  Text(
                    'Select status',
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Wrap(
                    spacing: AppSpacing.sm,
                    runSpacing: AppSpacing.sm,
                    children: AttendanceStatus.values.map((status) {
                      final isSelected = _selectedStatus == status;
                      final statusColor = _colorForStatus(context, status);
                      return _StatusOptionChip(
                        label: status.displayName,
                        icon: status.icon,
                        color: statusColor,
                        selected: isSelected,
                        onTap: _saving
                            ? null
                            : () {
                                setState(() {
                                  _selectedStatus = status;
                                  _error = null;
                                  if (status == AttendanceStatus.exam &&
                                      _selectedExamType == null) {
                                    _selectedExamType = ExamType.midSem1;
                                  }
                                });
                              },
                      );
                    }).toList(),
                  ),
                  if (_selectedStatus == AttendanceStatus.exam) ...[
                    const SizedBox(height: AppSpacing.lg),
                    Text(
                      'Exam type',
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Wrap(
                      spacing: AppSpacing.sm,
                      runSpacing: AppSpacing.sm,
                      children: ExamType.values.map((type) {
                        final selected = _selectedExamType == type;
                        return ChoiceChip(
                          label: Text(type.displayName),
                          selected: selected,
                          onSelected: _saving
                              ? null
                              : (_) => setState(() => _selectedExamType = type),
                        );
                      }).toList(),
                    ),
                  ],
                  const SizedBox(height: AppSpacing.xl),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(48),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    onPressed: (!_saving && _hasChanges) ? _save : null,
                    child: _saving
                        ? const SizedBox.square(
                            dimension: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Text(
                            _hasChanges
                                ? 'Save as ${_selectedStatus.displayName}'
                                : 'No Changes Made',
                          ),
                  ),
                  if (widget.item.attendance != null) ...[
                    const SizedBox(height: AppSpacing.sm),
                    TextButton.icon(
                      style: TextButton.styleFrom(
                        foregroundColor: colorScheme.error,
                        minimumSize: const Size.fromHeight(44),
                      ),
                      onPressed: _saving ? null : _confirmRemove,
                      icon: const Icon(Icons.delete_outline_rounded, size: 18),
                      label: const Text('Remove Attendance'),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _StatusOptionChip extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color color;
  final bool selected;
  final VoidCallback? onTap;

  const _StatusOptionChip({
    required this.label,
    required this.icon,
    required this.color,
    required this.selected,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final foreground = selected
        ? (ThemeData.estimateBrightnessForColor(color) == Brightness.dark
            ? Colors.white
            : Colors.black)
        : theme.colorScheme.onSurface;

    return Material(
      color: selected ? color : color.withValues(alpha: isDark ? 0.14 : 0.08),
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: selected ? color : color.withValues(alpha: 0.35),
              width: selected ? 1.5 : 1,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                selected ? Icons.check_rounded : icon,
                size: 16,
                color: selected ? foreground : color,
              ),
              const SizedBox(width: 6),
              Text(
                label,
                style: theme.textTheme.labelLarge?.copyWith(
                  color: foreground,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';
import '../../../core/constants/app_durations.dart';
import '../../../core/constants/app_radius.dart';
import '../../../core/constants/app_spacing.dart';
import '../../../core/enums/attendance_status.dart';
import '../../../core/extensions/attendance_status_extension.dart';
import '../../../core/utils/haptics.dart';
import '../models/dashboard_state.dart';
import 'attendance_swipe.dart';
import 'edit_attendance_bottom_sheet.dart';

class LectureCard extends StatefulWidget {
  final LectureCardModel model;
  final Future<void> Function(AttendanceStatus status) onMarkAttendance;

  const LectureCard({
    super.key,
    required this.model,
    required this.onMarkAttendance,
  });

  @override
  State<LectureCard> createState() => _LectureCardState();
}

class _LectureCardState extends State<LectureCard> {
  LectureCardModel get model => widget.model;
  bool _saving = false;

  Future<void> onMarkAttendance(AttendanceStatus status) async {
    if (_saving || !mounted) return;
    setState(() => _saving = true);
    try {
      await widget.onMarkAttendance(status);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final brightness = theme.brightness;
    final subject = model.subject;
    final attendance = model.attendance;
    final subjectColor = Color(subject.colorValue);

    final status = attendance?.status ?? AttendanceStatus.pending;
    final isMarked = status != AttendanceStatus.pending;
    final accentColor = isMarked ? status.inkColor(brightness) : subjectColor;
    final reduced = MediaQuery.disableAnimationsOf(context);

    return Semantics(
      label: isMarked
          ? '${subject.name} attendance marked ${status.displayName}. Double tap to edit attendance.'
          : '${subject.name} pending attendance. Double tap to mark.',
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.lg,
          vertical: AppSpacing.sm,
        ),
        child: AttendanceSwipe(
          key: ValueKey('lecture_${model.schedule.id}'),
          radius: AppRadius.card,
          enabled: !isMarked && !_saving,
          onMark: onMarkAttendance,
          child: AnimatedContainer(
            duration: reduced ? Duration.zero : AppDurations.normal,
            curve: Curves.easeOutCubic,
            decoration: BoxDecoration(
              color: theme.cardTheme.color ?? colorScheme.surface,
              borderRadius: BorderRadius.circular(AppRadius.card),
              border: Border.all(
                color: isMarked
                    ? accentColor.withValues(alpha: 0.45)
                    : colorScheme.outlineVariant.withValues(alpha: 0.6),
                width: isMarked ? 1.5 : 1,
              ),
            ),
            clipBehavior: Clip.antiAlias,
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(width: 4, color: accentColor),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.all(AppSpacing.lg),
                      child: AnimatedSwitcher(
                        duration: reduced ? Duration.zero : AppDurations.medium,
                        child: isMarked
                            ? _buildMarkedContent(
                                context,
                                accentColor,
                                status,
                                brightness,
                              )
                            : _buildPendingContent(
                                context,
                                accentColor,
                                brightness,
                              ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPendingContent(
    BuildContext context,
    Color accentColor,
    Brightness brightness,
  ) {
    return Column(
      key: const ValueKey('pending'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildHeader(context, accentColor),
        const SizedBox(height: AppSpacing.lg),
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: AttendanceStatus.values
              .where((s) => s != AttendanceStatus.pending)
              .map((s) => _buildActionButton(context, s, brightness))
              .toList(),
        ),
      ],
    );
  }

  Widget _buildMarkedContent(
    BuildContext context,
    Color accentColor,
    AttendanceStatus status,
    Brightness brightness,
  ) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Column(
      key: const ValueKey('marked'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.sm,
            vertical: AppSpacing.xs,
          ),
          decoration: BoxDecoration(
            color: status.containerColor(brightness),
            borderRadius: BorderRadius.circular(AppRadius.circular),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(status.icon, color: accentColor, size: 14),
              const SizedBox(width: AppSpacing.xs),
              Text(
                status.displayName,
                style: theme.textTheme.labelMedium?.copyWith(
                  color: accentColor,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        _buildHeader(context, accentColor),
        const SizedBox(height: AppSpacing.lg),
        SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            onPressed: () {
              EditAttendanceBottomSheet.show(
                context,
                model: model,
                onStatusSelected: onMarkAttendance,
              );
            },
            icon: const Icon(Icons.edit_rounded, size: 16),
            label: const Text('Edit Attendance'),
            style: OutlinedButton.styleFrom(
              foregroundColor: colorScheme.onSurfaceVariant,
              side: BorderSide(color: colorScheme.outlineVariant),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildHeader(BuildContext context, Color accentColor) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final schedule = model.schedule;
    final subject = model.subject;
    final faculty = schedule.facultyOverride?.trim().isNotEmpty == true
        ? schedule.facultyOverride!.trim()
        : (subject.facultyName?.trim().isNotEmpty == true
              ? subject.facultyName!.trim()
              : null);
    final room = schedule.room?.trim().isNotEmpty == true
        ? schedule.room!.trim()
        : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Text(
                subject.name,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Text(
              '${schedule.startTime} – ${schedule.endTime}',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.xs),
        Wrap(
          spacing: AppSpacing.md,
          runSpacing: AppSpacing.xs,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              schedule.type.name.toUpperCase(),
              style: theme.textTheme.labelSmall?.copyWith(
                color: accentColor,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.4,
              ),
            ),
            if (room != null)
              Text(
                'Room: $room',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
          ],
        ),
        if (faculty != null) ...[
          const SizedBox(height: 2),
          Text(
            faculty,
            style: theme.textTheme.bodySmall?.copyWith(
              color: colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildActionButton(
    BuildContext context,
    AttendanceStatus status,
    Brightness brightness,
  ) {
    final ink = status.inkColor(brightness);
    final tint = status.containerColor(brightness);

    return ChoiceChip(
      avatar: Icon(status.icon, size: 15, color: ink),
      label: Text(status.displayName),
      selected: false,
      showCheckmark: false,
      backgroundColor: tint,
      labelStyle: Theme.of(context).textTheme.labelMedium?.copyWith(
        color: ink,
        fontWeight: FontWeight.w700,
      ),
      side: BorderSide(color: ink.withValues(alpha: 0.3)),
      onSelected: (_) {
        onMarkAttendance(status);
        Haptics.light();
      },
    );
  }
}

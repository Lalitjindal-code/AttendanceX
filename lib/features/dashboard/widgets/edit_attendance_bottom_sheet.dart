import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../core/enums/attendance_status.dart';
import '../../../core/extensions/attendance_status_extension.dart';
import '../models/dashboard_state.dart';

class EditAttendanceBottomSheet extends StatelessWidget {
  final LectureCardModel model;
  final void Function(AttendanceStatus) onStatusSelected;

  const EditAttendanceBottomSheet({
    super.key,
    required this.model,
    required this.onStatusSelected,
  });

  static Future<void> show(
    BuildContext context, {
    required LectureCardModel model,
    required void Function(AttendanceStatus) onStatusSelected,
  }) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (context) => EditAttendanceBottomSheet(
        model: model,
        onStatusSelected: onStatusSelected,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final currentStatus = model.attendance?.status;
    final subject = model.subject;

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Edit Attendance',
              style: Theme.of(
                context,
              ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Text(
              '${subject.name} · ${model.schedule.startTime}',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 24),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: AttendanceStatus.values
                  .where((status) => status != AttendanceStatus.pending)
                  .map(
                    (status) =>
                        _buildStatusButton(context, status, currentStatus),
                  )
                  .toList(),
            ),
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }

  Widget _buildStatusButton(
    BuildContext context,
    AttendanceStatus status,
    AttendanceStatus? currentStatus,
  ) {
    final brightness = Theme.of(context).brightness;
    final isSelected = currentStatus == status;
    final ink = status.inkColor(brightness);
    final tint = status.containerColor(brightness);
    final selectedFg =
        ThemeData.estimateBrightnessForColor(ink) == Brightness.dark
        ? Colors.white
        : Colors.black;

    return ActionChip(
      label: Text(
        status.displayName,
        style: Theme.of(context).textTheme.labelMedium?.copyWith(
          color: isSelected ? selectedFg : ink,
          fontWeight: FontWeight.w700,
        ),
      ),
      avatar: Icon(
        isSelected ? Icons.check_rounded : status.icon,
        size: 16,
        color: isSelected ? selectedFg : ink,
      ),
      backgroundColor: isSelected ? ink : tint,
      side: BorderSide(color: isSelected ? ink : ink.withValues(alpha: 0.35)),
      onPressed: () {
        HapticFeedback.lightImpact();
        onStatusSelected(status);
        Navigator.of(context).pop();
      },
    );
  }
}

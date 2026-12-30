import 'package:flutter/material.dart';
import '../../../core/constants/app_radius.dart';
import '../../../core/enums/attendance_status.dart';
import '../../../core/extensions/attendance_status_extension.dart';
import '../../../database/collections/schedule_collection.dart';
import '../../../database/collections/subject_collection.dart';
import '../../dashboard/widgets/attendance_swipe.dart';

class ScheduleTimelineCard extends StatelessWidget {
  const ScheduleTimelineCard({
    super.key,
    required this.schedule,
    required this.subject,
    required this.onEdit,
    required this.live,
    required this.status,
    this.onMark,
  });

  final Schedule schedule;
  final Subject subject;
  final VoidCallback onEdit;
  final bool live;
  final AttendanceStatus? status;
  final Future<void> Function(AttendanceStatus)? onMark;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final c = t.colorScheme;
    final brightness = t.brightness;
    final faculty = schedule.facultyOverride?.trim().isNotEmpty == true
        ? schedule.facultyOverride!.trim()
        : (subject.facultyName?.trim().isNotEmpty == true
            ? subject.facultyName!.trim()
            : null);
    final type = schedule.type.name;
    final typeLabel = type[0].toUpperCase() + type.substring(1);
    final meta = [
      if (schedule.room?.trim().isNotEmpty == true) schedule.room!.trim(),
      if (faculty != null) faculty,
    ].join('  ·  ');
    final marked = status != null && status != AttendanceStatus.pending;
    final statusInk = marked ? status!.inkColor(brightness) : c.primary;
    final statusTint =
        marked ? status!.containerColor(brightness) : c.primaryContainer;

    final card = Material(
      color: live
          ? Color.alphaBlend(c.primary.withValues(alpha: .08), c.surface)
          : t.cardTheme.color,
      shape: RoundedRectangleBorder(
        side: BorderSide(
          color: live ? c.primary : c.outlineVariant.withValues(alpha: .55),
          width: live ? 1.5 : 1,
        ),
        borderRadius: BorderRadius.circular(AppRadius.card),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onEdit,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 12, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: Color(subject.colorValue),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '${schedule.startTime} – ${schedule.endTime}',
                      style: t.textTheme.labelLarge?.copyWith(
                        color: c.onSurfaceVariant,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                  if (live)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: c.primaryContainer,
                        borderRadius: BorderRadius.circular(AppRadius.circular),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 6,
                            height: 6,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: c.onPrimaryContainer,
                            ),
                          ),
                          const SizedBox(width: 5),
                          Text(
                            'Live',
                            style: t.textTheme.labelSmall?.copyWith(
                              color: c.onPrimaryContainer,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  const SizedBox(width: 8),
                  Icon(
                    Icons.edit_outlined,
                    size: 18,
                    color: c.onSurfaceVariant,
                  ),
                ],
              ),
              const SizedBox(height: 9),
              Text(
                subject.name,
                style: t.textTheme.titleMedium
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: c.surfaceContainerHighest.withValues(alpha: .7),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      typeLabel,
                      style: t.textTheme.labelSmall?.copyWith(
                        color: c.onSurfaceVariant,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  if (meta.isNotEmpty)
                    Text(
                      meta,
                      style: t.textTheme.bodySmall?.copyWith(
                        color: c.onSurfaceVariant,
                      ),
                    ),
                ],
              ),
              if (marked) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: statusTint,
                    borderRadius: BorderRadius.circular(AppRadius.circular),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(status!.icon, size: 14, color: statusInk),
                      const SizedBox(width: 5),
                      Text(
                        status!.displayName,
                        style: t.textTheme.labelMedium?.copyWith(
                          color: statusInk,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
    return onMark == null
        ? card
        : AttendanceSwipe(
            radius: AppRadius.card,
            onMark: onMark!,
            child: card,
          );
  }
}

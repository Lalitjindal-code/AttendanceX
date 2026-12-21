import 'package:flutter/material.dart';
import '../../../core/enums/attendance_status.dart';
import '../../../core/extensions/attendance_status_extension.dart';
import '../../../database/collections/schedule_collection.dart';
import '../../../database/collections/subject_collection.dart';
import '../../dashboard/widgets/attendance_swipe.dart';

class ScheduleTimelineCard extends StatelessWidget {
  const ScheduleTimelineCard(
      {super.key,
      required this.schedule,
      required this.subject,
      required this.onEdit,
      required this.live,
      required this.status,
      this.onMark});
  final Schedule schedule;
  final Subject subject;
  final VoidCallback onEdit;
  final bool live;
  final AttendanceStatus? status;
  final Future<void> Function(AttendanceStatus)? onMark;
  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context), c = t.colorScheme;
    final faculty = schedule.facultyOverride ?? subject.facultyName;
    final type = schedule.type.name;
    final meta = [
      type[0].toUpperCase() + type.substring(1),
      if (schedule.room?.isNotEmpty == true) schedule.room!,
      if (faculty?.isNotEmpty == true) faculty!
    ].join('  ·  ');
    final marked = status != null && status != AttendanceStatus.pending;
    final card = Material(
        color: live
            ? Color.alphaBlend(c.primary.withValues(alpha: .08), c.surface)
            : t.cardTheme.color,
        shape: RoundedRectangleBorder(
            side: BorderSide(
                color:
                    live ? c.primary : c.outlineVariant.withValues(alpha: .55)),
            borderRadius: BorderRadius.circular(20)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
            onTap: onEdit,
            child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 12, 14),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(children: [
                        Container(
                            width: 10,
                            height: 10,
                            decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: Color(subject.colorValue))),
                        const SizedBox(width: 8),
                        Expanded(
                            child: Text(
                                '${schedule.startTime} – ${schedule.endTime}',
                                style: t.textTheme.labelLarge?.copyWith(
                                    color: c.onSurfaceVariant,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures()
                                    ]))),
                        if (live)
                          Text('Live',
                              style: t.textTheme.labelLarge
                                  ?.copyWith(color: c.primary)),
                        const SizedBox(width: 8),
                        Icon(Icons.edit_outlined,
                            size: 18, color: c.onSurfaceVariant)
                      ]),
                      const SizedBox(height: 9),
                      Text(subject.name,
                          style: t.textTheme.titleMedium
                              ?.copyWith(fontWeight: FontWeight.w800)),
                      const SizedBox(height: 5),
                      Text(meta,
                          style: t.textTheme.bodyMedium
                              ?.copyWith(color: c.onSurfaceVariant)),
                      if (marked)
                        Padding(
                            padding: const EdgeInsets.only(top: 9),
                            child: Text(status!.displayName,
                                style: t.textTheme.labelLarge
                                    ?.copyWith(color: c.primary)))
                    ]))));
    return onMark == null
        ? card
        : AttendanceSwipe(onMark: onMark!, child: card);
  }
}

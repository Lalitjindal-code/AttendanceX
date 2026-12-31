import 'package:flutter/material.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_durations.dart';
import '../../../core/constants/app_radius.dart';
import '../../../core/enums/attendance_status.dart';
import '../../../database/collections/subject_collection.dart';
import 'package:attendify/core/models/attendance_summary.dart';
import '../../../core/utils/percent_format.dart';

class SubjectCard extends StatelessWidget {
  const SubjectCard({
    super.key,
    required this.subject,
    required this.summary,
    this.onOpen,
  });

  final Subject subject;
  final SubjectAttendanceSummary summary;
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final c = t.colorScheme;
    final color = Color(subject.colorValue);
    final has = summary.effectiveTotal > 0;
    final percent = summary.attendancePercentage;
    final safe = percent >= subject.goalPercentage;
    final ink = !has
        ? c.onSurfaceVariant
        : safe
        ? AppColors.statusInk(AttendanceStatus.present, t.brightness)
        : AppColors.statusInk(AttendanceStatus.absent, t.brightness);
    final detail = [
      if (subject.facultyName?.trim().isNotEmpty == true)
        subject.facultyName!.trim(),
      '${subject.credits} credits',
      if (!subject.isIncludedInOverall) 'Excluded from overall',
    ].join('  ·  ');
    final goal = subject.goalPercentage.toStringAsFixed(
      subject.goalPercentage % 1 == 0 ? 0 : 1,
    );

    return Material(
      color: t.cardTheme.color,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.card),
        side: BorderSide(color: c.outlineVariant.withValues(alpha: .55)),
      ),
      child: InkWell(
        onTap: onOpen,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: color,
                      borderRadius: BorderRadius.circular(AppRadius.md),
                    ),
                    child: Text(
                      subject.name
                          .trim()
                          .characters
                          .take(1)
                          .toString()
                          .toUpperCase(),
                      style: TextStyle(
                        color: color.computeLuminance() < .18
                            ? Colors.white
                            : Colors.black,
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          subject.name,
                          style: t.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                          maxLines: onOpen == null ? null : 2,
                          overflow: onOpen == null
                              ? null
                              : TextOverflow.ellipsis,
                        ),
                        Text(
                          detail,
                          style: t.textTheme.bodySmall?.copyWith(
                            color: c.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (onOpen != null)
                    Icon(
                      Icons.chevron_right_rounded,
                      color: c.onSurfaceVariant,
                    ),
                ],
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 10,
                runSpacing: 2,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    has
                        ? '${formatPercentForGoal(percent, subject.goalPercentage)}%'
                        : 'No records',
                    style: t.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                      fontSize: has ? 24 : 16,
                      color: ink,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  if (has)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.statusContainer(
                          safe
                              ? AttendanceStatus.present
                              : AttendanceStatus.absent,
                          t.brightness,
                        ),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        safe ? 'On target' : 'Below goal',
                        style: t.textTheme.labelSmall?.copyWith(
                          color: ink,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              SizedBox(
                height: 14,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    TweenAnimationBuilder<double>(
                      duration: MediaQuery.disableAnimationsOf(context)
                          ? Duration.zero
                          : AppDurations.slow,
                      curve: Curves.easeOutCubic,
                      tween: Tween(begin: 0, end: percent / 100),
                      builder: (_, v, child) => LinearProgressIndicator(
                        value: v,
                        color: c.primary,
                        minHeight: 7,
                        backgroundColor: c.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(AppRadius.sm),
                      ),
                    ),
                    Align(
                      alignment: Alignment(
                        subject.goalPercentage.clamp(0, 100) / 50 - 1,
                        0,
                      ),
                      child: Container(
                        width: 3,
                        decoration: BoxDecoration(
                          color: c.onSurface,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '${summary.effectivePresent} / ${summary.effectiveTotal} attended',
                      style: t.textTheme.bodySmall?.copyWith(
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                  Flexible(
                    fit: FlexFit.tight,
                    child: Text(
                      'Goal $goal%',
                      textAlign: TextAlign.end,
                      style: t.textTheme.labelMedium?.copyWith(
                        color: c.onSurfaceVariant,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

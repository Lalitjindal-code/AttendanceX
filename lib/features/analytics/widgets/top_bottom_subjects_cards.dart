import 'package:flutter/material.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_spacing.dart';
import '../../../core/enums/attendance_status.dart';
import '../models/subject_statistics.dart';

class TopBottomSubjectsCards extends StatelessWidget {
  final List<SubjectStatistics> subjectStats;

  const TopBottomSubjectsCards({super.key, required this.subjectStats});

  @override
  Widget build(BuildContext context) {
    if (subjectStats.length < 2) return const SizedBox();

    final brightness = Theme.of(context).brightness;
    final sortedStats = List<SubjectStatistics>.from(subjectStats)
      ..sort(
        (a, b) => b.summary.attendancePercentage.compareTo(
          a.summary.attendancePercentage,
        ),
      );

    final topSubject = sortedStats.first;
    final bottomSubject = sortedStats.last;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
      child: Row(
        children: [
          Expanded(
            child: _buildHighlightCard(
              context: context,
              title: 'Best Performer',
              stat: topSubject,
              icon: Icons.trending_up_rounded,
              color: AppColors.statusInk(AttendanceStatus.present, brightness),
              tint: AppColors.statusContainer(
                AttendanceStatus.present,
                brightness,
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: _buildHighlightCard(
              context: context,
              title: 'Needs Attention',
              stat: bottomSubject,
              icon: Icons.warning_amber_rounded,
              color: AppColors.statusInk(AttendanceStatus.medical, brightness),
              tint: AppColors.statusContainer(
                AttendanceStatus.medical,
                brightness,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHighlightCard({
    required BuildContext context,
    required String title,
    required SubjectStatistics stat,
    required IconData icon,
    required Color color,
    required Color tint,
  }) {
    final theme = Theme.of(context);
    final pct = stat.summary.attendancePercentage;

    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: tint,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 18, color: color),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  title,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: color,
                    fontWeight: FontWeight.w700,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Text(
            stat.subject.name,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.bold,
              color: theme.colorScheme.onSurface,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            '${pct.toStringAsFixed(1)}%',
            style: theme.textTheme.titleSmall?.copyWith(
              color: color,
              fontWeight: FontWeight.w700,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_radius.dart';
import '../../../database/collections/attendance_collection.dart';
import '../../../database/collections/semester_collection.dart';
import '../../../database/collections/subject_collection.dart';
import '../../../engines/leave_projection.dart';
import '../../schedule/providers/schedule_providers.dart';

class LeavePlanner extends ConsumerWidget {
  final Semester semester;
  final List<Subject> subjects;
  final List<Attendance> records;
  final int present;
  final int total;
  final double goal;
  final DateTimeRange? range;
  final ValueChanged<DateTimeRange?> onPick;
  const LeavePlanner(
      {super.key,
      required this.semester,
      required this.subjects,
      required this.records,
      required this.present,
      required this.total,
      required this.goal,
      required this.range,
      required this.onPick});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final today = calendarDay(DateTime.now());
    final start = calendarDay(semester.startDate);
    final first = start.isAfter(today) ? start : nextDay(today);
    final last = semester.endDate == null
        ? DateTime(first.year + 1, first.month, first.day - 1)
        : calendarDay(semester.endDate!);
    if (last.isBefore(first)) {
      return const Text('No future dates remain in this semester.');
    }
    if (subjects.isEmpty) {
      return const Text(
          'Select a subject or include one in overall attendance.');
    }
    final selected = range != null &&
            !range!.start.isBefore(first) &&
            !range!.end.isAfter(last)
        ? range
        : null;
    final fmt = DateFormat('d MMM yyyy');
    final schedules = ref.watch(allSchedulesProvider);
    return schedules.when(
        loading: () => const LinearProgressIndicator(),
        error: (_, __) => const Text('Could not load your timetable.'),
        data: (slots) {
          final names = {for (final s in subjects) s.id: s.name};
          final result = projectLeave(
              today: today,
              semester: semester,
              subjectIds: names.keys.toSet(),
              schedules: slots,
              records: records,
              present: present,
              total: total,
              goal: goal,
              leaveStart: selected?.start,
              leaveEnd: selected?.end);
          final needed = result.classesNeeded;
          final safe = needed == 0 && result.total > 0;
          final isDark = theme.brightness == Brightness.dark;
          final accent = safe
              ? (isDark ? AppColors.presentDark : AppColors.present)
              : (isDark ? AppColors.absentDark : AppColors.absent);
          final date = result.recovery;
          final percent = result.total == 0
              ? '—'
              : '${(100 * result.present / result.total).toStringAsFixed(2)}%';
          final goalLabel = NumberFormat('0.##').format(goal);
          final recoveryText = safe
              ? 'At or above your $goalLabel% goal'
              : needed < 0
                  ? 'A 100% goal cannot be reached after an absence.'
                  : date != null
                      ? 'Estimated goal date · ${fmt.format(date)}'
                      : result.available == 0
                          ? 'No upcoming classes found. Check your weekly timetable.'
                          : 'Goal not reached by ${fmt.format(last)}.';
          return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                OutlinedButton.icon(
                    icon: const Icon(Icons.date_range_outlined),
                    label: Text(selected == null
                        ? 'Choose leave dates'
                        : selected.start == selected.end
                            ? fmt.format(selected.start)
                            : '${fmt.format(selected.start)} – ${fmt.format(selected.end)}'),
                    onPressed: () async {
                      final value = await showDateRangePicker(
                          context: context,
                          firstDate: first,
                          lastDate: last,
                          initialDateRange: selected,
                          helpText: 'Select leave dates',
                          saveText: 'Preview');
                      if (value != null && context.mounted) onPick(value);
                    }),
                if (selected != null)
                  Align(
                      alignment: Alignment.centerRight,
                      child: TextButton(
                          onPressed: () => onPick(null),
                          child: const Text('Clear dates'))),
                const SizedBox(height: 12),
                Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                        color: theme.cardTheme.color ?? colors.surface,
                        borderRadius: BorderRadius.circular(AppRadius.card),
                        border: Border.all(
                            color:
                                colors.outlineVariant.withValues(alpha: .55))),
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                              selected == null
                                  ? 'Current attendance'
                                  : 'After your leave',
                              style: theme.textTheme.titleMedium),
                          const SizedBox(height: 8),
                          Text(percent,
                              style: theme.textTheme.headlineLarge?.copyWith(
                                  color: result.total == 0
                                      ? colors.onSurface
                                      : accent,
                                  fontWeight: FontWeight.bold)),
                          Text(
                              '${result.present}/${result.total} classes  ·  Goal $goalLabel%'),
                          if (selected != null) ...[
                            const Divider(height: 28),
                            Text(
                                result.missed == 0
                                    ? 'No scheduled classes missed'
                                    : 'Classes missed · ${result.missed}',
                                style: theme.textTheme.titleSmall),
                            for (final entry in result.missedBySubject.entries)
                              Padding(
                                  padding: const EdgeInsets.only(top: 6),
                                  child: Text(
                                      '${names[entry.key]}  ·  ${entry.value}')),
                          ],
                          const Divider(height: 28),
                          Text(recoveryText,
                              style: theme.textTheme.titleSmall
                                  ?.copyWith(fontWeight: FontWeight.bold)),
                          if (needed > 0)
                            Text('Minimum consecutive classes needed: $needed'),
                        ])),
                const SizedBox(height: 14),
                Text(
                    'Preview only. From tomorrow, all scheduled classes outside your leave count as attended. Saved marks take priority. Forecast ends ${fmt.format(last)}.',
                    style: theme.textTheme.bodySmall
                        ?.copyWith(color: colors.onSurfaceVariant)),
              ]);
        });
  }
}

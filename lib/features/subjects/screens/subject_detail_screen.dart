import '../widgets/attendance_history.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:collection/collection.dart';
import '../../../engines/attendance_engine.dart';
import '../../../navigation/app_routes.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_radius.dart';
import '../../../core/enums/attendance_status.dart';
import '../../../core/enums/day_of_week.dart';
import '../../schedule/providers/schedule_providers.dart';
import '../../schedule/screens/schedule_form_screen.dart';
import '../widgets/subject_card.dart';
import '../providers/subject_providers.dart';
import 'subject_form_screen.dart';

class SubjectDetailScreen extends ConsumerWidget {
  const SubjectDetailScreen({super.key, required this.subjectId});
  final int subjectId;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final subjects = ref.watch(subjectsProvider);
    final summary = ref.watch(subjectSummaryProvider(subjectId));
    final schedule = ref.watch(allSchedulesProvider);
    final s = subjects.valueOrNull?.firstWhereOrNull((e) => e.id == subjectId);
    final stats = summary.valueOrNull;
    final t = Theme.of(context);
    final slots = (schedule.valueOrNull ?? [])
        .where((e) => e.subjectId == subjectId)
        .toList()
      ..sort((a, b) => a.dayOfWeek == b.dayOfWeek
          ? a.startTime.compareTo(b.startTime)
          : a.dayOfWeek.compareTo(b.dayOfWeek));
    return Scaffold(
        appBar: AppBar(title: const Text('Subject details'), actions: [
          if (s != null)
            IconButton(
                tooltip: 'Edit subject',
                icon: const Icon(Icons.edit_outlined),
                onPressed: () => showSubjectFormSheet(context, subjectId: s.id))
        ]),
        body: subjects.hasError || summary.hasError
            ? Center(
                child: TextButton(
                    onPressed: () {
                      ref.invalidate(subjectsProvider);
                      ref.invalidate(subjectSummaryProvider(subjectId));
                    },
                    child: const Text('Retry loading subject')))
            : !subjects.hasValue || stats == null
                ? const Center(child: CircularProgressIndicator())
                : s == null
                    ? Center(
                        child: TextButton(
                            onPressed: () => context.go(AppRoutes.subjects),
                            child: const Text('Back to subjects')))
                    : ListView(padding: const EdgeInsets.all(16), children: [
                        SubjectCard(subject: s, summary: stats),
                        const SizedBox(height: 14),
                        Builder(builder: (context) {
                          final c = t.colorScheme;
                          final has = stats.effectiveTotal > 0;
                          final safe =
                              stats.attendancePercentage >= s.goalPercentage;
                          final status = !has
                              ? AttendanceStatus.pending
                              : safe
                                  ? AttendanceStatus.present
                                  : AttendanceStatus.absent;
                          final ink = AppColors.statusInk(status, t.brightness);
                          final bg =
                              AppColors.statusContainer(status, t.brightness);
                          final message =
                              AttendanceEngine.calculateSmartSuggestion(
                                      effectivePresent: stats.effectivePresent,
                                      effectiveTotal: stats.effectiveTotal,
                                      goalPercentage: s.goalPercentage)
                                  .message;
                          return Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: bg,
                              borderRadius:
                                  BorderRadius.circular(AppRadius.button),
                              border:
                                  Border.all(color: ink.withValues(alpha: .22)),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  has && safe
                                      ? Icons.check_circle_outline_rounded
                                      : Icons.lightbulb_outline_rounded,
                                  size: 20,
                                  color: ink,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    message,
                                    style: t.textTheme.bodyMedium?.copyWith(
                                      color: c.onSurface,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          );
                        }),
                        const SizedBox(height: 14),
                        Wrap(spacing: 8, runSpacing: 8, children: [
                          for (final entry in [
                            (
                              'Present',
                              stats.totalPresentRecords,
                              AttendanceStatus.present
                            ),
                            (
                              'Absent',
                              stats.totalAbsentRecords,
                              AttendanceStatus.absent
                            ),
                            (
                              'Medical',
                              stats.totalMedicalRecords,
                              AttendanceStatus.medical
                            ),
                            ('GT', stats.totalGTRecords, AttendanceStatus.gt),
                            (
                              'Holiday',
                              stats.totalHolidayRecords,
                              AttendanceStatus.holiday
                            ),
                            (
                              'Exam',
                              stats.totalExamRecords,
                              AttendanceStatus.exam
                            ),
                          ])
                            if (entry.$2 > 0)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 10, vertical: 6),
                                decoration: BoxDecoration(
                                  color: AppColors.statusContainer(
                                      entry.$3, t.brightness),
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: Text(
                                  '${entry.$1}  ${entry.$2}',
                                  style: t.textTheme.labelMedium?.copyWith(
                                    color: AppColors.statusInk(
                                        entry.$3, t.brightness),
                                    fontWeight: FontWeight.w700,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures()
                                    ],
                                  ),
                                ),
                              )
                        ]),
                        const SizedBox(height: 16),
                        Material(
                          color: t.cardTheme.color,
                          clipBehavior: Clip.antiAlias,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(AppRadius.card),
                            side: BorderSide(
                              color: t.colorScheme.outlineVariant
                                  .withValues(alpha: .55),
                            ),
                          ),
                          child: ListTile(
                              leading: Icon(Icons.history_rounded,
                                  color: t.colorScheme.primary),
                              title: Text('Attendance history',
                                  style: t.textTheme.titleSmall
                                      ?.copyWith(fontWeight: FontWeight.w700)),
                              subtitle: const Text(
                                  'Review changes by date and status'),
                              trailing: const Icon(Icons.chevron_right),
                              onTap: () => Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                      builder: (_) => AttendanceHistoryView(
                                          subjectId: subjectId,
                                          semesterId: s.semesterId,
                                          subjectName: s.name)))),
                        ),
                        const SizedBox(height: 20),
                        Text('Weekly classes',
                            style: t.textTheme.titleMedium
                                ?.copyWith(fontWeight: FontWeight.w800)),
                        const SizedBox(height: 10),
                        if (schedule.hasError)
                          TextButton(
                              onPressed: () =>
                                  ref.invalidate(allSchedulesProvider),
                              child: const Text('Retry timetable'))
                        else if (!schedule.hasValue)
                          const LinearProgressIndicator()
                        else if (slots.isEmpty)
                          Material(
                            color: t.cardTheme.color,
                            clipBehavior: Clip.antiAlias,
                            shape: RoundedRectangleBorder(
                              borderRadius:
                                  BorderRadius.circular(AppRadius.card),
                              side: BorderSide(
                                color: t.colorScheme.outlineVariant
                                    .withValues(alpha: .55),
                              ),
                            ),
                            child: ListTile(
                              leading: const Icon(Icons.event_busy_outlined),
                              title: const Text('No weekly classes yet'),
                              trailing: TextButton(
                                onPressed: () => context.go(AppRoutes.schedule),
                                child: const Text('Open schedule'),
                              ),
                            ),
                          )
                        else
                          Material(
                            color: t.cardTheme.color,
                            clipBehavior: Clip.antiAlias,
                            shape: RoundedRectangleBorder(
                              borderRadius:
                                  BorderRadius.circular(AppRadius.card),
                              side: BorderSide(
                                color: t.colorScheme.outlineVariant
                                    .withValues(alpha: .55),
                              ),
                            ),
                            child: Column(
                              children: [
                                for (int i = 0; i < slots.length; i++) ...[
                                  if (i > 0)
                                    Divider(
                                      height: 1,
                                      indent: 54,
                                      endIndent: 14,
                                      color: t.colorScheme.outlineVariant
                                          .withValues(alpha: .5),
                                    ),
                                  ListTile(
                                      leading: Icon(Icons.schedule,
                                          color: t.colorScheme.primary),
                                      title: Text(
                                          DayOfWeek.fromInt(slots[i].dayOfWeek)
                                              .label,
                                          style: t.textTheme.titleSmall
                                              ?.copyWith(
                                                  fontWeight: FontWeight.w700)),
                                      subtitle: Text([
                                        '${slots[i].startTime} – ${slots[i].endTime}',
                                        if (slots[i].room != null)
                                          slots[i].room!
                                      ].join('  ·  ')),
                                      trailing: const Icon(Icons.chevron_right),
                                      onTap: () => showScheduleFormSheet(
                                          context,
                                          scheduleId: slots[i].id,
                                          dayOfWeek: slots[i].dayOfWeek)),
                                ],
                              ],
                            ),
                          ),
                        if ([s.facultyEmail, s.facultyPhone, s.notes]
                            .any((v) => v?.isNotEmpty == true)) ...[
                          const SizedBox(height: 20),
                          Text('Faculty & notes',
                              style: t.textTheme.titleMedium
                                  ?.copyWith(fontWeight: FontWeight.w800)),
                          const SizedBox(height: 10),
                          Material(
                            color: t.cardTheme.color,
                            clipBehavior: Clip.antiAlias,
                            shape: RoundedRectangleBorder(
                              borderRadius:
                                  BorderRadius.circular(AppRadius.card),
                              side: BorderSide(
                                color: t.colorScheme.outlineVariant
                                    .withValues(alpha: .55),
                              ),
                            ),
                            child: Column(
                              children: [
                                for (final (index, info) in [
                                  (Icons.mail_outline, s.facultyEmail),
                                  (Icons.phone_outlined, s.facultyPhone),
                                  (Icons.notes, s.notes)
                                ]
                                    .where((e) => e.$2?.isNotEmpty == true)
                                    .indexed) ...[
                                  if (index > 0)
                                    Divider(
                                      height: 1,
                                      indent: 54,
                                      endIndent: 14,
                                      color: t.colorScheme.outlineVariant
                                          .withValues(alpha: .5),
                                    ),
                                  ListTile(
                                      leading: Icon(info.$1,
                                          color: t.colorScheme.primary),
                                      title: SelectableText(info.$2!)),
                                ],
                              ],
                            ),
                          ),
                        ],
                      ]));
  }
}

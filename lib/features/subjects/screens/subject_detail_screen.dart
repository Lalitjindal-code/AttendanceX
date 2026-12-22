import '../widgets/attendance_history.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:collection/collection.dart';
import '../../../engines/attendance_engine.dart';
import '../../../navigation/app_routes.dart';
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
                        Padding(
                            padding: const EdgeInsets.symmetric(vertical: 18),
                            child: Text(
                                AttendanceEngine.calculateSmartSuggestion(
                                        effectivePresent:
                                            stats.effectivePresent,
                                        effectiveTotal: stats.effectiveTotal,
                                        goalPercentage: s.goalPercentage)
                                    .message,
                                style: t.textTheme.bodyLarge)),
                        Wrap(spacing: 8, runSpacing: 4, children: [
                          for (final entry in {
                            'Present': stats.totalPresentRecords,
                            'Absent': stats.totalAbsentRecords,
                            'Medical': stats.totalMedicalRecords,
                            'GT': stats.totalGTRecords,
                            'Holiday': stats.totalHolidayRecords,
                            'Exam': stats.totalExamRecords
                          }.entries)
                            if (entry.value > 0)
                              Chip(label: Text('${entry.key}  ${entry.value}'))
                        ]),
                        const SizedBox(height: 16),
                        Card(
                            child: ListTile(
                                leading: const Icon(Icons.history_rounded),
                                title: const Text('Attendance history'),
                                subtitle: const Text(
                                    'Review changes by date and status'),
                                trailing: const Icon(Icons.chevron_right),
                                onTap: () => Navigator.of(context).push(
                                    MaterialPageRoute<void>(
                                        builder: (_) => AttendanceHistoryView(
                                            subjectId: subjectId,
                                            semesterId: s.semesterId,
                                            subjectName: s.name))))),
                        const SizedBox(height: 16),
                        Text('Weekly classes', style: t.textTheme.titleLarge),
                        if (schedule.hasError)
                          TextButton(
                              onPressed: () =>
                                  ref.invalidate(allSchedulesProvider),
                              child: const Text('Retry timetable'))
                        else if (!schedule.hasValue)
                          const LinearProgressIndicator()
                        else if (slots.isEmpty)
                          TextButton(
                              onPressed: () => context.go(AppRoutes.schedule),
                              child: const Text('Open schedule'))
                        else
                          for (final slot in slots)
                            ListTile(
                                contentPadding: EdgeInsets.zero,
                                leading: const Icon(Icons.schedule),
                                title: Text(
                                    DayOfWeek.fromInt(slot.dayOfWeek).label),
                                subtitle: Text([
                                  '${slot.startTime} – ${slot.endTime}',
                                  if (slot.room != null) slot.room!
                                ].join('  ·  ')),
                                trailing: const Icon(Icons.chevron_right),
                                onTap: () => showScheduleFormSheet(context,
                                    scheduleId: slot.id,
                                    dayOfWeek: slot.dayOfWeek)),
                        const Divider(height: 32),
                        for (final info in [
                          (Icons.mail_outline, s.facultyEmail),
                          (Icons.phone_outlined, s.facultyPhone),
                          (Icons.notes, s.notes)
                        ])
                          if (info.$2?.isNotEmpty == true)
                            ListTile(
                                contentPadding: EdgeInsets.zero,
                                leading: Icon(info.$1),
                                title: SelectableText(info.$2!))
                      ]));
  }
}

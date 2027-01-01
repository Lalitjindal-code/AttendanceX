import 'package:go_router/go_router.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/utils/file_name.dart';
import '../../../core/constants/app_radius.dart';
import '../../../navigation/app_routes.dart';
import 'package:attendify/core/models/app_settings.dart';
import '../../settings/providers/settings_provider.dart';
import '../widgets/attendance_patterns.dart';
import '../widgets/attendance_overview.dart';
import '../widgets/attendance_trend_chart.dart';
import '../../../database/collections/semester_collection.dart';
import '../models/analytics_trend.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:printing/printing.dart';
import '../models/analytics_state.dart';
import '../providers/analytics_provider.dart';
import '../services/pdf_report_service.dart';
import '../widgets/attendance_activity_heatmap.dart';
import '../widgets/bunk_heatmap_chart.dart';
import '../../../core/widgets/banner_ad_widget.dart';
import '../../settings/providers/semester_provider.dart';
import 'package:showcaseview/showcaseview.dart';
import '../../tutorials/providers/tutorial_provider.dart';

class AnalyticsScreen extends ConsumerStatefulWidget {
  const AnalyticsScreen({super.key});

  @override
  ConsumerState<AnalyticsScreen> createState() => _AnalyticsScreenState();
}

class _AnalyticsScreenState extends ConsumerState<AnalyticsScreen> {
  bool _isExporting = false;
  final GlobalKey _exportPdfKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final hasShown = ref.read(analyticsTutorialNotifierProvider);
      if (!hasShown) {
        startTutorial([_exportPdfKey], () {
          ref.read(analyticsTutorialNotifierProvider.notifier).markShown();
        });
      }
    });
  }

  Future<void> _exportPdf(AnalyticsState state, bool isDetailed) async {
    if (_isExporting) return;
    setState(() => _isExporting = true);
    try {
      final semester = ref.read(semesterStateProvider);
      final semesterName = semester?.name ?? 'Current Semester';
      final pdfBytes = await PdfReportService.generateReport(
        state: state,
        goal: ref.read(settingsProvider).defaultGoalPercentage,
        semesterName: semesterName,
        isDetailed: isDetailed,
      );
      final suffix = isDetailed ? 'detailed' : 'brief';
      if (!mounted || ref.read(semesterStateProvider)?.id != semester?.id) {
        return;
      }
      await Printing.sharePdf(
        bytes: pdfBytes,
        filename:
            'attendify_report_${sanitizeFileNamePart(semesterName)}_$suffix.pdf',
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('PDF export failed. Please try again.')),
        );
      }
    } finally {
      if (mounted) setState(() => _isExporting = false);
    }
  }

  void _showReportTypeSheet(AnalyticsState state) {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) {
        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 8,
                  ),
                  child: Text(
                    'Select Report Type',
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                const Divider(),
                ListTile(
                  leading: const Icon(Icons.description_outlined),
                  title: const Text('Brief Report'),
                  subtitle: const Text(
                    'Overview and subject summary (Current)',
                  ),
                  onTap: () {
                    Navigator.pop(context);
                    _exportPdf(state, false);
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.list_alt_outlined),
                  title: const Text('Detailed Report'),
                  subtitle: const Text(
                    'Includes date-by-date attendance for each subject',
                  ),
                  onTap: () {
                    Navigator.pop(context);
                    _exportPdf(state, true);
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(analyticsNotifierProvider);
    final goal = ref.watch(
      settingsProvider.select((s) => s.defaultGoalPercentage),
    );
    final semester = ref.watch(semesterStateProvider);
    final data = state.valueOrNull;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Analytics'),
        actions: [
          Showcase(
            key: _exportPdfKey,
            description:
                'View weekly attendance trends and subject bars, or export a PDF report here.',
            child: IconButton(
              tooltip: 'Export PDF report',
              icon: _isExporting
                  ? const SizedBox.square(
                      dimension: 20,
                      child: CircularProgressIndicator(),
                    )
                  : const Icon(Icons.picture_as_pdf_outlined),
              onPressed:
                  _isExporting ||
                      data == null ||
                      data.subjectStats.isEmpty ||
                      state.isLoading ||
                      state.hasError
                  ? null
                  : () => _showReportTypeSheet(data),
            ),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: state.when(
        skipLoadingOnReload: false,
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, __) => Center(
          child: TextButton(
            onPressed: () => ref.invalidate(analyticsNotifierProvider),
            child: const Text('Retry loading analytics'),
          ),
        ),
        data: (value) {
          if (value.subjectStats.isEmpty || value.overallSummary == null) {
            return Center(
              child: FilledButton(
                onPressed: () {
                  if (semester == null) {
                    context.push(AppRoutes.settings);
                  } else {
                    context.go(AppRoutes.subjects);
                  }
                },
                child: Text(
                  semester == null ? 'Set up semester' : 'Add a subject',
                ),
              ),
            );
          }
          return AnalyticsReport(
            key: ValueKey(semester?.id),
            data: value,
            goal: goal,
            settings: ref.watch(settingsProvider),
            semester: semester,
            onSimulate: () => context.push(AppRoutes.bunkSimulator),
          );
        },
      ),
    );
  }
}

class AnalyticsReport extends StatelessWidget {
  const AnalyticsReport({
    super.key,
    required this.data,
    required this.goal,
    this.settings = const AppSettings(),
    this.semester,
    required this.onSimulate,
    this.banner = true,
  });
  final AnalyticsState data;
  final double goal;
  final AppSettings settings;
  final Semester? semester;
  final VoidCallback onSimulate;
  final bool banner;
  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context), c = t.colorScheme;
    final counts = data.overallSummary!;
    final planner = data.plannerMetrics;
    final ranked =
        data.subjectStats.where((s) => s.summary.effectiveTotal > 0).toList()
          ..sort(
            (a, b) => b.summary.attendancePercentage.compareTo(
              a.summary.attendancePercentage,
            ),
          );
    Widget heading(String label) => Padding(
      padding: const EdgeInsets.fromLTRB(2, 20, 2, 12),
      child: Text(
        label,
        style: t.textTheme.titleLarge?.copyWith(
          fontSize: 19,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 36),
      children: [
        AttendanceOverview(
          present: counts.effectivePresent,
          total: counts.effectiveTotal,
          goal: goal,
        ),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(
            minimumSize: const Size.fromHeight(48),
            side: BorderSide(color: c.outlineVariant.withValues(alpha: .6)),
          ),
          onPressed: onSimulate,
          icon: const Icon(Icons.tune_rounded, size: 18),
          label: const Text(
            'Try a bunk scenario',
            style: TextStyle(fontWeight: FontWeight.w700),
          ),
        ),
        heading('Attendance trends'),
        if (semester != null) ...[
          AttendanceTrendCard(
            weeklyPoints: computeWeeklyTrendPoints(
              attendances: data.allAttendances,
              settings: settings,
              semester: semester!,
            ),
            subjectStats: data.subjectStats,
            referencePercent: 75.0,
          ),
          const SizedBox(height: 12),
        ],
        AttendancePatterns(data: data, goal: goal),
        heading('Subjects'),
        if (ranked.length > 1 &&
            ranked.first.summary.attendancePercentage !=
                ranked.last.summary.attendancePercentage)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final (label, item, isBest) in [
                  ('Highest', ranked.first, true),
                  ('Lowest', ranked.last, false),
                ])
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: (isBest
                          ? (t.brightness == Brightness.dark
                                ? AppColors.presentContainerDark
                                : AppColors.presentContainer)
                          : (t.brightness == Brightness.dark
                                ? AppColors.absentContainerDark
                                : AppColors.absentContainer)),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      '$label · ${item.subject.name}',
                      style: t.textTheme.labelMedium?.copyWith(
                        color: isBest
                            ? (t.brightness == Brightness.dark
                                  ? AppColors.presentDark
                                  : AppColors.present)
                            : (t.brightness == Brightness.dark
                                  ? AppColors.absentDark
                                  : AppColors.absent),
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        for (final s in data.subjectStats)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Material(
              color: t.cardTheme.color,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppRadius.card),
                side: BorderSide(
                  color: c.outlineVariant.withValues(alpha: .55),
                ),
              ),
              clipBehavior: Clip.antiAlias,
              child: ExpansionTile(
                key: PageStorageKey(s.subject.id),
                shape: const Border(),
                collapsedShape: const Border(),
                childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 18),
                expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
                title: Row(
                  children: [
                    CircleAvatar(
                      radius: 5,
                      backgroundColor: Color(s.subject.colorValue),
                    ),
                    const SizedBox(width: 9),
                    Expanded(
                      child: Text(
                        s.subject.name,
                        style: t.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ),
                subtitle: Text(
                  '${s.summary.effectiveTotal == 0 ? 'No records' : '${s.summary.attendancePercentage.toStringAsFixed(1)}%'}  ·  Goal ${goalLabel(s.subject.goalPercentage)}${s.subject.isIncludedInOverall ? '' : '  ·  Excluded from overall'}',
                  style: t.textTheme.bodySmall,
                ),
                children: [
                  LinearProgressIndicator(
                    value: s.forecast.currentPercentage,
                    color: s.forecast.classesNeededToReachGoal != 0
                        ? c.error
                        : c.primary,
                    minHeight: 6,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    '${s.summary.effectivePresent}/${s.summary.effectiveTotal} attended  ·  ${s.summary.totalAbsentRecords} missed',
                  ),
                  Text(
                    'Lecture ${s.lectureSummary.effectivePresent}/${s.lectureSummary.effectiveTotal}  ·  Lab ${s.labSummary.effectivePresent}/${s.labSummary.effectiveTotal}',
                  ),
                  if (s.trend != AnalyticsTrend.insufficientData)
                    Text('Compared with last month · ${s.trend.name}'),
                  const SizedBox(height: 8),
                  Text(
                    projectionAdvice(
                      s.summary.effectivePresent,
                      s.summary.effectiveTotal,
                      s.subject.goalPercentage,
                    ),
                    style: t.textTheme.labelLarge,
                  ),
                ],
              ),
            ),
          ),
        heading('Activity heatmap'),
        AttendanceActivityHeatmap(
          attendances: data.allAttendances,
          settings: settings,
        ),
        heading('Absence calendar'),
        BunkHeatmapChart(heatmapData: data.bunkHeatmap),
        if (planner != null && planner.totalTasks > 0) ...[
          heading('Planner progress'),
          Text(
            '${planner.completedTasks}/${planner.totalTasks} done  ·  ${planner.overdueTasks} overdue  ·  ${planner.upcomingTasks} upcoming',
          ),
          const SizedBox(height: 10),
          LinearProgressIndicator(
            value: planner.completionRate,
            minHeight: 7,
            borderRadius: BorderRadius.circular(6),
          ),
        ],
        if (banner) const BannerAdWidget(),
      ],
    );
  }
}

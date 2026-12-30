import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:attendify/core/theme/app_theme.dart';
import 'package:attendify/core/enums/attendance_status.dart';
import 'package:attendify/database/collections/attendance_collection.dart';
import 'package:attendify/database/collections/semester_collection.dart';
import 'package:attendify/database/collections/subject_collection.dart';
import 'package:attendify/engines/attendance_engine.dart';
import 'package:attendify/engines/leave_projection.dart';
import 'package:attendify/features/settings/models/app_settings.dart';
import 'package:attendify/features/analytics/engines/analytics_engine.dart';
import 'package:attendify/features/analytics/models/analytics_state.dart';
import 'package:attendify/features/analytics/models/analytics_trend.dart';
import 'package:attendify/features/analytics/models/subject_statistics.dart';
import 'package:attendify/features/analytics/screens/analytics_screen.dart';
import 'package:attendify/features/analytics/services/pdf_report_service.dart';
import 'package:attendify/features/analytics/widgets/bunk_heatmap_chart.dart';
import 'package:attendify/features/analytics/widgets/attendance_overview.dart';
import 'package:attendify/features/simulator/screens/bunk_simulator_screen.dart';

void main() {
  const settings = AppSettings();
  final semester = Semester()
    ..id = 1
    ..name = 'Semester 4'
    ..startDate = DateTime(2026, 7);
  final subjects = [
    Subject()
      ..id = 1
      ..name = 'Computer Networks',
    Subject()
      ..id = 2
      ..name = 'Discrete Mathematics'
      ..colorValue = 0xff7952cd,
  ];
  final records = [
    for (int m = 0; m < 6; m++)
      for (int j = 1; j <= 10; j++)
        Attendance()
          ..semesterId = 1
          ..subjectId = j % 2 + 1
          ..date = DateTime.utc(2026, 7 + m, j)
          ..status = j <= [7, 9, 8, 7, 10, 9][m]
              ? AttendanceStatus.present
              : AttendanceStatus.absent,
  ];
  final stats = subjects.map((s) {
    final summary = AttendanceEngine.calculateSubjectSummary(
      s.id,
      records,
      settings,
      semester,
    );
    return SubjectStatistics(
      subject: s,
      summary: summary,
      lectureSummary: summary,
      labSummary: AttendanceEngine.calculateSubjectSummary(
        s.id,
        [],
        settings,
        semester,
      ),
      forecast: AnalyticsEngine.calculateForecast(summary, .75),
      trend: AnalyticsTrend.improving,
    );
  }).toList();
  final state = AnalyticsState(
    isLoading: false,
    subjectStats: stats,
    allAttendances: records,
    overallSummary: AttendanceEngine.calculateOverallSummary(
      records,
      settings,
      semester,
    ),
    monthlyTrends: AnalyticsEngine.calculateMonthlyTrends(
      records,
      settings,
      semester,
    ),
    dayOfWeekTrends: AnalyticsEngine.calculateDayOfWeekTrends(
      records,
      settings,
      semester,
    ),
    bunkHeatmap: AnalyticsEngine.calculateBunkHeatmap(records),
  );
  test('GT excluded, medical counts, exact goals and impossible recovery', () {
    expect(
      projectClasses(
        present: 2,
        total: 3,
        attend: 0,
        miss: 0,
        medical: 1,
        gt: 4,
      ),
      (present: 3, total: 4),
    );
    expect(projectionAdvice(3, 4, 75), contains('On target'));
    expect(projectionAdvice(3, 4, 100), contains('no longer possible'));
    expect(projectionAdvice(0, 0, 75), contains('No counted'));
  });
  testWidgets(
    'Sunday ends the correct week and month navigation changes totals',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: BunkHeatmapChart(
              today: DateTime(2026, 5, 31),
              heatmapData: {DateTime(2026, 5, 31): 2},
            ),
          ),
        ),
      );
      await tester.tap(find.text('31'));
      await tester.pumpAndSettle();
      expect(find.textContaining('31 May  ·  2 missed'), findsOneWidget);
      await tester.tap(find.byTooltip('Next month'));
      await tester.pumpAndSettle();
      expect(find.textContaining('This month  ·  0 missed'), findsOneWidget);
    },
  );
  testWidgets('Export brief and detailed reports with bundled fonts', (
    tester,
  ) async {
    for (final detailed in [false, true]) {
      final bytes = await tester.runAsync(
        () => PdfReportService.generateReport(
          state: state,
          semesterName: semester.name,
          goal: 85,
          isDetailed: detailed,
        ),
      );
      expect(String.fromCharCodes(bytes!.take(4)), '%PDF');
      if (detailed && const bool.fromEnvironment('EXPORT_ANALYTICS')) {
        await tester.runAsync(
          () => File('build/analytics-example.pdf').writeAsBytes(bytes),
        );
      }
    }
  });
  testWidgets('Responsive charts, scenarios, reset and reduced motion', (
    tester,
  ) async {
    const export = bool.fromEnvironment('EXPORT_ANALYTICS');
    if (export) {
      for (final font in ['PlusJakartaSans', 'Inter', 'MaterialIcons']) {
        final loader = FontLoader(font)
          ..addFont(
            rootBundle.load(
              font == 'MaterialIcons'
                  ? 'fonts/MaterialIcons-Regular.otf'
                  : 'assets/fonts/$font.ttf',
            ),
          );
        await tester.runAsync(loader.load);
      }
    }
    addTearDown(() => tester.binding.setSurfaceSize(null));
    for (final small in [false, true]) {
      await tester.binding.setSurfaceSize(
        Size(small ? 320 : 390, small ? 1550 : 920),
      );
      for (final sim in [false, true]) {
        final key = GlobalKey();
        final title = sim ? 'Bunk simulator' : 'Analytics';
        await tester.pumpWidget(
          MaterialApp(
            theme: sim ? AppTheme.amoled : AppTheme.light,
            home: Builder(
              builder: (context) => MediaQuery(
                data: MediaQuery.of(context).copyWith(
                  disableAnimations: small,
                  textScaler: TextScaler.linear(small ? 1.5 : 1),
                ),
                child: RepaintBoundary(
                  key: key,
                  child: Scaffold(
                    appBar: AppBar(
                      leading: const BackButton(),
                      title: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(title),
                      ),
                      actions: [
                        IconButton(
                          onPressed: () {},
                          icon: Icon(
                            sim
                                ? Icons.restart_alt_rounded
                                : Icons.picture_as_pdf_outlined,
                          ),
                        ),
                      ],
                    ),
                    body: sim
                        ? SimulatorPanel(
                            semester: semester,
                            subjects: subjects,
                            settings: settings,
                            records: records,
                            banner: false,
                          )
                        : AnalyticsReport(
                            data: state,
                            goal: 75,
                            onSimulate: () {},
                            banner: false,
                          ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        if (sim) {
          await tester.tap(find.text('Miss 3'));
          await tester.pumpAndSettle();
          expect(find.text('50 of 63 attended'), findsOneWidget);
        }
        expect(tester.takeException(), isNull);
        if (export && !small) {
          final boundary =
              key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
          await tester.runAsync(() async {
            final image = await boundary.toImage(pixelRatio: 1.25);
            final bytes = await image.toByteData(
              format: ui.ImageByteFormat.png,
            );
            await File(
              'build/$title.png',
            ).writeAsBytes(bytes!.buffer.asUint8List());
            image.dispose();
          });
        }
        if (sim) {
          final increaseMedical = find.byTooltip('Increase Medical');
          await tester.ensureVisible(increaseMedical);
          await tester.pumpAndSettle();
          await tester.tap(increaseMedical);
          await tester.pumpAndSettle();
          expect(find.text('51 of 64 attended'), findsOneWidget);
          final clearChip = find.text('Clear');
          await tester.ensureVisible(clearChip);
          await tester.pumpAndSettle();
          await tester.tap(clearChip);
          await tester.pumpAndSettle();
          expect(find.text('50 of 60 attended'), findsOneWidget);
        } else {
          await tester.tap(find.text('Weekday'));
          await tester.pumpAndSettle();
          expect(find.text('Mon'), findsOneWidget);
          await tester.tap(find.text('Mon'));
          await tester.pumpAndSettle();
          expect(find.textContaining('Monday  ·'), findsOneWidget);
        }
        expect(tester.takeException(), isNull);
      }
    }
  });
}

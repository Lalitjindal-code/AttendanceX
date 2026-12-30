import 'package:flutter_test/flutter_test.dart';
import 'package:attendify/core/enums/attendance_status.dart';
import 'package:attendify/database/collections/attendance_collection.dart';
import 'package:attendify/database/collections/subject_collection.dart';
import 'package:attendify/features/analytics/models/analytics_state.dart';
import 'package:attendify/features/analytics/models/analytics_trend.dart';
import 'package:attendify/features/analytics/models/attendance_forecast.dart';
import 'package:attendify/features/analytics/models/subject_statistics.dart';
import 'package:attendify/features/analytics/services/pdf_report_service.dart';
import 'package:attendify/features/analytics/widgets/attendance_activity_heatmap.dart';
import 'package:attendify/features/dashboard/models/attendance_summary.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'AttendanceActivityHeatmap.buildDailyStats aggregates real records by day',
    () {
      final records = [
        Attendance()
          ..subjectId = 1
          ..date = DateTime.utc(2026, 12, 10)
          ..status = AttendanceStatus.present,
        Attendance()
          ..subjectId = 2
          ..date = DateTime.utc(2026, 12, 10)
          ..status = AttendanceStatus.medical,
        Attendance()
          ..subjectId = 3
          ..date = DateTime.utc(2026, 12, 10)
          ..status = AttendanceStatus.absent,
        Attendance()
          ..subjectId = 1
          ..date = DateTime.utc(2026, 12, 11)
          ..status = AttendanceStatus.holiday,
      ];

      final stats = AttendanceActivityHeatmap.buildDailyStats(records);
      final dec10 = stats[DateTime(2026, 12, 10)]!;
      expect(dec10.present, 2);
      expect(dec10.absent, 1);
      expect(dec10.effectiveTotal, 3);

      final dec11 = stats[DateTime(2026, 12, 11)]!;
      expect(dec11.effectiveTotal, 0);
      expect(dec11.other, 1);
    },
  );

  test('trendDisplayPercent converts stored fractions to 0-100 scale', () {
    expect(PdfReportService.trendDisplayPercent(0.8), 80.0);
    expect(PdfReportService.trendDisplayPercent(0), 0.0);
    expect(PdfReportService.trendDisplayPercent(1), 100.0);
    expect(PdfReportService.trendDisplayPercent(1.5), 100.0);
  });

  test(
    'PdfReportService.generateReport builds brief and detailed PDFs',
    () async {
      final subject = Subject()
        ..id = 1
        ..name = 'Operating Systems'
        ..goalPercentage = 75.0;

      final state = AnalyticsState(
        isLoading: false,
        overallSummary: const OverallAttendanceSummary(
          effectivePresent: 16,
          effectiveTotal: 20,
          totalPresentRecords: 16,
          totalAbsentRecords: 4,
          totalHolidayRecords: 1,
          totalMedicalRecords: 0,
          totalGTRecords: 0,
          totalPendingRecords: 0,
        ),
        overallForecast: const AttendanceForecast(
          currentPercentage: 0.80,
          projectedPercentageIfAttendNext: 0.81,
          projectedPercentageIfBunkNext: 0.76,
          safeBunksRemaining: 1,
          classesNeededToReachGoal: 0,
        ),
        subjectStats: [
          SubjectStatistics(
            subject: subject,
            summary: const SubjectAttendanceSummary(
              subjectId: 1,
              effectivePresent: 16,
              effectiveTotal: 20,
              totalPresentRecords: 16,
              totalAbsentRecords: 4,
              totalHolidayRecords: 1,
              totalMedicalRecords: 0,
              totalGTRecords: 0,
              totalPendingRecords: 0,
            ),
            lectureSummary: const SubjectAttendanceSummary(
              subjectId: 1,
              effectivePresent: 12,
              effectiveTotal: 16,
              totalPresentRecords: 12,
              totalAbsentRecords: 4,
              totalHolidayRecords: 0,
              totalMedicalRecords: 0,
              totalGTRecords: 0,
              totalPendingRecords: 0,
            ),
            labSummary: const SubjectAttendanceSummary(
              subjectId: 1,
              effectivePresent: 4,
              effectiveTotal: 4,
              totalPresentRecords: 4,
              totalAbsentRecords: 0,
              totalHolidayRecords: 0,
              totalMedicalRecords: 0,
              totalGTRecords: 0,
              totalPendingRecords: 0,
            ),
            forecast: const AttendanceForecast(
              currentPercentage: 0.80,
              projectedPercentageIfAttendNext: 0.81,
              projectedPercentageIfBunkNext: 0.76,
              safeBunksRemaining: 1,
              classesNeededToReachGoal: 0,
            ),
            trend: AnalyticsTrend.improving,
          ),
        ],
        allAttendances: [
          Attendance()
            ..subjectId = 1
            ..date = DateTime.utc(2026, 12, 10)
            ..status = AttendanceStatus.present,
        ],
      );

      final brief = await PdfReportService.generateReport(
        state: state,
        semesterName: '3rd Semester',
        goal: 75.0,
        isDetailed: false,
      );
      expect(brief.length, greaterThan(1000));

      final detailed = await PdfReportService.generateReport(
        state: state,
        semesterName: '3rd Semester',
        goal: 75.0,
        isDetailed: true,
      );
      expect(detailed.length, greaterThan(brief.length));
    },
  );
}

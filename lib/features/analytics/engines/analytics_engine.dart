import '../../dashboard/models/smart_suggestion.dart';
import 'package:attendify/features/dashboard/models/attendance_summary.dart';
import 'package:attendify/features/settings/models/app_settings.dart';
import 'package:attendify/database/collections/attendance_collection.dart';
import 'package:attendify/engines/attendance_engine.dart';
import 'package:attendify/core/enums/attendance_status.dart';

import '../models/analytics_trend.dart';
import '../models/monthly_trend.dart';
import '../models/attendance_forecast.dart';
import '../../../database/collections/semester_collection.dart';
import '../models/day_of_week_trend.dart';

class AnalyticsEngine {
  /// Calculates attendance trends grouped by Day of the Week.
  static List<DayOfWeekTrend> calculateDayOfWeekTrends(
    List<Attendance> attendances,
    AppSettings settings,
    Semester semester,
  ) {
    final Map<int, List<Attendance>> grouped = {
      for (var i = 1; i <= 7; i++) i: [],
    };

    for (var a in attendances) {
      grouped[a.date.weekday]?.add(a);
    }

    final trends = <DayOfWeekTrend>[];
    for (var i = 1; i <= 7; i++) {
      final list = grouped[i]!;
      final summary = AttendanceEngine.calculateOverallSummary(
        list,
        settings,
        semester,
      );

      trends.add(
        DayOfWeekTrend(
          weekday: i,
          presentCount: summary.effectivePresent,
          totalCount: summary.effectiveTotal,
          percentage: summary.effectiveTotal > 0
              ? summary.effectivePresent / summary.effectiveTotal
              : 0.0,
        ),
      );
    }
    return trends;
  }

  /// Generates a map of missed class counts for each day.
  static Map<DateTime, int> calculateBunkHeatmap(List<Attendance> attendances) {
    final Map<DateTime, int> missedPerDay = {};

    for (var a in attendances) {
      if (a.status == AttendanceStatus.absent) {
        final dateKey = DateTime(a.date.year, a.date.month, a.date.day);
        missedPerDay[dateKey] = (missedPerDay[dateKey] ?? 0) + 1;
      }
    }

    return missedPerDay;
  }

  /// Calculates monthly trends for the given list of attendances.
  ///
  /// Reuses [AttendanceEngine] to ensure calculation rules remain consistent.
  static List<MonthlyTrend> calculateMonthlyTrends(
    List<Attendance> attendances,
    AppSettings settings,
    Semester semester,
  ) {
    if (attendances.isEmpty) return [];

    // Group by year and month
    final Map<String, List<Attendance>> grouped = {};
    for (var a in attendances) {
      final date = a.date; // assuming UTC DateTime
      final key = '${date.year}-${date.month.toString().padLeft(2, '0')}';
      grouped.putIfAbsent(key, () => []).add(a);
    }

    final List<MonthlyTrend> trends = [];

    for (var entry in grouped.entries) {
      final parts = entry.key.split('-');
      final year = int.parse(parts[0]);
      final month = int.parse(parts[1]);

      final summary = AttendanceEngine.calculateOverallSummary(
        entry.value,
        settings,
        semester,
      );

      trends.add(
        MonthlyTrend(
          year: year,
          month: month,
          presentCount: summary.effectivePresent,
          totalCount: summary.effectiveTotal,
          percentage: summary.attendancePercentage / 100.0,
        ),
      );
    }

    // Sort chronologically
    trends.sort((a, b) {
      final cmpYear = a.year.compareTo(b.year);
      if (cmpYear != 0) return cmpYear;
      return a.month.compareTo(b.month);
    });

    return trends;
  }

  /// Calculates the trend by comparing current and previous periods.
  static AnalyticsTrend calculateTrend(
    SubjectAttendanceSummary currentPeriod,
    SubjectAttendanceSummary previousPeriod,
  ) {
    if (previousPeriod.effectiveTotal == 0 ||
        currentPeriod.effectiveTotal == 0) {
      return AnalyticsTrend.insufficientData;
    }

    final diff =
        currentPeriod.attendancePercentage -
        previousPeriod.attendancePercentage;

    // Use a small epsilon to avoid floating point precision issues
    if (diff > 0.001) return AnalyticsTrend.improving;
    if (diff < -0.001) return AnalyticsTrend.declining;
    return AnalyticsTrend.stable;
  }

  /// Calculates the forecast for attendance based on the current summary and goal.
  static AttendanceForecast calculateForecast(
    SubjectAttendanceSummary summary,
    double goalPercentage, // as a decimal, e.g. 0.75
  ) {
    final int present = summary.effectivePresent;
    final int total = summary.effectiveTotal;

    final currentPercentage = summary.attendancePercentage / 100.0;

    double ifAttend = 0.0;
    double ifBunk = 0.0;

    if (total + 1 > 0) {
      ifAttend = (present + 1) / (total + 1);
      ifBunk = present / (total + 1);
    } else {
      ifAttend = 1.0;
      ifBunk = 0.0;
    }

    final advice = AttendanceEngine.calculateSmartSuggestion(
      effectivePresent: present,
      effectiveTotal: total,
      goalPercentage: goalPercentage * 100,
    );
    final safeBunks = goalPercentage <= 0
        ? 999
        : advice.type == SmartSuggestionType.safeBunk
        ? advice.classes
        : 0;
    final classesNeeded = advice.type == SmartSuggestionType.attendMore
        ? advice.classes
        : 0;

    return AttendanceForecast(
      currentPercentage: currentPercentage,
      projectedPercentageIfAttendNext: ifAttend,
      projectedPercentageIfBunkNext: ifBunk,
      classesNeededToReachGoal: classesNeeded,
      safeBunksRemaining: safeBunks,
    );
  }
}

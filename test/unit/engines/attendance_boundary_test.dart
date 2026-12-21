import 'package:attendify/features/analytics/engines/analytics_engine.dart';
import 'package:attendify/features/dashboard/models/attendance_summary.dart';
import 'package:attendify/engines/attendance_engine.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final goal in [70, 75, 80, 85, 90]) {
    test('Minimum classes or safe absences at $goal%', () {
      var mismatches = 0;
      String? first;
      for (var total = 1; total <= 100; total++) {
        for (var present = 0; present <= total; present++) {
          final actual = AttendanceEngine.calculateSmartSuggestion(
            effectivePresent: present,
            effectiveTotal: total,
            goalPercentage: goal.toDouble(),
          ).classes;
          final deficit = goal * total - 100 * present;
          final expected = deficit > 0
              ? (deficit + 99 - goal) ~/ (100 - goal)
              : (100 * present) ~/ goal - total;
          final forecast = AnalyticsEngine.calculateForecast(
              SubjectAttendanceSummary(
                subjectId: 1,
                effectivePresent: present,
                effectiveTotal: total,
                totalPresentRecords: present,
                totalAbsentRecords: total - present,
                totalHolidayRecords: 0,
                totalMedicalRecords: 0,
                totalGTRecords: 0,
                totalPendingRecords: 0,
              ),
              goal / 100);
          if (actual != expected ||
              forecast.safeBunksRemaining != (deficit <= 0 ? expected : 0) ||
              forecast.classesNeededToReachGoal !=
                  (deficit > 0 ? expected : 0)) {
            mismatches++;
            first ??= '$present/$total expected $expected, got $actual';
          }
        }
      }
      expect(mismatches, 0, reason: first);
    });
  }
}

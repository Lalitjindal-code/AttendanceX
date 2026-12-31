import 'package:attendify/core/enums/task_status.dart';
import 'package:attendify/core/enums/task_type.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:attendify/database/database_providers.dart';
import 'package:attendify/features/subjects/providers/subject_providers.dart';
import 'package:attendify/features/attendance/providers/attendance_providers.dart';
import 'package:attendify/database/collections/subject_collection.dart';
import 'package:attendify/database/collections/attendance_collection.dart';
import 'package:attendify/database/collections/schedule_collection.dart';
import 'package:attendify/database/collections/attendance_history_collection.dart';
import 'package:attendify/database/collections/academic_task_collection.dart';
import 'package:attendify/database/collections/profile_collection.dart';
import 'package:attendify/database/collections/semester_collection.dart';
import 'package:attendify/core/enums/attendance_status.dart';
import 'package:attendify/features/analytics/providers/analytics_provider.dart';
import 'package:attendify/features/analytics/models/analytics_trend.dart';
import 'package:isar_community/isar.dart';
import '../../helpers/isar_test_core.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:attendify/services/preferences_service.dart';

void main() {
  late Isar isar;
  late ProviderContainer container;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await initializeTestIsar();
    SharedPreferences.setMockInitialValues({});
    await PreferencesService.instance.initialize();
  });

  setUp(() async {
    isar = await Isar.open(
      [
        ProfileSchema,
        SemesterSchema,
        SubjectSchema,
        ScheduleSchema,
        AttendanceSchema,
        AttendanceHistorySchema,
        AcademicTaskSchema,
      ],
      directory: await testIsarDirectory(),
      name: 'analytics_test_db_${DateTime.now().microsecondsSinceEpoch}',
    );

    final semester = Semester()
      ..id = 1
      ..profileId = 1
      ..name = 'Semester 1'
      ..startDate = DateTime(2023, 1, 1)
      ..endDate = DateTime(2030, 1, 1);
    await isar.writeTxn(() async {
      await isar.semesters.put(semester);
    });

    container = ProviderContainer(
      overrides: [isarProvider.overrideWithValue(isar)],
    );
  });

  tearDown(() async {
    await isar.writeTxn(() async {
      await isar.clear();
    });
    await isar.close(deleteFromDisk: true);
    container.dispose();
  });

  test('counts all upcoming tasks once and ignores cancelled tasks', () async {
    await container
        .read(subjectRepositoryProvider)
        .create(
          Subject()
            ..semesterId = 1
            ..name = 'Physics'
            ..goalPercentage = 75,
        );
    final now = DateTime.now();
    await isar.writeTxn(() async {
      await isar.academicTasks.putAll([
        for (int i = 0; i < 9; i++)
          AcademicTask()
            ..semesterId = 1
            ..title = 'Task $i'
            ..type = TaskType.values.first
            ..dueDate = now.add(Duration(days: i == 0 ? -2 : i))
            ..status = i == 8
                ? TaskStatus.cancelled
                : i == 7
                ? TaskStatus.completed
                : TaskStatus.pending,
      ]);
    });
    final metrics = (await container.read(
      analyticsNotifierProvider.future,
    )).plannerMetrics!;
    expect(metrics.totalTasks, 8);
    expect(metrics.upcomingTasks, 6);
    expect(metrics.overdueTasks, 1);
    expect(metrics.completedTasks, 1);
  });

  test('AnalyticsNotifier handles empty subjects gracefully', () async {
    final state = await container.read(analyticsNotifierProvider.future);
    expect(state.isLoading, false);
    expect(state.subjectStats, isEmpty);
    expect(state.monthlyTrends, isEmpty);
  });

  test('AnalyticsNotifier calculates stats when subjects exist', () async {
    final subjectRepo = container.read(subjectRepositoryProvider);
    final attendanceRepo = container.read(attendanceRepositoryProvider);

    final sub1 = Subject()
      ..semesterId = 1
      ..name = 'Physics'
      ..goalPercentage = 75.0;
    await subjectRepo.create(sub1);

    final now = DateTime.now();
    final a1 = Attendance()
      ..semesterId = 1
      ..subjectId = sub1.id
      ..scheduleId = 1
      ..date = DateTime.utc(now.year, now.month, now.day)
      ..status = AttendanceStatus.present;

    await attendanceRepo.upsertAttendance(a1);

    // Give stream time to emit
    await Future.delayed(const Duration(milliseconds: 100));

    final state = await container.read(analyticsNotifierProvider.future);

    expect(state.isLoading, false);
    expect(state.subjectStats.length, 1);
    expect(state.subjectStats[0].subject.name, 'Physics');

    // Total should be 1, present 1, 100%
    expect(state.subjectStats[0].summary.effectivePresent, 1);
    expect(state.subjectStats[0].summary.effectiveTotal, 1);

    // Forecast should show 100% current
    expect(state.subjectStats[0].forecast.currentPercentage, 1.0);

    // Trend should be insufficientData because previous month has 0 total
    expect(state.subjectStats[0].trend, AnalyticsTrend.insufficientData);

    // Monthly trend should have 1 entry
    expect(state.monthlyTrends.length, 1);
    expect(state.monthlyTrends[0].presentCount, 1);
    expect(state.monthlyTrends[0].totalCount, 1);
    expect(state.monthlyTrends[0].percentage, 1.0);

    // Overall forecast
    expect(state.overallForecast, isNotNull);
    expect(state.overallForecast!.currentPercentage, 1.0);
  });

  test(
    'overall forecast uses profile goal and excludes opt-out subjects',
    () async {
      final subjects = container.read(subjectRepositoryProvider);
      final attendance = container.read(attendanceRepositoryProvider);
      final counted = Subject()
        ..semesterId = 1
        ..name = 'Physics'
        ..goalPercentage = 90;
      final excluded = Subject()
        ..semesterId = 1
        ..name = 'Elective'
        ..goalPercentage = 90
        ..isIncludedInOverall = false;
      await subjects.create(counted);
      await subjects.create(excluded);
      for (final item in [counted, excluded]) {
        await attendance.upsertAttendance(
          Attendance()
            ..semesterId = 1
            ..subjectId = item.id
            ..scheduleId = item.id
            ..date = DateTime.utc(2026, 1, 5)
            ..status = item == counted
                ? AttendanceStatus.absent
                : AttendanceStatus.present,
        );
      }
      final state = await container.read(analyticsNotifierProvider.future);
      expect(state.overallSummary!.effectiveTotal, 1);
      expect(state.overallSummary!.effectivePresent, 0);
      expect(state.overallForecast!.classesNeededToReachGoal, 3);
      expect(
        state.subjectStats
            .firstWhere((s) => s.subject.id == counted.id)
            .forecast
            .classesNeededToReachGoal,
        9,
      );
    },
  );
}

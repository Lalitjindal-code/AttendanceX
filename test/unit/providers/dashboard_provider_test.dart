import 'dart:async';
import 'package:attendify/core/enums/task_type.dart';
import 'package:attendify/core/enums/attendance_status.dart';
import 'package:attendify/features/dashboard/models/dashboard_state.dart';
import 'package:attendify/core/enums/day_of_week.dart';
import 'package:attendify/core/enums/lecture_type.dart';
import 'package:attendify/database/collections/attendance_collection.dart';
import 'package:attendify/database/collections/attendance_history_collection.dart';
import 'package:attendify/database/collections/schedule_collection.dart';
import 'package:attendify/database/collections/subject_collection.dart';
import 'package:attendify/database/collections/academic_task_collection.dart';
import 'package:attendify/database/collections/profile_collection.dart';
import 'package:attendify/database/collections/semester_collection.dart';
import 'package:attendify/database/database_providers.dart';
import 'package:attendify/features/dashboard/providers/dashboard_provider.dart';
import 'package:attendify/features/schedule/providers/schedule_providers.dart';
import 'package:attendify/features/subjects/providers/subject_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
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
      name: 'dashboard_test_db_${DateTime.now().microsecondsSinceEpoch}',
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

  test('DashboardProvider correctly maps and sorts todays lectures', () async {
    final subjectRepo = container.read(subjectRepositoryProvider);
    final scheduleRepo = container.read(scheduleRepositoryProvider);

    final sub1 = Subject()
      ..semesterId = 1
      ..name = 'Math';
    final sub2 = Subject()
      ..semesterId = 1
      ..name = 'Physics';
    await subjectRepo.create(sub1);
    await subjectRepo.create(sub2);

    final day = DayOfWeek.fromInt(DateTime.now().weekday);

    final s1 = Schedule()
      ..semesterId = 1
      ..subjectId = sub1.id
      ..dayOfWeek = day.value
      ..startTime = '10:00'
      ..endTime = '11:00'
      ..type = LectureType.lecture;

    final s2 = Schedule()
      ..semesterId = 1
      ..subjectId = sub2.id
      ..dayOfWeek = day.value
      ..startTime =
          '09:00' // should be sorted first
      ..endTime = '10:00'
      ..type = LectureType.lab;

    await scheduleRepo.create(s1);
    await scheduleRepo.create(s2);

    // Read the future to await the first value.
    final state = await container.read(dashboardNotifierProvider.future);

    expect(state.pendingLectures.length, 2);
    // Should be sorted by time (09:00 comes before 10:00)
    expect(state.pendingLectures[0].subject.name, 'Physics');
    expect(state.pendingLectures[1].subject.name, 'Math');
  });
  test(
    'Planner edits reuse attendance and attendance edits refresh totals',
    () async {
      final sub = Subject()
        ..name = 'Networks'
        ..semesterId = 1;
      await container.read(subjectRepositoryProvider).create(sub);
      final taskUpdate = Completer<DashboardState>();
      final attendanceUpdate = Completer<DashboardState>();
      final listener = container.listen(dashboardNotifierProvider, (_, value) {
        final data = value.valueOrNull;
        if (data == null) return;
        if (data.upcomingTasks.isNotEmpty && !taskUpdate.isCompleted) {
          taskUpdate.complete(data);
        }
        if (data.quickStats.attendedToday == 1 &&
            !attendanceUpdate.isCompleted) {
          attendanceUpdate.complete(data);
        }
      });
      try {
        final initial = await container.read(dashboardNotifierProvider.future);
        await isar.writeTxn(() async {
          await isar.academicTasks.put(
            AcademicTask()
              ..title = 'Report'
              ..semesterId = 1
              ..subjectId = sub.id
              ..type = TaskType.assignment
              ..dueDate = DateTime.now().add(const Duration(days: 1)),
          );
        });
        final edited = await taskUpdate.future.timeout(
          const Duration(seconds: 5),
        );
        expect(edited.overallSummary, same(initial.overallSummary));
        expect(edited.quickStats, same(initial.quickStats));
        expect(
          edited.subjectsById[edited.upcomingTasks.single.subjectId]?.name,
          'Networks',
        );
        await isar.writeTxn(() async {
          await isar.attendances.put(
            Attendance()
              ..semesterId = 1
              ..subjectId = sub.id
              ..date = DateTime.now()
              ..status = AttendanceStatus.present,
          );
        });
        final marked = await attendanceUpdate.future.timeout(
          const Duration(seconds: 5),
        );
        expect(marked.overallSummary!.effectivePresent, 1);
        expect(marked.upcomingTasks, same(edited.upcomingTasks));
      } finally {
        listener.close();
      }
    },
  );
  test(
    'Excluded classes keep their marks without changing the overall total',
    () async {
      final subject = Subject()
        ..name = 'Workshop'
        ..semesterId = 1
        ..isIncludedInOverall = false;
      final now = DateTime.now();
      await isar.writeTxn(() async {
        final id = await isar.subjects.put(subject);
        final slot = await isar.schedules.put(
          Schedule()
            ..semesterId = 1
            ..subjectId = id
            ..dayOfWeek = now.weekday
            ..type = LectureType.lab
            ..startTime = '11:00'
            ..endTime = '12:00',
        );
        await isar.attendances.put(
          Attendance()
            ..semesterId = 1
            ..subjectId = id
            ..scheduleId = slot
            ..status = AttendanceStatus.present
            ..date = now,
        );
      });
      final state = await container.read(dashboardNotifierProvider.future);
      expect(state.markedLectures.single.summary.effectivePresent, 1);
      expect(state.overallSummary!.effectiveTotal, 0);
      expect(state.quickStats.totalToday, 0);
    },
  );
}

import '../helpers/calendar_settings_preview.dart';
import 'package:showcaseview/showcaseview.dart';
import 'dart:collection';
import 'package:attendify/core/enums/attendance_status.dart';
import 'package:attendify/core/enums/lecture_type.dart';
import 'package:attendify/database/collections/attendance_collection.dart';
import 'package:attendify/database/collections/schedule_collection.dart';
import 'package:attendify/database/collections/subject_collection.dart';
import 'package:attendify/features/calendar/models/calendar_state.dart';
import 'package:attendify/features/calendar/models/daily_attendance_details.dart';
import 'package:attendify/features/calendar/models/daily_attendance_item.dart';
import 'package:attendify/features/calendar/providers/calendar_provider.dart';
import 'package:attendify/features/calendar/screens/calendar_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:golden_toolkit/golden_toolkit.dart';
import 'package:attendify/database/repositories/attendance_repository.dart';
import 'package:attendify/features/attendance/providers/attendance_providers.dart';
import 'package:attendify/features/settings/providers/semester_provider.dart';
import 'package:attendify/database/collections/semester_collection.dart';
import 'package:attendify/services/preferences_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../helpers/golden_helper.dart';

class FakeSemesterState extends SemesterState {
  @override
  Semester? build() => Semester()
    ..id = 1
    ..name = 'Semester 1'
    ..startDate = DateTime(2023, 1, 1)
    ..endDate = DateTime(2030, 1, 1);
}

class FakeCalendarNotifier extends CalendarNotifier {
  final CalendarState _mockState;

  FakeCalendarNotifier(this._mockState);

  @override
  Stream<CalendarState> build() async* {
    yield _mockState;
  }
}

class FakeAttendanceRepository implements AttendanceRepository {
  bool wasUpsertCalled = false;
  bool wasAddManualCalled = false;
  bool? lastIsExtraClass;
  Attendance? existingRecord;
  DateTime? cleared;

  @override
  Future<void> deleteAttendancesByDate(DateTime date, int semesterId) async {
    cleared = date;
  }

  @override
  Future<void> upsertAttendance(Attendance attendance) async {
    wasUpsertCalled = true;
  }

  @override
  Future<Attendance?> findExistingForSubjectOnDate({
    required int semesterId,
    required int subjectId,
    required DateTime date,
    bool includePending = false,
  }) async {
    return existingRecord;
  }

  @override
  Future<void> addManualAttendance(
    Attendance attendance, {
    bool isExtraClass = false,
  }) async {
    wasAddManualCalled = true;
    lastIsExtraClass = isExtraClass;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  setUpAll(() async {
    final tour = ShowcaseView.register();
    addTearDown(tour.unregister);
    SharedPreferences.setMockInitialValues({});
    await PreferencesService.instance.initialize();
    await PreferencesService.instance.setBool(
      PreferencesService.keyHasShownCalendarTutorial,
      true,
    );
  });

  final testDate = DateTime(2026, 1, 15);
  final subject = Subject()
    ..id = 1
    ..name = 'Physics'
    ..colorValue = Colors.blue.toARGB32();

  final loadedState = CalendarState(
    selectedDate: testDate,
    focusedDate: testDate,
    attendanceMarkers: UnmodifiableMapView({
      for (final n in [2, 5, 6, 8, 9, 12, 13, 15])
        DateTime(2026, 1, n): [AttendanceStatus.present],
      DateTime(2026, 1, 7): [AttendanceStatus.absent],
      DateTime(2026, 1, 14): [
        AttendanceStatus.present,
        AttendanceStatus.medical,
      ],
    }),
    taskMarkers: UnmodifiableMapView({}),
    selectedDayDetails: DailyAttendanceDetails(
      date: testDate,
      items: [
        DailyAttendanceItem(
          subject: subject,
          schedule: Schedule()
            ..startTime = '10:00'
            ..endTime = '11:00'
            ..type = LectureType.lecture,
          attendance: Attendance()..status = AttendanceStatus.present,
          isManual: false,
        ),
      ],
    ),
    allSubjects: [subject],
    selectedDayTasks: const [],
    isLoading: false,
  );

  testWidgets('Calendar compact and standard screens', (tester) async {
    await checkView(
      tester,
      'Calendar',
      ProviderScope(
        overrides: [
          calendarNotifierProvider.overrideWith(
            () => FakeCalendarNotifier(loadedState),
          ),
          semesterStateProvider.overrideWith(() => FakeSemesterState()),
        ],
        child: const CalendarScreen(),
      ),
    );
  });
  testWidgets('Clear day asks for confirmation and clears only selected day', (
    tester,
  ) async {
    final repo = FakeAttendanceRepository();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          calendarNotifierProvider.overrideWith(
            () => FakeCalendarNotifier(loadedState),
          ),
          attendanceRepositoryProvider.overrideWithValue(repo),
          semesterStateProvider.overrideWith(() => FakeSemesterState()),
        ],
        child: const MaterialApp(home: CalendarScreen()),
      ),
    );
    await tester.pumpAndSettle();
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -380));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mark Day'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('CLEAR ALL'));
    await tester.pumpAndSettle();
    expect(repo.cleared, isNull);
    expect(find.textContaining('Jan 15, 2026'), findsOneWidget);
    await tester.tap(find.text('Clear'));
    await tester.pumpAndSettle();
    expect(repo.cleared, testDate);
  });
  group('Calendar Widget Tests', () {
    testWidgets('Calendar renders empty selected day details', (
      WidgetTester tester,
    ) async {
      final state = CalendarState(
        selectedDate: testDate,
        focusedDate: testDate,
        attendanceMarkers: UnmodifiableMapView({}),
        taskMarkers: UnmodifiableMapView({}),
        selectedDayDetails: DailyAttendanceDetails(date: testDate),
        allSubjects: [],
        selectedDayTasks: const [],
        isLoading: false,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            calendarNotifierProvider.overrideWith(
              () => FakeCalendarNotifier(state),
            ),
          ],
          child: const MaterialApp(home: CalendarScreen()),
        ),
      );
      await tester.pumpAndSettle();

      await tester.drag(find.byType(CustomScrollView), const Offset(0, -400));
      await tester.pumpAndSettle();
      expect(find.text('No classes or tasks scheduled for'), findsOneWidget);
    });

    testWidgets(
      'Calendar manual attendance allows a second class and confirms extra classes',
      (WidgetTester tester) async {
        final unscheduledSubject = Subject()
          ..id = 2
          ..name = 'Chemistry'
          ..colorValue = Colors.green.toARGB32();

        final stateWithTwoSubjects = CalendarState(
          selectedDate: testDate,
          focusedDate: testDate,
          attendanceMarkers: loadedState.attendanceMarkers,
          taskMarkers: loadedState.taskMarkers,
          selectedDayDetails: loadedState.selectedDayDetails,
          selectedDayTasks: const [],
          allSubjects: [subject, unscheduledSubject],
          allSchedules: [
            Schedule()
              ..id = 10
              ..semesterId = 1
              ..subjectId = subject.id
              ..dayOfWeek = testDate.weekday
              ..startTime = '10:00'
              ..endTime = '11:00'
              ..type = LectureType.lecture,
          ],
          allAttendances: [
            Attendance()
              ..id = 100
              ..semesterId = 1
              ..subjectId = subject.id
              ..scheduleId = 10
              ..date = testDate
              ..status = AttendanceStatus.present,
          ],
          isLoading: false,
        );

        final fakeNotifier = FakeCalendarNotifier(stateWithTwoSubjects);
        final fakeAttendanceRepo = FakeAttendanceRepository();

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              calendarNotifierProvider.overrideWith(() => fakeNotifier),
              attendanceRepositoryProvider.overrideWithValue(
                fakeAttendanceRepo,
              ),
              semesterStateProvider.overrideWith(() => FakeSemesterState()),
            ],
            child: const MaterialApp(home: CalendarScreen()),
          ),
        );
        await tester.pumpAndSettle();

        // Long press calendar day to add manual attendance
        await tester.longPress(find.text('15').first);
        await tester.pumpAndSettle();

        // Scheduled mode notes the existing class but does not block
        // adding a second legitimate class for the same subject/day.
        expect(find.text('Add Manual Attendance'), findsOneWidget);
        expect(
          find.textContaining('already has 1 class recorded'),
          findsOneWidget,
        );
        expect(find.textContaining('adds another class'), findsOneWidget);

        // Switch to Extra Class mode for unscheduled subject (Chemistry)
        await tester.tap(find.text('Extra Class'));
        await tester.pumpAndSettle();

        expect(find.text('Add Extra Class'), findsOneWidget);
        expect(find.text('Chemistry'), findsOneWidget);

        // Select status
        await tester.tap(find.byKey(const Key('status_dropdown')));
        await tester.pumpAndSettle();
        await tester.tap(
          find.byType(DropdownMenuItem<AttendanceStatus>).first,
          warnIfMissed: false,
        );
        await tester.pumpAndSettle();

        // Tap Continue -> explicit confirmation dialog appears
        await tester.tap(find.text('Continue'));
        await tester.pumpAndSettle();
        expect(find.text('Add Extra Class?'), findsOneWidget);
        expect(
          find.textContaining('not part of your regular timetable'),
          findsOneWidget,
        );

        // Confirm extra class
        await tester.tap(find.widgetWithText(FilledButton, 'Add Extra Class'));
        await tester.pumpAndSettle();

        expect(fakeAttendanceRepo.wasAddManualCalled, true);
        expect(fakeAttendanceRepo.lastIsExtraClass, true);
      },
    );

    testWidgets('Calendar text scale factor regression loop', (
      WidgetTester tester,
    ) async {
      final textScaleFactors = [1.0, 1.3, 1.5, 2.0];

      for (final scale in textScaleFactors) {
        final fakeNotifier = FakeCalendarNotifier(loadedState);
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              calendarNotifierProvider.overrideWith(() => fakeNotifier),
              semesterStateProvider.overrideWith(() => FakeSemesterState()),
            ],
            child: MaterialApp(
              builder: (context, child) {
                return MediaQuery(
                  data: MediaQuery.of(
                    context,
                  ).copyWith(textScaler: TextScaler.linear(scale)),
                  child: child!,
                );
              },
              home: const CalendarScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }
    });
  });

  group('Calendar Golden Tests', () {
    testGoldens('Calendar UI matches golden', (tester) async {
      if (!isGoldenTestsSupported) return;
      await setupGoldenTests();

      final fakeNotifier = FakeCalendarNotifier(loadedState);

      final builder = DeviceBuilder()
        ..overrideDevicesForAllScenarios(devices: const [Device.phone])
        ..addScenario(
          widget: ProviderScope(
            overrides: [
              calendarNotifierProvider.overrideWith(() => fakeNotifier),
              semesterStateProvider.overrideWith(() => FakeSemesterState()),
            ],
            child: const CalendarScreen(),
          ),
          name: 'loaded_state',
        );

      await tester.pumpDeviceBuilder(builder, wrapper: materialWrapper());
      await screenMatchesGolden(tester, 'calendar_loaded_state');
    });
  });
}

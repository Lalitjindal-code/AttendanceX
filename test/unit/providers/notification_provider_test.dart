import 'package:attendify/core/enums/day_of_week.dart';
import 'package:attendify/core/enums/attendance_status.dart';
import 'package:attendify/core/enums/exam_type.dart';
import 'package:attendify/database/collections/attendance_collection.dart';
import 'package:attendify/database/collections/attendance_history_collection.dart';
import 'package:attendify/database/collections/schedule_collection.dart';
import 'package:attendify/database/collections/subject_collection.dart';
import 'package:attendify/database/collections/academic_task_collection.dart';
import 'package:attendify/database/collections/semester_collection.dart';
import 'package:attendify/database/collections/profile_collection.dart';
import 'package:attendify/database/repositories/subject_repository.dart';
import 'package:attendify/database/repositories/schedule_repository.dart';
import 'package:attendify/database/repositories/attendance_repository.dart';
import 'package:attendify/features/attendance/providers/attendance_providers.dart';
import 'package:attendify/features/notifications/models/scheduled_notification.dart';
import 'package:attendify/features/notifications/providers/notification_provider.dart';
import 'package:attendify/features/schedule/providers/schedule_providers.dart';
import 'package:attendify/features/settings/models/app_settings.dart';
import 'package:attendify/features/settings/providers/settings_provider.dart';
import 'package:attendify/features/settings/providers/semester_provider.dart';
import 'package:attendify/features/subjects/providers/subject_providers.dart';
import 'package:attendify/services/notification_service.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:attendify/features/notifications/models/reminder_payload.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:isar_community/isar.dart';
import '../../helpers/isar_test_core.dart';
import 'package:attendify/database/database_providers.dart';

class MockNotificationService implements NotificationService {
  List<ScheduledNotification>? lastSyncedNotifications;

  @override
  void Function(ReminderPayload payload)? onNotificationTap;

  @override
  Future<void> syncNotifications(
    List<ScheduledNotification> desiredNotifications,
  ) async {
    lastSyncedNotifications = desiredNotifications;
  }

  @override
  Future<void> init() async {}

  @override
  void deliverPendingLaunch() {}

  @override
  Future<bool?> requestPermissions() async => true;
  @override
  Future<List<PendingNotificationRequest>> getPendingNotifications() async =>
      [];
  @override
  @override
  Future<void> cancelNotification(int id) async {}

  @override
  Future<void> cancelAllNotifications() async {}
}

class FakeSubjectRepository implements SubjectRepository {
  @override
  Stream<List<Subject>> watchAll(int semesterId) => Stream.value([
    Subject()
      ..id = 1
      ..name = 'Mock Subject',
  ]);

  @override
  Future<void> create(Subject subject) async {}
  @override
  Future<void> update(Subject subject) async {}
  @override
  Future<void> deletePermanently(int subjectId) async {}
  @override
  Future<Subject?> getById(int id) async => null;
  @override
  Future<SubjectDeletionImpact> getDeletionImpact(int subjectId) async =>
      const SubjectDeletionImpact(
        schedulesCount: 0,
        attendancesCount: 0,
        historyCount: 0,
        tasksCount: 0,
      );
  @override
  Stream<List<Subject>> watchAllActive(int semesterId) => Stream.value([]);
}

class FakeScheduleRepository implements ScheduleRepository {
  @override
  Future<void> importClasses(List<Schedule> items) async {
    for (final slot in items) {
      await create(slot);
    }
  }

  @override
  Stream<List<Schedule>> watchAll(int semesterId) => Stream.value([
    Schedule()
      ..id = 101
      ..subjectId = 1
      ..dayOfWeek = DayOfWeek.fromInt(
        DateTime.now().add(const Duration(days: 1)).weekday,
      ).value
      ..startTime = '12:00'
      ..endTime = '13:00'
      ..room = '101',
  ]);

  @override
  Future<List<Schedule>> getByDay(int dayOfWeek, int semesterId) async => [];

  @override
  Future<void> create(Schedule schedule) async {}
  @override
  Future<void> update(Schedule schedule) async {}
  @override
  Future<void> delete(int id) async {}
  @override
  Future<Schedule?> getById(int id) async => null;
  @override
  Future<void> updateOrder(List<int> scheduleIds) async {}
  @override
  Stream<List<Schedule>> watchByDaySortedByOrder(
    int dayOfWeek,
    int semesterId,
  ) => Stream.value([]);
  @override
  Stream<List<Schedule>> watchByDaySortedByTime(
    int dayOfWeek,
    int semesterId,
  ) => Stream.value([]);
}

class FakeAttendanceRepository implements AttendanceRepository {
  @override
  Future<Attendance?> findExistingForSubjectOnDate({
    required int semesterId,
    required int subjectId,
    required DateTime date,
    bool includePending = false,
  }) async => null;

  @override
  Future<void> addManualAttendance(
    Attendance attendance, {
    bool isExtraClass = false,
  }) async {}

  @override
  Future<AttendanceChange?> markWithUndo(Attendance attendance) async => null;
  @override
  Future<bool> undoMark(AttendanceChange change) async => false;

  @override
  Stream<List<Attendance>> watchAll(int semesterId) => Stream.value([]);

  @override
  Future<void> upsertAttendance(Attendance attendance) async {}
  @override
  Future<void> delete(int id) async {}
  @override
  Future<void> deleteAttendancesByDate(DateTime date, int semesterId) async {}
  @override
  Future<FullDayChange?> markFullDayStatus(
    DateTime date,
    int semesterId,
    AttendanceStatus status, {
    ExamType? examType,
  }) async => null;
  @override
  Future<bool> undoFullDay(FullDayChange change) async => false;
  @override
  Future<void> markSelectedClassesStatus({
    required DateTime date,
    required int semesterId,
    required AttendanceStatus status,
    required List<({int subjectId, int? scheduleId, int? attendanceId})> items,
    ExamType? examType,
  }) async {}
  @override
  Stream<List<Attendance>> watchBySubject(int subjectId, int semesterId) =>
      Stream.value([]);
  @override
  Future<List<Attendance>> getBySubjectId(
    int subjectId,
    int semesterId,
  ) async => [];
  @override
  Future<int> deleteOrphanedAttendances(int semesterId) async => 0;
  @override
  Stream<List<AttendanceHistory>> watchHistoryBySubject(
    int subjectId,
    int semesterId,
  ) => Stream.value([]);
  @override
  Stream<List<Attendance>> watchByDateRange(
    int semesterId,
    DateTime start,
    DateTime end,
  ) => Stream.value([]);
  @override
  Future<Attendance?> getById(int id) async => null;
}

class FakeSettings extends Settings {
  @override
  AppSettings build() => const AppSettings(
    notificationsEnabled: true,
    lectureReminderMinutes: 10,
    dailyReminderEnabled: false,
  );
}

class NullSemesterState extends SemesterState {
  @override
  Semester? build() => null;
}

class FakeSemesterState extends SemesterState {
  @override
  Semester? build() => Semester()
    ..id = 1
    ..name = 'Semester 1'
    ..startDate = DateTime(2023, 1, 1)
    ..endDate = DateTime(2030, 1, 1);
}

void main() {
  late Isar isar;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await initializeTestIsar();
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
      directory: '',
      name: 'notification_test_db_${DateTime.now().microsecondsSinceEpoch}',
    );
  });

  tearDown(() async {
    if (isar.isOpen) {
      await isar.writeTxn(() async => isar.clear());
      await isar.close(deleteFromDisk: true);
    }
  });
  test('NotificationOrchestrator syncs generated notifications', () async {
    final mockService = MockNotificationService();
    final originalService = NotificationService.instance;
    NotificationService.setInstanceForTesting(mockService);
    addTearDown(
      () => NotificationService.setInstanceForTesting(originalService),
    );

    final container = ProviderContainer(
      overrides: [
        isarProvider.overrideWithValue(isar),
        subjectRepositoryProvider.overrideWithValue(FakeSubjectRepository()),
        scheduleRepositoryProvider.overrideWithValue(FakeScheduleRepository()),
        attendanceRepositoryProvider.overrideWithValue(
          FakeAttendanceRepository(),
        ),
        settingsProvider.overrideWith(() => FakeSettings()),
        semesterStateProvider.overrideWith(
          () => FakeSemesterState(),
        ), // provide null or a mock semester
      ],
    );

    // Provide a listener to keep it alive
    container.listen(notificationOrchestratorProvider, (_, __) {});

    // Wait for the async map to emit
    await container.read(notificationOrchestratorProvider.future);

    final synced = mockService.lastSyncedNotifications;
    expect(synced, isNotNull);
    // Tomorrow's 12:00 lecture with a 10-minute lead: exactly one alert
    // in the 7-day window, regardless of the time this test runs.
    expect(synced, hasLength(1));
    final tomorrow = DateTime.now().add(const Duration(days: 1));
    expect(synced!.single.title, 'Upcoming Class: Mock Subject');
    expect(synced.single.body, 'Starts at 12:00 in 101');
    expect(
      synced.single.scheduledDate,
      DateTime(tomorrow.year, tomorrow.month, tomorrow.day, 11, 50),
    );
    expect(synced.single.payload, contains('"scheduleId":101'));

    container.dispose();
  });

  test('null semester clears stale reminders (FEAT-30)', () async {
    final mockService = MockNotificationService();
    final originalService = NotificationService.instance;
    NotificationService.setInstanceForTesting(mockService);
    addTearDown(
      () => NotificationService.setInstanceForTesting(originalService),
    );
    final container = ProviderContainer(
      overrides: [
        isarProvider.overrideWithValue(isar),
        subjectRepositoryProvider.overrideWithValue(FakeSubjectRepository()),
        scheduleRepositoryProvider.overrideWithValue(FakeScheduleRepository()),
        attendanceRepositoryProvider.overrideWithValue(
          FakeAttendanceRepository(),
        ),
        settingsProvider.overrideWith(() => FakeSettings()),
        semesterStateProvider.overrideWith(() => NullSemesterState()),
      ],
    );
    container.listen(notificationOrchestratorProvider, (_, __) {});
    await container.read(notificationOrchestratorProvider.future);
    expect(mockService.lastSyncedNotifications, isEmpty);
    container.dispose();
  });
}

import 'package:attendify/database/collections/attendance_collection.dart';
import 'package:attendify/database/collections/schedule_collection.dart';
import 'package:attendify/database/collections/subject_collection.dart';
import 'package:attendify/features/attendance/providers/attendance_providers.dart';
import 'package:attendify/features/notifications/engines/notification_engine.dart';
import 'package:attendify/features/schedule/providers/schedule_providers.dart';
import 'package:attendify/features/settings/models/app_settings.dart';
import 'package:attendify/features/settings/providers/settings_provider.dart';
import 'package:attendify/features/subjects/providers/subject_providers.dart';
import 'package:attendify/services/notification_service.dart';
import 'package:attendify/database/collections/academic_task_collection.dart';
import 'package:attendify/database/collections/semester_collection.dart';
import 'package:attendify/features/planner/providers/planner_provider.dart';
import 'package:attendify/features/settings/providers/semester_provider.dart';
import 'package:attendify/engines/planner_engine.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:rxdart/rxdart.dart' hide Subject;

part 'notification_provider.g.dart';

@riverpod
class NotificationOrchestrator extends _$NotificationOrchestrator {
  @override
  Stream<void> build() {
    final subjectRepo = ref.watch(subjectRepositoryProvider);
    final scheduleRepo = ref.watch(scheduleRepositoryProvider);
    final attendanceRepo = ref.watch(attendanceRepositoryProvider);
    final plannerRepo = ref.watch(plannerRepositoryProvider);
    final settings = ref.watch(settingsProvider);
    final semester = ref.watch(semesterStateProvider);

    if (semester == null) {
      // No active semester: clear previously scheduled reminders instead
      // of leaving stale alerts from the deleted/switched semester.
      return Stream.fromFuture(
        NotificationService.instance.syncNotifications(const []),
      );
    }

    return Rx.combineLatest4(
      subjectRepo.watchAll(semester.id),
      scheduleRepo.watchAll(semester.id),
      attendanceRepo.watchAll(semester.id),
      plannerRepo.watchAllTasks(semester.id),
      (
        List<Subject> subjects,
        List<Schedule> schedules,
        List<Attendance> attendances,
        List<AcademicTask> tasks,
      ) {
        return () => _syncNotifications(
          subjects,
          schedules,
          attendances,
          tasks,
          settings,
          semester,
        );
      },
    ).asyncMap((sync) => sync());
  }

  Future<void> _syncNotifications(
    List<Subject> subjects,
    List<Schedule> schedules,
    List<Attendance> attendances,
    List<AcademicTask> tasks,
    AppSettings settings,
    Semester? semester,
  ) async {
    final now = DateTime.now();

    final desiredNotifications = NotificationEngine.generateNotifications(
      subjects: subjects,
      schedules: schedules,
      attendances: attendances,
      settings: settings,
      semester: semester,
      now: now,
    );

    final taskNotifications = PlannerEngine.generateTaskNotifications(
      tasks,
      subjects,
      now,
      enabledTaskTypes: settings.notificationsEnabled
          ? settings.enabledTaskTypes
          : const <String>[],
    );

    final allNotifications = [...desiredNotifications, ...taskNotifications];

    await NotificationService.instance.syncNotifications(allNotifications);
  }
}

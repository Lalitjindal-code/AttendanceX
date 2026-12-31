import 'package:attendify/core/enums/attendance_status.dart';
import 'package:attendify/core/enums/exam_type.dart';
import 'package:attendify/core/enums/gt_mode.dart';
import 'package:attendify/core/enums/lecture_type.dart';
import 'package:attendify/core/enums/task_priority.dart';
import 'package:attendify/core/enums/task_status.dart';
import 'package:attendify/core/enums/task_type.dart';
import 'package:attendify/database/collections/academic_task_collection.dart';
import 'package:attendify/database/collections/attendance_collection.dart';
import 'package:attendify/database/collections/profile_collection.dart';
import 'package:attendify/database/collections/schedule_collection.dart';
import 'package:attendify/database/collections/semester_collection.dart';
import 'package:attendify/database/collections/subject_collection.dart';
import 'package:attendify/core/models/app_settings.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('fromMap type coercion', () {
    test('int-for-double and string numbers are coerced', () {
      final subject = Subject.fromMap({
        'id': '7',
        'semesterId': 2.0,
        'name': 'Maths',
        'credits': '4',
        'goalPercentage': 80,
        'isActive': 'false',
      });
      expect(subject.id, 7);
      expect(subject.semesterId, 2);
      expect(subject.credits, 4);
      expect(subject.goalPercentage, 80.0);
      expect(subject.isActive, isFalse);
    });

    test('profile goal int and gtMode key round-trip', () {
      final profile = Profile.fromMap({
        'name': 'A',
        'defaultGoalPercentage': 75,
        'gtMode': 'count_as_present',
        'defaultTaskReminderOffsets': ['60', 1440.0],
      });
      expect(profile.defaultGoalPercentage, 75.0);
      expect(profile.gtMode, GtMode.countAsPresent);
      expect(profile.defaultTaskReminderOffsets, [60, 1440]);
    });

    test('attendance string epoch and ids are coerced', () {
      final epoch = DateTime(2026, 1, 5).millisecondsSinceEpoch;
      final a = Attendance.fromMap({
        'id': '3',
        'date': '$epoch',
        'subjectId': '9',
        'scheduleId': '11',
        'status': 'present',
      });
      expect(a.id, 3);
      expect(a.date, DateTime(2026, 1, 5));
      expect(a.scheduleId, 11);
    });

    test('unknown exam type is not fabricated as midSem1', () {
      final a = Attendance.fromMap({
        'date': DateTime(2026, 1, 5).millisecondsSinceEpoch,
        'status': 'exam',
        'examType': 'futureExamKind',
      });
      expect(a.examType, isNull);
    });

    test('genuinely invalid values raise FormatException naming field', () {
      expect(
        () => Subject.fromMap({'name': 'X', 'credits': 'many'}),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            contains('credits'),
          ),
        ),
      );
      expect(() => Schedule.fromMap({'startTime': 900}), throwsFormatException);
      expect(
        () => Semester.fromMap({'name': 'S', 'startDate': 'tomorrow'}),
        throwsFormatException,
      );
      expect(
        () => AcademicTask.fromMap({
          'title': 'T',
          'notificationOffsets': ['soon'],
        }),
        throwsFormatException,
      );
    });

    test('AppSettings coerces and copyWith can clear nullable dates', () {
      final settings = AppSettings.fromMap({
        'defaultGoalPercentage': 80,
        'lectureReminderMinutes': '15',
        'isAmoled': 'false',
        'gtMode': 'count_as_absent',
        'semesterEndDate': DateTime(2026, 5, 1).millisecondsSinceEpoch,
        'defaultTaskReminderOffsets': ['30'],
      });
      expect(settings.defaultGoalPercentage, 80.0);
      expect(settings.lectureReminderMinutes, 15);
      expect(settings.isAmoled, isFalse);
      expect(settings.gtMode, GtMode.countAsAbsent);
      expect(settings.defaultTaskReminderOffsets, const [30]);
      final cleared = settings.copyWith(semesterEndDate: null);
      expect(cleared.semesterEndDate, isNull);
      final kept = settings.copyWith(isAmoled: true);
      expect(kept.semesterEndDate, settings.semesterEndDate);
    });

    test('valid toMap/fromMap round-trip is unchanged', () {
      final subject = Subject()
        ..id = 5
        ..semesterId = 2
        ..name = 'Physics'
        ..credits = 4
        ..goalPercentage = 82.5;
      final restored = Subject.fromMap(subject.toMap());
      expect(restored.toMap(), subject.toMap());
    });
  });

  group('persisted enum names are frozen', () {
    // Isar stores @Enumerated(EnumType.name); renaming a value silently
    // converts existing rows to the field default. Rename only with a
    // written migration, and update this test in the same change.
    test('enum name sets', () {
      expect(AttendanceStatus.values.map((e) => e.name), [
        'present',
        'absent',
        'medical',
        'gt',
        'holiday',
        'exam',
        'pending',
      ]);
      expect(ExamType.values.map((e) => e.name), [
        'midSem1',
        'midSem2',
        'endSem',
        'practicalExam',
      ]);
      expect(LectureType.values.map((e) => e.name), [
        'lecture',
        'lab',
        'tutorial',
        'internship',
      ]);
      expect(TaskType.values.map((e) => e.name), [
        'assignment',
        'homework',
        'quiz',
        'labFile',
        'practical',
        'viva',
        'assessment',
        'midSem',
        'endSem',
        'project',
        'presentation',
        'seminar',
        'internship',
        'other',
      ]);
      expect(TaskPriority.values.map((e) => e.name), [
        'low',
        'medium',
        'high',
        'critical',
      ]);
      expect(TaskStatus.values.map((e) => e.name), [
        'pending',
        'inProgress',
        'completed',
        'cancelled',
        'overdue',
      ]);
      expect(GtMode.values.map((e) => e.key), [
        'exclude',
        'count_as_present',
        'count_as_absent',
      ]);
    });
  });
}

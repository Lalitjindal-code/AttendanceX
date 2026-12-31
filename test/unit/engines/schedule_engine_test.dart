import 'package:attendify/core/errors/app_exception.dart';
import 'package:attendify/database/collections/schedule_collection.dart';
import 'package:attendify/engines/schedule_engine.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('rejects invalid clock values', () {
    for (final time in ['24:00', '10:60', '-1:10', '12:5']) {
      expect(
        () => ScheduleEngine.timeToMinutes(time),
        throwsA(isA<ValidationException>()),
      );
    }
  });
  group('ScheduleEngine time format validation', () {
    test('throws ValidationException for invalid format', () {
      expect(
        () => ScheduleEngine.timeToMinutes('900'),
        throwsA(isA<ValidationException>()),
      );
      expect(
        () => ScheduleEngine.timeToMinutes('09-00'),
        throwsA(isA<ValidationException>()),
      );
      expect(
        () => ScheduleEngine.timeToMinutes('aa:bb'),
        throwsA(isA<ValidationException>()),
      );
    });

    test('correctly parses HH:mm', () {
      expect(ScheduleEngine.timeToMinutes('00:00'), 0);
      expect(ScheduleEngine.timeToMinutes('09:30'), 570);
      expect(ScheduleEngine.timeToMinutes('23:59'), 1439);
    });
  });

  group('ScheduleEngine.validateTimeRange', () {
    test('throws ValidationException when endTime is before startTime', () {
      expect(
        () => ScheduleEngine.validateTimeRange('10:00', '09:00'),
        throwsA(isA<ValidationException>()),
      );
    });

    test('throws ValidationException when endTime is equal to startTime', () {
      expect(
        () => ScheduleEngine.validateTimeRange('10:00', '10:00'),
        throwsA(isA<ValidationException>()),
      );
    });

    test('returns normally for valid time range', () {
      expect(
        () => ScheduleEngine.validateTimeRange('09:00', '10:00'),
        returnsNormally,
      );
    });
  });

  group('ScheduleEngine.checkForConflicts', () {
    late List<Schedule> existingSchedules;

    setUp(() {
      existingSchedules = [
        Schedule()
          ..id = 1
          ..startTime = '09:00'
          ..endTime = '10:00',
        Schedule()
          ..id = 2
          ..startTime = '11:00'
          ..endTime = '12:00',
      ];
    });

    test('passes for adjacent lectures', () {
      final newSchedule = Schedule()
        ..startTime = '10:00'
        ..endTime = '11:00';

      expect(
        () => ScheduleEngine.checkForConflicts(newSchedule, existingSchedules),
        returnsNormally,
      );
    });

    test('throws for exact overlap', () {
      final newSchedule = Schedule()
        ..startTime = '09:00'
        ..endTime = '10:00';

      expect(
        () => ScheduleEngine.checkForConflicts(newSchedule, existingSchedules),
        throwsA(isA<TimeConflictException>()),
      );
    });

    test('throws for partial overlap (starts during)', () {
      final newSchedule = Schedule()
        ..startTime = '09:30'
        ..endTime = '10:30';

      expect(
        () => ScheduleEngine.checkForConflicts(newSchedule, existingSchedules),
        throwsA(isA<TimeConflictException>()),
      );
    });

    test('throws for partial overlap (ends during)', () {
      final newSchedule = Schedule()
        ..startTime = '08:30'
        ..endTime = '09:30';

      expect(
        () => ScheduleEngine.checkForConflicts(newSchedule, existingSchedules),
        throwsA(isA<TimeConflictException>()),
      );
    });

    test('throws for complete containment', () {
      final newSchedule = Schedule()
        ..startTime = '08:00'
        ..endTime = '10:30';

      expect(
        () => ScheduleEngine.checkForConflicts(newSchedule, existingSchedules),
        throwsA(isA<TimeConflictException>()),
      );
    });

    test('self-edit conflict exclusion', () {
      final editingSchedule = Schedule()
        ..id =
            1 // Same ID as existing
        ..startTime = '09:00'
        ..endTime = '10:00';

      expect(
        () => ScheduleEngine.checkForConflicts(
          editingSchedule,
          existingSchedules,
        ),
        returnsNormally,
      );
    });
  });

  test('normalizeTime zero-pads for chronological string sort', () {
    expect(ScheduleEngine.normalizeTime('9:00'), '09:00');
    expect(ScheduleEngine.normalizeTime('10:00'), '10:00');
    expect(
      ScheduleEngine.normalizeTime(
        '9:00',
      ).compareTo(ScheduleEngine.normalizeTime('10:00')),
      lessThan(0),
    );
  });
}

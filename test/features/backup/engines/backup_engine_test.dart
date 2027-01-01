import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:attendify/features/backup/engines/backup_engine.dart';
import 'package:attendify/features/backup/models/backup_model.dart';
import 'package:attendify/features/backup/repositories/local_storage_repository.dart';
import 'package:attendify/core/models/app_settings.dart';
import 'package:attendify/core/enums/attendance_status.dart';
import 'package:attendify/core/enums/task_type.dart';
import 'package:attendify/database/collections/academic_task_collection.dart';
import 'package:attendify/database/collections/attendance_collection.dart';
import 'package:attendify/database/collections/attendance_history_collection.dart';
import 'package:attendify/database/collections/profile_collection.dart';
import 'package:attendify/database/collections/schedule_collection.dart';
import 'package:attendify/database/collections/semester_collection.dart';
import 'package:attendify/database/collections/subject_collection.dart';

void main() {
  group('BackupEngine Tests', () {
    late BackupEngine engine;
    late String testPath;

    setUp(() async {
      TestWidgetsFlutterBinding.ensureInitialized();
      engine = BackupEngine(LocalStorageRepository());

      // We will use a local file in the test directory
      final dir = Directory.systemTemp.createTempSync('attendify_test');
      testPath = '${dir.path}/test_backup.atfy';
    });

    tearDown(() {
      final file = File(testPath);
      if (file.existsSync()) {
        file.deleteSync();
      }
    });

    test('Export and Parse Backup should work perfectly', () async {
      final dummySubject = Subject()
        ..name = 'Test Subject'
        ..facultyName = 'Dr. Smith'
        ..credits = 4;

      // 1. Export Backup
      await engine.exportBackup(
        path: testPath,
        profiles: [],
        semesters: [],
        subjects: [dummySubject],
        schedules: [],
        attendanceRecords: [],
        attendanceHistory: [],
        tasks: [],
        settings: const AppSettings(),
        appVersion: '1.0.0',
        databaseVersion: 1,
        activeProfileId: 7,
        activeSemesterId: 9,
      );

      final file = File(testPath);
      expect(file.existsSync(), isTrue);

      // 2. Get Preview
      final preview = await engine.getRestorePreview(testPath);
      expect(preview.appVersion, equals('1.0.0'));
      expect(preview.version, equals(1));
      expect(preview.checksum, isNotEmpty);
      expect(preview.activeProfileId, 7);
      expect(preview.activeSemesterId, 9);

      // 3. Parse and Validate
      final parsedModel = await engine.parseAndValidateBackup(testPath);
      expect(parsedModel.subjects.length, equals(1));
      expect(parsedModel.subjects.first.name, equals('Test Subject'));
      expect(parsedModel.settings.themeMode.name, equals('dark'));
      expect(parsedModel.metadata.activeProfileId, 7);
      expect(parsedModel.metadata.activeSemesterId, 9);
    });

    test('all collections round-trip with fields intact', () async {
      final profile = Profile()
        ..id = 1
        ..name = 'Lalit'
        ..branch = 'CSE AIADS'
        ..currentSemester = '3';
      final semester = Semester()
        ..id = 2
        ..profileId = 1
        ..name = 'Semester 3'
        ..startDate = DateTime(2026, 7, 13)
        ..endDate = DateTime(2026, 12, 20);
      final subject = Subject()
        ..id = 3
        ..semesterId = 2
        ..name = 'Artificial Intelligence'
        ..facultyName = 'Dr. Rashi Kumar'
        ..credits = 4;
      final schedule = Schedule()
        ..id = 4
        ..semesterId = 2
        ..subjectId = 3
        ..dayOfWeek = 1
        ..startTime = '10:30'
        ..endTime = '11:30'
        ..room = '104';
      final attendance = Attendance()
        ..id = 5
        ..semesterId = 2
        ..subjectId = 3
        ..scheduleId = 4
        ..date = DateTime(2026, 8, 3)
        ..status = AttendanceStatus.present;
      final history = AttendanceHistory()
        ..id = 6
        ..semesterId = 2
        ..attendanceId = 5
        ..subjectId = 3
        ..date = DateTime(2026, 8, 3)
        ..previousStatus = AttendanceStatus.pending
        ..newStatus = AttendanceStatus.present;
      final task = AcademicTask()
        ..id = 7
        ..semesterId = 2
        ..subjectId = 3
        ..title = 'Assignment 1'
        ..type = TaskType.assignment
        ..dueDate = DateTime(2026, 8, 10);

      await engine.exportBackup(
        path: testPath,
        profiles: [profile],
        semesters: [semester],
        subjects: [subject],
        schedules: [schedule],
        attendanceRecords: [attendance],
        attendanceHistory: [history],
        tasks: [task],
        settings: const AppSettings(),
        appVersion: '1.2.0',
        databaseVersion: 1,
      );

      final parsed = await engine.parseAndValidateBackup(testPath);
      expect(parsed.profiles.single.name, 'Lalit');
      expect(parsed.semesters.single.name, 'Semester 3');
      expect(parsed.subjects.single.facultyName, 'Dr. Rashi Kumar');
      expect(parsed.schedules.single.room, '104');
      expect(parsed.attendanceRecords.single.status, AttendanceStatus.present);
      expect(
        parsed.attendanceHistory.single.newStatus,
        AttendanceStatus.present,
      );
      expect(parsed.tasks.single.title, 'Assignment 1');
    });

    group('strict required-field validation', () {
      Map<String, dynamic> validMap() => {
        'metadata': {
          'version': 1,
          'appVersion': '1.2.0',
          'databaseVersion': 2,
          'createdAt': '2026-01-01T00:00:00.000',
          'platform': 'android',
          'checksum': 'abc',
          'compressionType': 'gzip',
        },
        'data': {
          'profiles': [
            {'id': 1, 'name': 'Lalit'},
          ],
          'semesters': [
            {
              'id': 2,
              'profileId': 1,
              'name': 'Sem 3',
              'startDate': DateTime(2026, 7, 13).millisecondsSinceEpoch,
            },
          ],
          'subjects': [
            {'id': 3, 'semesterId': 2, 'name': 'AI'},
          ],
          'schedules': <dynamic>[],
          'attendanceRecords': [
            {
              'id': 5,
              'semesterId': 2,
              'subjectId': 3,
              'dateKey': '2026-08-03',
              'slotKey': 'm0',
              'status': 'present',
            },
            {
              'id': 6,
              'semesterId': 2,
              'subjectId': 3,
              'dateKey': '2026-08-03',
              'slotKey': 'm1',
              'status': 'absent',
            },
          ],
          'attendanceHistory': <dynamic>[],
          'tasks': <dynamic>[],
          'settings': const AppSettings().toMap(),
        },
      };

      test('valid map parses; second class same day kept', () {
        final model = BackupModel.fromMap(validMap());
        expect(model.attendanceRecords, hasLength(2));
        expect(model.attendanceRecords.map((a) => a.slotKey).toSet(), {
          'm0',
          'm1',
        });
      });

      test('missing record field rejects with field named', () {
        final map = validMap();
        ((map['data'] as Map)['subjects'] as List).first.remove('name');
        expect(
          () => BackupModel.fromMap(map),
          throwsA(
            isA<FormatException>().having(
              (e) => e.message,
              'message',
              contains('subjects[0]'),
            ),
          ),
        );
      });

      test('missing metadata/settings/list rejects, no silent defaults', () {
        final noPlatform = validMap();
        (noPlatform['metadata'] as Map).remove('platform');
        expect(() => BackupModel.fromMap(noPlatform), throwsFormatException);

        final noSettings = validMap();
        (noSettings['data'] as Map).remove('settings');
        expect(() => BackupModel.fromMap(noSettings), throwsFormatException);

        final noTasks = validMap();
        (noTasks['data'] as Map).remove('tasks');
        expect(() => BackupModel.fromMap(noTasks), throwsFormatException);
      });

      test('duplicate attendance identity rejects', () {
        final map = validMap();
        final records = (map['data'] as Map)['attendanceRecords'] as List;
        records[1]['slotKey'] = 'm0';
        expect(
          () => BackupModel.fromMap(map),
          throwsA(
            isA<FormatException>().having(
              (e) => e.message,
              'message',
              contains('Duplicate attendance'),
            ),
          ),
        );
      });
    });

    test('Corrupted backup should throw checksum error', () async {
      // 1. Export valid backup
      await engine.exportBackup(
        path: testPath,
        profiles: [],
        semesters: [],
        subjects: [],
        schedules: [],
        attendanceRecords: [],
        attendanceHistory: [],
        tasks: [],
        settings: const AppSettings(),
        appVersion: '1.0.0',
        databaseVersion: 1,
      );

      // 2. Corrupt the file (flip some bytes)
      final file = File(testPath);
      final bytes = await file.readAsBytes();
      bytes[10] = bytes[10] ^ 0xFF; // Flip a byte in the gzip payload
      await file.writeAsBytes(bytes);

      // 3. Attempt to parse
      expect(
        () async => await engine.parseAndValidateBackup(testPath),
        throwsException, // Either gzip decode throws or checksum throws
      );
    });
  });
}

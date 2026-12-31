import 'package:attendify/database/collections/profile_collection.dart';
import 'package:attendify/database/collections/semester_collection.dart';
import 'package:attendify/features/sync/services/firebase_sync_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Map<String, dynamic> sample() => {
    'profiles': [
      {'id': 1},
    ],
    'semesters': [
      {'id': 2, 'profileId': 1},
    ],
    'subjects': [
      {'id': 3, 'semesterId': 2},
    ],
    'attendances': [
      {'id': 4, 'semesterId': 2, 'subjectId': 3},
    ],
    'history': [
      {'id': 5, 'attendanceId': 4, 'semesterId': 2, 'subjectId': 3},
    ],
    'schedules': [],
    'tasks': [],
  };
  test('complete snapshot includes attendance history', () {
    expect(() => validateSnapshot(sample()), returnsNormally);
  });
  test('reject missing history before clearing data', () {
    expect(
      () => validateSnapshot(sample()..remove('history')),
      throwsFormatException,
    );
  });
  test('reject mismatched profiles', () {
    final data = sample();
    data['semesters'][0]['profileId'] = 99;
    expect(() => validateSnapshot(data), throwsFormatException);
  });
  test('reject orphaned history', () {
    final data = sample();
    data['history'][0]['attendanceId'] = 99;
    expect(() => validateSnapshot(data), throwsFormatException);
  });

  test('reject duplicate ids, orphan rows and wrong types', () {
    final duplicate = sample();
    duplicate['subjects'].add({'id': 3, 'semesterId': 2});
    expect(() => validateSnapshot(duplicate), throwsFormatException);

    final orphanSubject = sample();
    orphanSubject['subjects'][0]['semesterId'] = 99;
    expect(() => validateSnapshot(orphanSubject), throwsFormatException);

    final orphanSchedule = sample();
    orphanSchedule['schedules'].add({
      'id': 6,
      'semesterId': 2,
      'subjectId': 99,
    });
    expect(() => validateSnapshot(orphanSchedule), throwsFormatException);

    final orphanTask = sample();
    orphanTask['tasks'].add({'id': 7, 'semesterId': 99, 'subjectId': 3});
    expect(() => validateSnapshot(orphanTask), throwsFormatException);

    final wrongType = sample();
    wrongType['profiles'] = [
      {'id': '1'},
    ];
    expect(() => validateSnapshot(wrongType), throwsFormatException);
  });

  test('restore selection survives profile with no semester (FEAT-65)', () {
    final p1 = Profile()
      ..id = 1
      ..name = 'A';
    final p2 = Profile()
      ..id = 2
      ..name = 'B';
    final sem = Semester()
      ..id = 9
      ..profileId = 2
      ..name = 'S'
      ..startDate = DateTime(2026)
      ..endDate = DateTime(2026, 6);
    final sel = selectRestoreSelection(
      [p1, p2],
      [sem],
      profileId: 1,
      semesterId: 9,
    );
    expect(sel.profile.id, 2);
    expect(sel.semester.id, 9);
  });

  test(
    'obsoleteChunkIds deletes older generation, full range if count bad',
    () {
      final old = 'a' * 64;
      final cur = 'b' * 64;
      final next = 'c' * 64;
      expect(
        obsoleteChunkIds({
          'previousRevision': old,
          'previousCount': 3,
          'revision': cur,
        }, next),
        ['$old-0', '$old-1', '$old-2'],
      );
      expect(
        obsoleteChunkIds({
          'previousRevision': old,
          'revision': cur,
        }, next).length,
        64,
      );
      expect(
        obsoleteChunkIds({
          'previousRevision': old,
          'previousCount': -1,
          'revision': cur,
        }, next).length,
        64,
      );
      expect(
        obsoleteChunkIds({
          'previousRevision': next,
          'previousCount': 3,
          'revision': cur,
        }, next),
        isEmpty,
      );
      expect(
        obsoleteChunkIds({
          'previousRevision': cur,
          'previousCount': 3,
          'revision': cur,
        }, next),
        isEmpty,
      );
      expect(obsoleteChunkIds(null, next), isEmpty);
      expect(
        obsoleteChunkIds({'previousRevision': 'junk', 'revision': cur}, next),
        isEmpty,
      );
    },
  );
}

import 'package:attendify/features/sync/services/firebase_sync_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Map<String, dynamic> sample() => {
        'profiles': [
          {'id': 1}
        ],
        'semesters': [
          {'id': 2, 'profileId': 1}
        ],
        'subjects': [
          {'id': 3, 'semesterId': 2}
        ],
        'attendances': [
          {'id': 4, 'semesterId': 2, 'subjectId': 3}
        ],
        'history': [
          {'id': 5, 'attendanceId': 4, 'semesterId': 2, 'subjectId': 3}
        ],
        'schedules': [],
        'tasks': [],
      };
  test('complete snapshot includes attendance history',
      () => validateSnapshot(sample()));
  test('reject missing history before clearing data', () {
    expect(() => validateSnapshot(sample()..remove('history')),
        throwsFormatException);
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
}

import 'package:attendify/core/enums/lecture_type.dart';
import 'package:attendify/features/auth/providers/auth_provider.dart';
import 'package:attendify/features/schedule/services/ocr_timetable_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('sessionVisibleUid (FEAT-10)', () {
    test('only the session owner is exposed as signed in', () {
      expect(sessionVisibleUid('uid-a', 'uid-a'), isTrue);
      // A different account signing in must not be exposed under the old
      // session, and must not vanish: provider maps it to signed-out
      // until the session switch publishes the new owner.
      expect(sessionVisibleUid('uid-b', 'uid-a'), isFalse);
      expect(sessionVisibleUid('uid-a', null), isFalse);
      expect(sessionVisibleUid(null, 'uid-a'), isFalse);
      expect(sessionVisibleUid(null, null), isFalse);
    });
  });

  group('OcrTimetableService.dedupeEntries (FEAT2-32)', () {
    ParsedScheduleEntry entry({
      String endTime = '10:00',
      String? room,
      LectureType type = LectureType.lecture,
    }) => ParsedScheduleEntry(
      subjectName: 'DBMS',
      dayOfWeek: 1,
      startTime: '09:00',
      endTime: endTime,
      room: room,
      type: type,
    );

    test('parallel batches at the same start time survive', () {
      final result = OcrTimetableService.dedupeEntries([
        entry(room: 'Lab-1', type: LectureType.lab),
        entry(room: 'Lab-2', type: LectureType.lab),
        entry(endTime: '11:00'),
      ]);
      expect(result, hasLength(3));
    });

    test('exact duplicates collapse', () {
      final result = OcrTimetableService.dedupeEntries([
        entry(room: '104'),
        entry(room: '104'),
      ]);
      expect(result, hasLength(1));
    });
  });
}

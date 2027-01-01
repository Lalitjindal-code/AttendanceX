import 'package:attendify/core/utils/date_key.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('localDateKey', () {
    test('formats yyyy-MM-dd with zero padding', () {
      expect(localDateKey(DateTime(2026, 1, 5)), '2026-01-05');
      expect(localDateKey(DateTime(2026, 12, 31, 23, 59)), '2026-12-31');
    });

    test('UTC-midnight and local-midnight forms share one key', () {
      expect(
        localDateKey(DateTime.utc(2026, 1, 5)),
        localDateKey(DateTime(2026, 1, 5)),
      );
    });

    test('dateFromKey round-trips to local midnight', () {
      final date = dateFromKey('2026-02-28');
      expect(date, DateTime(2026, 2, 28));
      expect(date.isUtc, isFalse);
      expect(localDateKey(date), '2026-02-28');
    });

    test('invalid keys are rejected', () {
      for (final bad in [
        '2026-13-01',
        '2026-02-30',
        '2026-1-5',
        '05-01-2026',
        '',
        'not-a-date',
      ]) {
        expect(isValidDateKey(bad), isFalse, reason: bad);
        expect(() => dateFromKey(bad), throwsFormatException, reason: bad);
      }
      expect(isValidDateKey(null), isFalse);
      expect(isValidDateKey('2024-02-29'), isTrue);
    });
  });
}

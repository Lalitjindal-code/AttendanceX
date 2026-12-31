import '../core/utils/date_key.dart';
import 'collections/attendance_collection.dart';

/// Completes attendance identity for a restored/imported batch.
///
/// Rows that already carry a slotKey keep it. Legacy manual rows without
/// one receive the next free manual slot (`m0`, `m1`, ...) for their
/// subject + local date, in list order, so a second class that day stays
/// a separate record. Throws [FormatException] naming the identity when
/// two rows claim the same (subjectId, dateKey, slotKey) — restore must
/// fail with a clear error instead of a raw unique-index violation
/// halfway through the transaction.
void assignMissingAttendanceSlotKeys(List<Attendance> rows) {
  final taken = <String>{};
  for (final row in rows) {
    row.date = localCalendarDay(row.date);
    row.dateKey ??= localDateKey(row.date);
    row.slotKey ??= row.scheduleId != null ? 's${row.scheduleId}' : null;
    final slot = row.slotKey;
    if (slot != null) {
      final identity = '${row.subjectId}|${row.dateKey}|$slot';
      if (!taken.add(identity)) {
        throw FormatException(
          'Duplicate attendance record for subject ${row.subjectId} on '
          '${row.dateKey} (slot $slot).',
        );
      }
    }
  }
  for (final row in rows) {
    if (row.slotKey != null) continue;
    var n = 0;
    while (taken.contains('${row.subjectId}|${row.dateKey}|m$n')) {
      n++;
    }
    row.slotKey = 'm$n';
    taken.add('${row.subjectId}|${row.dateKey}|m$n');
  }
}

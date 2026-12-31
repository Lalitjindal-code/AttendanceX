/// Canonical local calendar-date identity: `yyyy-MM-dd`.
///
/// Attendance dates are date-only values, not instants. The key is built
/// from the year/month/day components exactly as written, with no timezone
/// conversion: a legacy UTC-midnight value for 5 Jan and a local-midnight
/// value for 5 Jan both produce `2026-01-05`, so the old UTC/local split
/// can no longer create two identities for one calendar day. Callers that
/// mean "today" pass a local [DateTime.now], whose components are the
/// local calendar date.
String localDateKey(DateTime date) {
  final y = date.year.toString().padLeft(4, '0');
  final m = date.month.toString().padLeft(2, '0');
  final d = date.day.toString().padLeft(2, '0');
  return '$y-$m-$d';
}

/// Local midnight of the calendar day [date] names (component-wise).
DateTime localCalendarDay(DateTime date) =>
    DateTime(date.year, date.month, date.day);

final _dateKeyPattern = RegExp(r'^\d{4}-\d{2}-\d{2}$');

/// Whether [key] is a well-formed, real `yyyy-MM-dd` calendar date.
bool isValidDateKey(String? key) {
  if (key == null || !_dateKeyPattern.hasMatch(key)) return false;
  final y = int.parse(key.substring(0, 4));
  final m = int.parse(key.substring(5, 7));
  final d = int.parse(key.substring(8, 10));
  if (m < 1 || m > 12 || d < 1 || d > 31) return false;
  final parsed = DateTime(y, m, d);
  return parsed.year == y && parsed.month == m && parsed.day == d;
}

/// Local midnight for a `yyyy-MM-dd` [key]. Throws [FormatException] for
/// anything that is not a real calendar date in that format.
DateTime dateFromKey(String key) {
  if (!isValidDateKey(key)) {
    throw FormatException('Invalid date key "$key" (expected yyyy-MM-dd)');
  }
  return DateTime(
    int.parse(key.substring(0, 4)),
    int.parse(key.substring(5, 7)),
    int.parse(key.substring(8, 10)),
  );
}

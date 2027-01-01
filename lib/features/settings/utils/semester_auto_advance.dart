import '../../college/utils/sati_email_parser.dart';

/// Pure logic for determining whether the app should gently suggest
/// advancing to a newer semester.
///
/// Never switches automatically — the caller shows a dialog with
/// `[Switch]` and `[Abhi nahi]` (snoozes 7 days).
abstract final class SemesterAutoAdvance {
  static const Duration snoozeDuration = Duration(days: 7);

  static final RegExp _semNumberPattern = RegExp(
    r'\b([1-8])(?:st|nd|rd|th)?\b',
    caseSensitive: false,
  );

  /// Parses a 1..8 semester number out of a semester label such as
  /// `"3rd Semester"` or `"Semester 4"`. Returns `null` if none found.
  static int? parseSemesterNumber(String? name) {
    if (name == null) return null;
    final match = _semNumberPattern.firstMatch(name);
    if (match == null) return null;
    return int.tryParse(match.group(1)!);
  }

  /// Computes the expected current semester (1..8).
  ///
  /// Uses the SATI graduation-year formula when [batchYear] is known:
  /// `admission = 2000 + batchYear - 4`
  /// `semester = (year - admission) * 2 + (month >= 7 ? 1 : 0)` (clamped 1..8).
  ///
  /// If no batch year is available, derives from [currentSemesterNumber] +
  /// [semesterStartDate] when present (advancing once per 6-month term
  /// boundary). Returns `null` when insufficient info is available.
  static int? computeExpectedSemester({
    int? batchYear,
    int? currentSemesterNumber,
    DateTime? semesterStartDate,
    DateTime? now,
  }) {
    final ref = now ?? DateTime.now();
    if (batchYear != null) {
      return SatiEmailParser.semesterFromBatch(batchYear, now: ref);
    }
    if (currentSemesterNumber == null || semesterStartDate == null) {
      return null;
    }
    final current = currentSemesterNumber.clamp(1, 8);
    // Count how many Jan/Jul term boundaries passed since semesterStartDate.
    int termIndex(DateTime d) => d.year * 2 + (d.month >= 7 ? 1 : 0);
    final diff = termIndex(ref) - termIndex(semesterStartDate);
    if (diff <= 0) return current;
    return (current + diff).clamp(1, 8);
  }

  /// Returns `true` when the prompt should be displayed.
  static bool shouldPrompt({
    required int? currentSemester,
    required int? expectedSemester,
    DateTime? snoozeUntil,
    DateTime? now,
  }) {
    if (currentSemester == null || expectedSemester == null) return false;
    if (expectedSemester <= currentSemester) return false;
    final ref = now ?? DateTime.now();
    if (snoozeUntil != null && ref.isBefore(snoozeUntil)) return false;
    return true;
  }

  static DateTime nextSnoozeUntil({DateTime? now}) =>
      (now ?? DateTime.now()).add(snoozeDuration);
}

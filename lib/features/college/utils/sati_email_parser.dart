/// Utilities for detecting SATI college emails (`@satiengg.in`),
/// parsing enrollment details from the local part, and computing the
/// current semester number from a batch year.
class SatiEmailInfo {
  const SatiEmailInfo({
    required this.email,
    required this.isCollegeEmail,
    this.batchYear,
    this.branchCode,
    this.branchName,
    this.rollNumber,
    this.semester,
  });

  final String email;
  final bool isCollegeEmail;
  final int? batchYear;
  final String? branchCode;
  final String? branchName;
  final String? rollNumber;
  final int? semester;

  bool get hasParsedDetails => branchName != null && semester != null;
}

abstract final class SatiEmailParser {
  static const String collegeDomain = 'satiengg.in';

  static final RegExp _localPartPattern = RegExp(
    r'^([a-z]+)(\d{2})([a-z]+)(\d{3})$',
  );

  /// Canonical 12 SATI engineering branches.
  static const List<String> canonicalBranches = [
    'AI & Data Science',
    'AI & ML',
    'Computer Science',
    'Information Technology',
    'CSE (IoT)',
    'CSE (Blockchain)',
    'Cyber Security',
    'Electronics & Communication',
    'Electrical',
    'Mechanical',
    'Civil',
    'Electronics & Instrumentation',
  ];

  /// Maps both email branch codes and enrollment codes (lowercased) to
  /// their canonical branch display names.
  static const Map<String, String> branchCodeMap = {
    'aiads': 'AI & Data Science',
    'ai': 'AI & Data Science',
    'aiml': 'AI & ML',
    'al': 'AI & ML',
    'cs': 'Computer Science',
    'cse': 'Computer Science',
    'it': 'Information Technology',
    'io': 'CSE (IoT)',
    'bc': 'CSE (Blockchain)',
    'cy': 'Cyber Security',
    'ec': 'Electronics & Communication',
    'ece': 'Electronics & Communication',
    'ee': 'Electrical',
    'me': 'Mechanical',
    'ce': 'Civil',
    'ei': 'Electronics & Instrumentation',
  };

  /// Returns true when [email] ends with `@satiengg.in` (case-insensitive).
  static bool isCollegeEmail(String? email) {
    if (email == null) return false;
    final trimmed = email.trim().toLowerCase();
    final at = trimmed.lastIndexOf('@');
    if (at <= 0 || at == trimmed.length - 1) return false;
    return trimmed.substring(at + 1) == collegeDomain;
  }

  /// Computes the 1..8 semester index from a 2-digit graduation [batchYear].
  ///
  /// Example: batch `29` → admission `2025`:
  /// - July 2026 → `(2026 - 2025) * 2 + 1 = 3`
  /// - January 2027 → `(2027 - 2025) * 2 + 0 = 4`
  static int semesterFromBatch(int batchYear, {DateTime? now}) {
    final ref = now ?? DateTime.now();
    final admission = 2000 + batchYear - 4;
    final sem = (ref.year - admission) * 2 + (ref.month >= 7 ? 1 : 0);
    return sem.clamp(1, 8);
  }

  /// Formats a 1..8 semester number into the app's ordinal label.
  static String semesterLabel(int semester) {
    final s = semester.clamp(1, 8);
    final suffix = switch (s) {
      1 => 'st',
      2 => 'nd',
      3 => 'rd',
      _ => 'th',
    };
    return '$s$suffix Semester';
  }

  /// Parses [email] for SATI domain and optional branch/semester metadata.
  ///
  /// Non-college emails return `isCollegeEmail: false`.
  /// College emails with malformed local parts or unknown branch codes still
  /// return `isCollegeEmail: true` with `hasParsedDetails == false`.
  static SatiEmailInfo parse(String? email, {DateTime? now}) {
    final trimmed = email?.trim() ?? '';
    if (!isCollegeEmail(trimmed)) {
      return SatiEmailInfo(email: trimmed, isCollegeEmail: false);
    }

    final lower = trimmed.toLowerCase();
    final local = lower.substring(0, lower.lastIndexOf('@'));
    final match = _localPartPattern.firstMatch(local);
    if (match == null) {
      return SatiEmailInfo(email: trimmed, isCollegeEmail: true);
    }

    final batch = int.parse(match.group(2)!);
    final code = match.group(3)!;
    final roll = match.group(4)!;
    final branch = branchCodeMap[code];
    final semester = branch == null ? null : semesterFromBatch(batch, now: now);

    return SatiEmailInfo(
      email: trimmed,
      isCollegeEmail: true,
      batchYear: batch,
      branchCode: code,
      branchName: branch,
      rollNumber: roll,
      semester: semester,
    );
  }
}

import 'package:flutter/material.dart';
import '../enums/attendance_status.dart';

/// Semantic color tokens for attendance status, risk levels, and task priority.
///
/// Separate **ink** (foreground text/icon) and **container** (tinted fill)
/// tokens ensure Light, Dark, and AMOLED status badges pass WCAG 2.2 AA
/// (≥ 4.5:1) normal-text contrast.
abstract final class AppColors {
  AppColors._();

  // ── Attendance Status — Base / Solid ────────────────────────────────────────

  /// Present — Deep Forest Green (AMOLED-tuned in dark).
  static const Color present = Color(0xFF14532D);
  static const Color presentDark = Color(0xFF2FB97B);
  static const Color presentContainer = Color(0xFFE3F1E7);
  static const Color presentContainerDark = Color(0xFF0D1F15);

  /// Absent — Deep Crimson Red (AMOLED-tuned in dark).
  static const Color absent = Color(0xFF991B1B);
  static const Color absentDark = Color(0xFFE05252);
  static const Color absentContainer = Color(0xFFFCE8E8);
  static const Color absentContainerDark = Color(0xFF220F10);

  /// Medical — Warm Ochre.
  static const Color medical = Color(0xFF9A5100);
  static const Color medicalDark = Color(0xFFF6C26B);
  static const Color medicalContainer = Color(0xFFFDF2E0);
  static const Color medicalContainerDark = Color(0xFF2B2214);

  /// GT / Duty Leave — Steel Cobalt.
  static const Color gt = Color(0xFF1D4ED8);
  static const Color gtDark = Color(0xFF8AB4F8);
  static const Color gtContainer = Color(0xFFEAF1FD);
  static const Color gtContainerDark = Color(0xFF162235);

  /// Holiday — Neutral Slate (distinct from brand primary).
  static const Color holiday = Color(0xFF4B5563);
  static const Color holidayDark = Color(0xFFB7BFC6);
  static const Color holidayContainer = Color(0xFFECEEF0);
  static const Color holidayContainerDark = Color(0xFF1F2427);

  /// Exam — Espresso Clay (distinct from ochre Medical).
  static const Color exam = Color(0xFF7C3A0B);
  static const Color examDark = Color(0xFFE3B08E);
  static const Color examContainer = Color(0xFFF9EFE6);
  static const Color examContainerDark = Color(0xFF2A1F18);

  /// Pending / Unmarked — Muted Slate.
  static const Color pending = Color(0xFF4D5550);
  static const Color pendingDark = Color(0xFFAAB3AD);
  static const Color pendingContainer = Color(0xFFEDEFEC);
  static const Color pendingContainerDark = Color(0xFF1F2421);

  /// Returns the AA-contrast foreground ink color for [status].
  static Color statusInk(AttendanceStatus status, Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    return switch (status) {
      AttendanceStatus.present => isDark ? presentDark : present,
      AttendanceStatus.absent => isDark ? absentDark : absent,
      AttendanceStatus.medical => isDark ? medicalDark : medical,
      AttendanceStatus.gt => isDark ? gtDark : gt,
      AttendanceStatus.holiday => isDark ? holidayDark : holiday,
      AttendanceStatus.exam => isDark ? examDark : exam,
      AttendanceStatus.pending => isDark ? pendingDark : pending,
    };
  }

  /// Returns the tinted container fill color for [status].
  static Color statusContainer(AttendanceStatus status, Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    return switch (status) {
      AttendanceStatus.present =>
        isDark ? presentContainerDark : presentContainer,
      AttendanceStatus.absent => isDark ? absentContainerDark : absentContainer,
      AttendanceStatus.medical =>
        isDark ? medicalContainerDark : medicalContainer,
      AttendanceStatus.gt => isDark ? gtContainerDark : gtContainer,
      AttendanceStatus.holiday =>
        isDark ? holidayContainerDark : holidayContainer,
      AttendanceStatus.exam => isDark ? examContainerDark : examContainer,
      AttendanceStatus.pending =>
        isDark ? pendingContainerDark : pendingContainer,
    };
  }

  // ── Risk Levels ─────────────────────────────────────────────────────────────

  /// Attendance at or above target goal.
  static const Color safe = present;
  static const Color safeDark = presentDark;

  /// Attendance below goal / approaching minimum threshold.
  static const Color atRisk = medical;
  static const Color atRiskDark = medicalDark;

  /// Attendance below critical threshold.
  static const Color danger = absent;
  static const Color dangerDark = absentDark;

  // ── Task Priority ───────────────────────────────────────────────────────────

  static const Color taskCritical = absent;
  static const Color taskHigh = Color(0xFFB4532A);
  static const Color taskMedium = gt;
  static const Color taskLow = present;

  // ── Hero surfaces ─────────────────────────────────────────────────────────

  /// Shared hero/header gradient (single token; do not hardcode per screen).
  static const Color heroGradientStart = Color(0xFF142954);
  static const Color heroGradientEnd = Color(0xFF454593);
  static const LinearGradient heroGradient = LinearGradient(
    colors: [heroGradientStart, heroGradientEnd],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );
}

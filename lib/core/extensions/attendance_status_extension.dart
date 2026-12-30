import 'package:flutter/material.dart';
import '../constants/app_colors.dart';
import '../constants/app_icons.dart';
import '../enums/attendance_status.dart';

extension AttendanceStatusUI on AttendanceStatus {
  /// Default light-mode ink color (use [inkColor] for brightness-aware rendering).
  Color get color => AppColors.statusInk(this, Brightness.light);

  /// Brightness-aware AA-contrast foreground ink color.
  Color inkColor(Brightness brightness) =>
      AppColors.statusInk(this, brightness);

  /// Brightness-aware tinted container color.
  Color containerColor(Brightness brightness) =>
      AppColors.statusContainer(this, brightness);

  IconData get icon {
    switch (this) {
      case AttendanceStatus.present:
        return AppIcons.present;
      case AttendanceStatus.absent:
        return AppIcons.absent;
      case AttendanceStatus.medical:
        return AppIcons.medical;
      case AttendanceStatus.gt:
        return AppIcons.gt;
      case AttendanceStatus.holiday:
        return AppIcons.holiday;
      case AttendanceStatus.exam:
        return AppIcons.exam;
      case AttendanceStatus.pending:
        return AppIcons.pending;
    }
  }

  String get displayName {
    switch (this) {
      case AttendanceStatus.present:
        return 'Present';
      case AttendanceStatus.absent:
        return 'Absent';
      case AttendanceStatus.medical:
        return 'Medical';
      case AttendanceStatus.gt:
        return 'GT';
      case AttendanceStatus.holiday:
        return 'Holiday';
      case AttendanceStatus.exam:
        return 'Exam';
      case AttendanceStatus.pending:
        return 'Pending';
    }
  }
}

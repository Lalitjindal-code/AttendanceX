/// Pure policy helper for the 30-day / 7-day backup auto-reminder.
abstract final class BackupReminderPolicy {
  static const Duration intervalAfterBackup = Duration(days: 30);
  static const Duration initialGracePeriod = Duration(days: 7);
  static const Duration snoozeDuration = Duration(days: 7);

  static const String reminderMessage = 'Backup le lo — data surakshit rahega';

  /// Returns `true` when the user should be reminded to export a backup.
  ///
  /// - Respects [snoozeUntil] if in the future.
  /// - If [lastBackupDate] is known: due when strictly more than 30 days ago.
  /// - If never backed up: due after 7 days since [firstSeenAt].
  static bool isDue({
    DateTime? lastBackupDate,
    DateTime? firstSeenAt,
    DateTime? snoozeUntil,
    DateTime? now,
  }) {
    final ref = now ?? DateTime.now();
    if (snoozeUntil != null && ref.isBefore(snoozeUntil)) return false;
    if (lastBackupDate != null) {
      return ref.difference(lastBackupDate) > intervalAfterBackup;
    }
    if (firstSeenAt != null) {
      return ref.difference(firstSeenAt) >= initialGracePeriod;
    }
    return false;
  }

  static DateTime nextSnoozeUntil({DateTime? now}) =>
      (now ?? DateTime.now()).add(snoozeDuration);
}

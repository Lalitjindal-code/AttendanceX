import 'dart:convert';
import 'package:attendify/core/models/scheduled_notification.dart';

class ReminderPayload {
  const ReminderPayload(this.type, this.when);
  final String type;
  final DateTime? when;

  static String encode(ScheduledNotification n, {String? timeZone}) =>
      jsonEncode({
        'fireAt': n.scheduledDate.millisecondsSinceEpoch,
        'tz': ?timeZone,
        'source': n.payload,
      });
  static ReminderPayload read(String? raw) {
    DateTime? when;
    try {
      Object? data = raw;
      if (raw != null && raw.startsWith('{')) {
        data = jsonDecode(raw);
        if (data is Map && data['fireAt'] is int) {
          when = DateTime.fromMillisecondsSinceEpoch(data['fireAt']);
          data = data['source'];
          if (data is String && data.startsWith('{')) {
            data = jsonDecode(data);
          }
        }
      }
      if (data is String && data.startsWith('task_')) {
        return ReminderPayload('Planner', when);
      }
      if (data is Map && data['type'] == 'lecture') {
        return ReminderPayload('Class', when);
      }
      if (data is Map && data['type'] == 'daily_reminder') {
        return ReminderPayload('Attendance', when);
      }
    } on FormatException {
      /* Older requests can contain plain text. */
    } on RangeError {
      return const ReminderPayload('Other', null);
    }
    return ReminderPayload('Other', when);
  }
}

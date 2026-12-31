import 'package:attendify/features/notifications/models/reminder_payload.dart';
import 'package:attendify/features/notifications/models/scheduled_notification.dart';
import 'package:attendify/services/widget_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('widget percent does not round up to an unmet goal', () {
    expect(WidgetService.percentText(74.96, 75), '74.9');
    expect(WidgetService.percentText(75.04, 75), '75.0');
    expect(WidgetService.percentText(80.26, 75), '80.3');
  });

  test('reminder payload carries timezone for drift detection', () {
    final encoded = ReminderPayload.encode(
      ScheduledNotification(
        id: 1,
        title: 'Class',
        body: 'Soon',
        scheduledDate: DateTime(2026, 1, 1, 9),
        payload: 'task_1',
      ),
      timeZone: 'Asia/Kolkata',
    );
    expect(encoded, contains('Asia/Kolkata'));
    expect(ReminderPayload.read(encoded).type, 'Planner');
  });
}

import '../features/notifications/models/reminder_payload.dart';
import 'package:attendify/features/notifications/models/scheduled_notification.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;
import 'package:flutter_timezone/flutter_timezone.dart';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';

class NotificationService {
  static NotificationService _instance = NotificationService._internal();
  static NotificationService get instance => _instance;

  @visibleForTesting
  static void setInstanceForTesting(NotificationService testInstance) {
    _instance = testInstance;
  }

  factory NotificationService() {
    return instance;
  }

  NotificationService._internal();

  final FlutterLocalNotificationsPlugin _flutterLocalNotificationsPlugin =
      FlutterLocalNotificationsPlugin();
  bool _isInitialized = false;
  String? _timeZoneName;
  Future<void> _syncTail = Future.value();
  ReminderPayload? _pendingLaunchPayload;

  /// Optional handler invoked when the user taps a local notification.
  void Function(ReminderPayload payload)? onNotificationTap;

  Future<void> _refreshTimeZone() async {
    tz.initializeTimeZones();
    try {
      final String currentTimeZone =
          (await FlutterTimezone.getLocalTimezone()).identifier;
      tz.setLocalLocation(tz.getLocation(currentTimeZone));
      _timeZoneName = currentTimeZone;
    } catch (_) {
      // Keep the previous zone if known; UTC only as a last resort.
      if (_timeZoneName == null) {
        tz.setLocalLocation(tz.UTC);
        _timeZoneName = 'UTC';
      }
      debugPrint('Notification timezone unavailable; using $_timeZoneName');
    }
  }

  Future<void> init() async {
    await _refreshTimeZone();
    if (_isInitialized) {
      _deliverPendingLaunch();
      return;
    }

    const AndroidInitializationSettings initializationSettingsAndroid =
        AndroidInitializationSettings('@mipmap/ic_launcher');

    const DarwinInitializationSettings initializationSettingsDarwin =
        DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        );

    const InitializationSettings initializationSettings =
        InitializationSettings(
          android: initializationSettingsAndroid,
          iOS: initializationSettingsDarwin,
        );

    await _flutterLocalNotificationsPlugin.initialize(
      initializationSettings,
      onDidReceiveNotificationResponse:
          (NotificationResponse notificationResponse) {
            final payload = ReminderPayload.read(notificationResponse.payload);
            final handler = onNotificationTap;
            if (handler == null) {
              _pendingLaunchPayload = payload;
              return;
            }
            handler(payload);
          },
    );
    final launch = await _flutterLocalNotificationsPlugin
        .getNotificationAppLaunchDetails();
    if (launch?.didNotificationLaunchApp == true) {
      _pendingLaunchPayload = ReminderPayload.read(
        launch?.notificationResponse?.payload,
      );
    }
    _isInitialized = true;
    _deliverPendingLaunch();
  }

  void _deliverPendingLaunch() {
    final payload = _pendingLaunchPayload;
    final handler = onNotificationTap;
    if (payload == null || handler == null) return;
    _pendingLaunchPayload = null;
    handler(payload);
  }

  /// Call after the router is ready so a cold-start tap is not dropped.
  void deliverPendingLaunch() => _deliverPendingLaunch();

  Future<bool?> requestPermissions() async {
    if (kIsWeb) return false;
    if (Platform.isIOS) {
      return await _flutterLocalNotificationsPlugin
          .resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin
          >()
          ?.requestPermissions(alert: true, badge: true, sound: true);
    } else if (Platform.isAndroid) {
      final AndroidFlutterLocalNotificationsPlugin? androidImplementation =
          _flutterLocalNotificationsPlugin
              .resolvePlatformSpecificImplementation<
                AndroidFlutterLocalNotificationsPlugin
              >();

      final notificationsGranted = await androidImplementation
          ?.requestNotificationsPermission();
      if (notificationsGranted == true) {
        await androidImplementation?.requestExactAlarmsPermission();
      }

      return notificationsGranted;
    }
    return false;
  }

  /// Synchronizes currently scheduled notifications with [desiredNotifications].
  /// Cancels obsolete notifications and schedules new ones.
  Future<void> syncNotifications(
    List<ScheduledNotification> desiredNotifications,
  ) {
    final run = _syncTail.then(
      (_) => _syncNotificationsNow(desiredNotifications),
    );
    _syncTail = run.catchError((_) {});
    return run;
  }

  Future<void> _syncNotificationsNow(
    List<ScheduledNotification> desiredNotifications,
  ) async {
    await init();

    final List<PendingNotificationRequest> pendingNotifications =
        await _flutterLocalNotificationsPlugin.pendingNotificationRequests();

    final desiredMap = {for (var n in desiredNotifications) n.id: n};
    final pendingMap = {for (var p in pendingNotifications) p.id: p};

    // 1. Cancel obsolete notifications. One failing cancel must not
    // abort scheduling the desired set.
    for (final pendingId in pendingMap.keys) {
      if (!desiredMap.containsKey(pendingId)) {
        try {
          await _flutterLocalNotificationsPlugin.cancel(pendingId);
        } catch (_) {
          continue;
        }
      }
    }

    // Pending requests expose no fire date. Persist it in the payload so
    // changing only the alert time also replaces the scheduled request.
    for (final desired in desiredMap.values) {
      // One stale/invalid item must not abort the whole sync.
      if (!desired.scheduledDate.isAfter(DateTime.now()) ||
          desired.id < 0 ||
          desired.id > 2147483647) {
        continue;
      }
      final pending = pendingMap[desired.id];
      final payload = ReminderPayload.encode(desired, timeZone: _timeZoneName);
      if (pending == null ||
          pending.title != desired.title ||
          pending.body != desired.body ||
          pending.payload != payload) {
        final tzDate = tz.TZDateTime.from(desired.scheduledDate, tz.local);

        try {
          await _flutterLocalNotificationsPlugin.zonedSchedule(
            desired.id,
            desired.title,
            desired.body,
            tzDate,
            const NotificationDetails(
              android: AndroidNotificationDetails(
                'Attendify_channel',
                'Reminders',
                channelDescription: 'Lecture and attendance reminders',
                importance: Importance.high,
                priority: Priority.high,
              ),
              iOS: DarwinNotificationDetails(
                presentAlert: true,
                presentBadge: true,
                presentSound: true,
              ),
            ),
            androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
            uiLocalNotificationDateInterpretation:
                UILocalNotificationDateInterpretation.absoluteTime,
            payload: payload,
          );
        } catch (e) {
          // Fallback to inexact if exact alarm permission is denied.
          // If that also fails, skip this item and keep scheduling the rest.
          try {
            await _flutterLocalNotificationsPlugin.zonedSchedule(
              desired.id,
              desired.title,
              desired.body,
              tzDate,
              const NotificationDetails(
                android: AndroidNotificationDetails(
                  'Attendify_channel',
                  'Reminders',
                  channelDescription: 'Lecture and attendance reminders',
                  importance: Importance.high,
                  priority: Priority.high,
                ),
                iOS: DarwinNotificationDetails(
                  presentAlert: true,
                  presentBadge: true,
                  presentSound: true,
                ),
              ),
              androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
              uiLocalNotificationDateInterpretation:
                  UILocalNotificationDateInterpretation.absoluteTime,
              payload: payload,
            );
          } catch (_) {
            continue;
          }
        }
      }
    }
  }

  /// Returns a list of currently pending notifications.
  Future<List<PendingNotificationRequest>> getPendingNotifications() async {
    if (!_isInitialized) await init();
    return await _flutterLocalNotificationsPlugin.pendingNotificationRequests();
  }

  /// Cancels a specific pending notification by ID.
  Future<void> cancelNotification(int id) async {
    if (!_isInitialized) await init();
    await _flutterLocalNotificationsPlugin.cancel(id);
  }

  /// Cancels all pending and active notifications.
  Future<void> cancelAllNotifications() async {
    if (!_isInitialized) await init();
    await _flutterLocalNotificationsPlugin.cancelAll();
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:attendify/features/auth/providers/auth_provider.dart';
import 'package:attendify/features/auth/screens/login_screen.dart';
import 'package:attendify/features/profile/screens/profile_screen.dart';
import 'package:attendify/features/profile/providers/active_profile_provider.dart';
import 'package:attendify/features/settings/providers/semester_provider.dart';
import 'package:attendify/features/settings/providers/settings_provider.dart';
import 'package:attendify/features/settings/models/app_settings.dart';
import 'package:attendify/features/subjects/providers/subject_providers.dart';
import 'package:attendify/database/collections/subject_collection.dart';
import 'package:attendify/database/collections/semester_collection.dart';
import 'package:attendify/database/collections/profile_collection.dart';
import 'package:attendify/features/notifications/screens/notifications_screen.dart';
import 'package:attendify/features/notifications/screens/notification_manager_screen.dart';
import 'package:attendify/features/notifications/models/scheduled_notification.dart';
import 'package:attendify/features/notifications/models/reminder_payload.dart';
import 'package:attendify/services/notification_service.dart';
import '../helpers/calendar_settings_preview.dart';

class _Auth extends AuthService {
  _Auth() : super(null, null);
  int calls = 0;
  String? entered;
  @override
  Future<MockUserCredential> signInWithEmailPassword(
    String email,
    String password,
  ) async {
    calls++;
    entered = password;
    return MockUserCredential(MockUser());
  }
}

class _Term extends SemesterState {
  @override
  Semester build() => Semester()
    ..name = '4th Semester'
    ..startDate = DateTime(2026);
}

class _Preferences extends Settings {
  @override
  AppSettings build() => const AppSettings(
    dailyReminderTime: '20:30',
    enabledTaskTypes: ['assignment', 'quiz', 'practical', 'labFile', 'project'],
  );
  @override
  Future<void> updateNotificationsEnabled(bool value) async {
    state = state.copyWith(notificationsEnabled: value);
  }
}

class _Queue implements NotificationService {
  final rows = [
    for (final (i, name, body, type) in [
      (
        20,
        'Missed attendance',
        '2 classes need your attention.',
        '{"type":"daily_reminder"}',
      ),
      (
        9,
        'Database Systems',
        'Starts at 09:30 in Room 205',
        '{"type":"lecture"}',
      ),
      (13, 'Project reminder', 'Submit the prototype by 14:00.', 'task_3'),
    ])
      PendingNotificationRequest(
        i,
        name,
        body,
        ReminderPayload.encode(
          ScheduledNotification(
            id: i,
            title: name,
            body: body,
            scheduledDate: DateTime(2027, 1, 15, i),
            payload: type,
          ),
        ),
      ),
  ];
  @override
  Future<List<PendingNotificationRequest>> getPendingNotifications() async =>
      rows;
  @override
  Future<void> cancelNotification(int id) async {
    rows.removeWhere((e) => e.id == id);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets('Login validates locally and preserves password spaces', (
    tester,
  ) async {
    final auth = _Auth();
    await tester.pumpWidget(
      const MaterialApp(key: ValueKey('precache'), home: Scaffold()),
    );
    final context = tester.element(find.byType(Scaffold));
    await tester.runAsync(() async {
      await Future.wait([
        precacheImage(
          ResizeImage.resizeIfNeeded(
            144,
            null,
            const AssetImage('assets/images/app_logo.png'),
          ),
          context,
        ),
        precacheImage(
          const AssetImage('assets/icons/google_logo.png'),
          context,
        ),
      ]);
    });
    await checkView(
      tester,
      'Login',
      ProviderScope(
        overrides: [
          authProvider.overrideWithValue(auth),
          localLoginDemoProvider.overrideWithValue(false),
        ],
        child: const LoginScreen(),
      ),
    );
    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle();
    expect(auth.calls, 0);
    expect(find.text('Enter a valid email address.'), findsOneWidget);
    await tester.enterText(
      find.byType(TextFormField).first,
      'demo@example.org',
    );
    await tester.enterText(find.byType(TextFormField).last, ' sample ');
    await tester.tap(find.byTooltip('Show password'));
    await tester.pump();
    expect(find.byTooltip('Hide password'), findsOneWidget);
    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle();
    expect(auth.entered, ' sample ');
  });
  testWidgets('Profile uses the active term and rejects empty names', (
    tester,
  ) async {
    await checkView(
      tester,
      'Profile',
      ProviderScope(
        overrides: [
          authStateProvider.overrideWith(
            (_) => Stream.value(MockUser(email: 'student@example.org')),
          ),
          semesterStateProvider.overrideWith(() => _Term()),
          activeProfileStreamProvider.overrideWith(
            (_) => Stream.value(
              Profile()
                ..name = 'Aarav Sharma'
                ..branch = 'CSE A'
                ..currentSemester = 'Old term',
            ),
          ),
        ],
        child: const ProfileScreen(),
      ),
    );
    expect(find.text('4th Semester'), findsOneWidget);
    expect(find.text('Not verified'), findsOneWidget);
    expect(find.text('Account ID'), findsNothing);
    await tester.tap(find.text('Branch'));
    await tester.pumpAndSettle();
    expect(find.text('Select Branch'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'AIML');
    await tester.pumpAndSettle();
    expect(find.widgetWithText(ListTile, 'AIML'), findsOneWidget);
    expect(
      find.widgetWithText(ListTile, 'ME (Mechanical Engineering)'),
      findsNothing,
    );
    Navigator.of(tester.element(find.text('Select Branch'))).pop();
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Edit profile'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '  ');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('Enter your name.'), findsOneWidget);
  });
  testWidgets('Reminder list ordered, filtered and cancelled', (tester) async {
    final old = NotificationService.instance;
    final queue = _Queue();
    NotificationService.setInstanceForTesting(queue);
    addTearDown(() => NotificationService.setInstanceForTesting(old));
    await checkView(tester, 'Notifications', const NotificationsScreen());
    expect(
      tester.getTopLeft(find.text('Database Systems')).dy,
      lessThan(tester.getTopLeft(find.text('Project reminder')).dy),
    );
    await tester.tap(find.text('Planner'));
    await tester.pumpAndSettle();
    expect(find.text('Database Systems'), findsNothing);
    await tester.tap(find.byTooltip('Cancel reminder'));
    await tester.pumpAndSettle();
    expect(queue.rows.length, 3);
    await tester.tap(find.text('Remove'));
    await tester.pumpAndSettle();
    expect(queue.rows.length, 2);
    expect(find.text('Project reminder'), findsNothing);
  });
  testWidgets('Master switch disables daily check', (tester) async {
    await checkView(
      tester,
      'Reminder-settings',
      ProviderScope(
        overrides: [
          settingsProvider.overrideWith(() => _Preferences()),
          subjectsProvider.overrideWith(
            (_) => Stream.value([
              Subject()
                ..id = 1
                ..name = 'Database Systems',
              Subject()
                ..id = 2
                ..name = 'Computer Networks',
            ]),
          ),
        ],
        child: const NotificationManagerScreen(),
      ),
    );
    await tester.tap(find.byType(Switch).first);
    await tester.pumpAndSettle();
    expect(find.text('Reminders off'), findsOneWidget);
    expect(
      tester
          .widget<SwitchListTile>(find.byType(SwitchListTile).first)
          .onChanged,
      isNull,
    );
  });
}

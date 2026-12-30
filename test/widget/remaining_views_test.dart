import 'package:attendify/features/subjects/widgets/attendance_history.dart';
import 'package:attendify/features/backup/screens/backup_restore_screen.dart';
import 'package:attendify/features/backup/providers/backup_provider.dart';
import 'package:attendify/features/auth/screens/signup_screen.dart';
import 'package:attendify/features/auth/screens/login_screen.dart';
import 'package:attendify/features/onboarding/widgets/onboarding_page.dart';
import 'package:attendify/features/college/screens/college_zone_screen.dart';
import 'package:attendify/features/schedule/screens/request_timetable_screen.dart';
import 'package:attendify/features/settings/models/app_settings.dart';
import 'package:attendify/features/settings/providers/settings_provider.dart';
import 'package:attendify/database/collections/attendance_history_collection.dart';
import 'package:attendify/core/enums/attendance_status.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../helpers/calendar_settings_preview.dart';

class _Settings extends Settings {
  @override
  AppSettings build() => const AppSettings();
}

class _Backup extends BackupController {
  @override
  double? build() => null;
}

void main() {
  testWidgets('History filters changes by new status', (tester) async {
    await checkView(
      tester,
      'History',
      ProviderScope(
        overrides: [
          subjectHistoryProvider((1, 2)).overrideWith(
            (_) => Stream.value([
              for (final day in [4, 5, 7])
                AttendanceHistory()
                  ..date = DateTime(2026, 11, day)
                  ..changedAt = DateTime(2026, 11, day, 14, 45)
                  ..newStatus = day == 5
                      ? AttendanceStatus.absent
                      : AttendanceStatus.present,
            ]),
          ),
        ],
        child: const AttendanceHistoryView(
          subjectId: 2,
          semesterId: 1,
          subjectName: 'Computer Networks',
        ),
      ),
    );
    await tester.tap(find.text('Absent'));
    await tester.pumpAndSettle();
    expect(find.text('Pending → Absent'), findsOneWidget);
    expect(find.text('Pending → Present'), findsNothing);
  });
  testWidgets('Backup is honest before first export', (tester) async {
    await checkView(
      tester,
      'Backup',
      ProviderScope(
        overrides: [
          settingsProvider.overrideWith(_Settings.new),
          backupControllerProvider.overrideWith(_Backup.new),
        ],
        child: const BackupRestoreScreen(),
      ),
    );
    expect(find.text('No backup recorded'), findsOneWidget);
  });
  testWidgets('Sign up checks confirmation before connecting', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(key: ValueKey('preload'), home: Scaffold()),
    );
    final context = tester.element(find.byType(Scaffold));
    await tester.runAsync(
      () => precacheImage(
        const AssetImage('assets/icons/google_logo.png'),
        context,
      ),
    );
    await checkView(
      tester,
      'Signup',
      ProviderScope(
        overrides: [localLoginDemoProvider.overrideWithValue(false)],
        child: const SignupScreen(),
      ),
    );
    await tester.enterText(
      find.byType(TextFormField).first,
      'demo@example.com',
    );
    await tester.enterText(find.byType(TextFormField).at(1), 'sample');
    await tester.enterText(find.byType(TextFormField).last, 'sample ');
    await tester.tap(find.text('Create account'));
    await tester.pumpAndSettle();
    expect(find.text('Passwords do not match.'), findsOneWidget);
  });
  testWidgets('Browse semester and branches', (tester) async {
    await checkView(
      tester,
      'College',
      const ProviderScope(child: CollegeZoneScreen()),
    );
    await tester.tap(find.text('Semester 1'));
    await tester.pumpAndSettle();
    expect(find.text('Choose your branch'), findsOneWidget);
  });
  testWidgets('Request screen handles long branch names', (tester) async {
    await checkView(
      tester,
      'Request',
      const ProviderScope(
        child: RequestTimetableScreen(
          branch: 'Electronics and Communication',
          semester: '4',
        ),
      ),
    );
  });
  testWidgets('Welcome and goal screens', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(key: ValueKey('assets'), home: Scaffold()),
    );
    final c = tester.element(find.byType(Scaffold));
    await tester.runAsync(
      () => precacheImage(
        ResizeImage.resizeIfNeeded(
          220,
          null,
          const AssetImage('assets/images/app_logo.png'),
        ),
        c,
      ),
    );
    await checkView(
      tester,
      'Welcome',
      Scaffold(body: OnboardingPage(goal: 75, onNext: () {})),
    );
  });
}

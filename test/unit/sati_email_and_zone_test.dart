import 'dart:io';

import 'package:attendify/database/collections/academic_task_collection.dart';
import 'package:attendify/database/collections/attendance_collection.dart';
import 'package:attendify/database/collections/attendance_history_collection.dart';
import 'package:attendify/database/collections/profile_collection.dart';
import 'package:attendify/database/collections/schedule_collection.dart';
import 'package:attendify/database/collections/semester_collection.dart';
import 'package:attendify/database/collections/subject_collection.dart';
import 'package:attendify/database/database_providers.dart';
import 'package:attendify/features/auth/screens/login_screen.dart';
import 'package:attendify/features/auth/screens/signup_screen.dart';
import 'package:attendify/features/college/utils/sati_email_parser.dart';
import 'package:attendify/features/college/widgets/branch_semester_picker.dart';
import 'package:attendify/features/college/widgets/sati_zone_badge.dart';
import 'package:attendify/features/settings/providers/settings_provider.dart';
import 'package:attendify/services/preferences_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:isar_community/isar.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/isar_test_core.dart';

Future<Isar> _openDb(String dir, String name) => Isar.open(
  [
    ProfileSchema,
    SemesterSchema,
    SubjectSchema,
    ScheduleSchema,
    AttendanceSchema,
    AttendanceHistorySchema,
    AcademicTaskSchema,
  ],
  directory: dir,
  name: name,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('SatiEmailParser', () {
    test('parses valid SATI email with batch, branch, roll, and semester', () {
      final info = SatiEmailParser.parse(
        'lalit29aiads036@satiengg.in',
        now: DateTime(2026, 7, 15),
      );
      expect(info.isCollegeEmail, isTrue);
      expect(info.hasParsedDetails, isTrue);
      expect(info.batchYear, 29);
      expect(info.branchCode, 'aiads');
      expect(info.branchName, 'AI & Data Science');
      expect(info.rollNumber, '036');
      expect(info.semester, 3);
    });

    test('is case-insensitive for email local part and domain', () {
      final info = SatiEmailParser.parse(
        'LALIT29AIML012@SATIENGG.IN',
        now: DateTime(2027, 1, 10),
      );
      expect(info.isCollegeEmail, isTrue);
      expect(info.branchName, 'AI & ML');
      expect(info.semester, 4);
    });

    test('maps all 12 canonical branches and alternate enrollment codes', () {
      final samples = <String, String>{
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
      for (final entry in samples.entries) {
        final info = SatiEmailParser.parse(
          'test28${entry.key}001@satiengg.in',
          now: DateTime(2026, 8, 1),
        );
        expect(info.branchName, entry.value, reason: entry.key);
      }
      expect(SatiEmailParser.canonicalBranches.length, 12);
    });

    test('handles unknown code, non-SATI email, and malformed local part', () {
      final unknown = SatiEmailParser.parse('lalit29xyz001@satiengg.in');
      expect(unknown.isCollegeEmail, isTrue);
      expect(unknown.hasParsedDetails, isFalse);

      final nonSati = SatiEmailParser.parse('lalit29aiads036@gmail.com');
      expect(nonSati.isCollegeEmail, isFalse);
      expect(nonSati.hasParsedDetails, isFalse);

      final malformed = SatiEmailParser.parse('lalit@satiengg.in');
      expect(malformed.isCollegeEmail, isTrue);
      expect(malformed.hasParsedDetails, isFalse);
    });

    test('computes semester boundaries and clamps to 1..8', () {
      expect(
        SatiEmailParser.semesterFromBatch(29, now: DateTime(2026, 7, 1)),
        3,
      );
      expect(
        SatiEmailParser.semesterFromBatch(29, now: DateTime(2027, 1, 1)),
        4,
      );
      expect(
        SatiEmailParser.semesterFromBatch(35, now: DateTime(2026, 1, 1)),
        1,
      );
      expect(
        SatiEmailParser.semesterFromBatch(20, now: DateTime(2027, 1, 1)),
        8,
      );
    });
  });

  group('Auth screen helper text and SATI Zone badge', () {
    testWidgets('Login shows helper text and badge only for satiengg.in', (
      tester,
    ) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [localLoginDemoProvider.overrideWithValue(true)],
          child: const MaterialApp(home: LoginScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Please login with your college email'), findsOneWidget);
      expect(find.byType(SatiZoneBadge), findsNothing);

      await tester.enterText(find.byType(TextFormField).first, 'a@gmail.com');
      await tester.pump();
      expect(find.byType(SatiZoneBadge), findsNothing);

      await tester.enterText(
        find.byType(TextFormField).first,
        'lalit29aiads036@satiengg.in',
      );
      await tester.pump();
      expect(find.byType(SatiZoneBadge), findsOneWidget);
    });

    testWidgets('Signup shows helper text and badge only for satiengg.in', (
      tester,
    ) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [localLoginDemoProvider.overrideWithValue(true)],
          child: const MaterialApp(home: SignupScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Please login with your college email'), findsOneWidget);
      expect(find.byType(SatiZoneBadge), findsNothing);

      await tester.enterText(
        find.byType(TextFormField).first,
        'LALIT29AIADS036@SATIENGG.IN',
      );
      await tester.pump();
      expect(find.byType(SatiZoneBadge), findsOneWidget);
    });
  });

  group('SatiBranchSemesterDialog', () {
    testWidgets('confirm path returns detected branch and semester', (
      tester,
    ) async {
      BranchSemesterSelection? result;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: ElevatedButton(
                onPressed: () async {
                  result = await showDialog<BranchSemesterSelection>(
                    context: context,
                    builder: (_) => const SatiBranchSemesterDialog(
                      detectedBranch: 'AI & Data Science',
                      detectedSemester: 4,
                      isCollegeEmail: true,
                    ),
                  );
                },
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      expect(find.text('AI & Data Science'), findsOneWidget);
      expect(find.text('4th Semester'), findsOneWidget);
      await tester.tap(find.text('Confirm'));
      await tester.pumpAndSettle();

      expect(result?.branch, 'AI & Data Science');
      expect(result?.semester, 4);
      expect(result?.isCustomBranch, isFalse);
    });

    testWidgets('manual select and create-new-branch paths work', (
      tester,
    ) async {
      BranchSemesterSelection? result;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: ElevatedButton(
                onPressed: () async {
                  result = await showDialog<BranchSemesterSelection>(
                    context: context,
                    builder: (_) => const SatiBranchSemesterDialog(),
                  );
                },
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      await tester.tap(find.byType(DropdownButtonFormField<String>));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('+ Create new branch'),
        200,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.tap(find.text('+ Create new branch').last);
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), 'Robotics & Automation');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(result?.branch, 'Robotics & Automation');
      expect(result?.semester, 1);
      expect(result?.isCustomBranch, isTrue);
    });
  });

  group('Persistence across DB restart', () {
    late String dbDir;

    setUpAll(() async {
      await initializeTestIsar();
      dbDir = await testIsarDirectory();
    });

    tearDownAll(() async {
      final dir = Directory(dbDir);
      if (await dir.exists()) {
        await dir.delete(recursive: true);
      }
    });

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      await PreferencesService.instance.initialize();
      await PreferencesService.instance.setInt(
        PreferencesService.keyActiveProfileId,
        1,
      );
    });

    test(
      'isCollegeEmail, branch, semester, and custom branches survive restart',
      () async {
        var isar = await _openDb(dbDir, 'sati_persist');
        final c1 = ProviderContainer(
          overrides: [isarProvider.overrideWithValue(isar)],
        );
        final notifier = c1.read(settingsProvider.notifier);
        await notifier.addCustomBranch('Robotics & Automation');
        await notifier.updateProfile(
          name: 'Lalit',
          branch: 'Robotics & Automation',
          currentSemester: '4th Semester',
          isCollegeEmail: true,
        );
        c1.dispose();

        await isar.close();
        isar = await _openDb(dbDir, 'sati_persist');
        addTearDown(() async {
          if (isar.isOpen) await isar.close();
        });
        final c2 = ProviderContainer(
          overrides: [isarProvider.overrideWithValue(isar)],
        );
        addTearDown(c2.dispose);

        final saved = await isar.profiles.get(1);
        expect(saved?.isCollegeEmail, isTrue);
        expect(saved?.branch, 'Robotics & Automation');
        expect(saved?.currentSemester, '4th Semester');
        expect(
          c2.read(settingsProvider.notifier).getCustomBranches(),
          contains('Robotics & Automation'),
        );
      },
    );
  });
}

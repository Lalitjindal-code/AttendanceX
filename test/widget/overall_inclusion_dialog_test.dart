import 'package:attendify/core/models/app_settings.dart';
import 'package:attendify/core/theme/app_theme.dart';
import 'package:attendify/database/collections/semester_collection.dart';
import 'package:attendify/database/collections/subject_collection.dart';
import 'package:attendify/database/repositories/semester_repository.dart';
import 'package:attendify/database/repositories/subject_repository.dart';
import 'package:attendify/features/settings/providers/semester_provider.dart';
import 'package:attendify/features/settings/providers/settings_provider.dart';
import 'package:attendify/features/settings/screens/settings_screen.dart';
import 'package:attendify/features/subjects/providers/subject_providers.dart';
import 'package:attendify/services/preferences_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:showcaseview/showcaseview.dart';

class _FakeSemesterRepository implements SemesterRepository {
  @override
  Future<List<Semester>> getSemestersByProfile(int profileId) async => [
    Semester()
      ..id = 1
      ..name = 'Semester 1'
      ..profileId = 1
      ..startDate = DateTime(2026, 1, 1),
  ];

  @override
  Future<int> upsertSemester(Semester semester) async => 1;

  @override
  Future<void> deleteSemester(int semesterId) async {}

  @override
  Future<Semester?> getSemester(int id) async => null;

  @override
  Stream<List<Semester>> watchSemestersByProfile(int profileId) =>
      Stream.value([]);
}

class _FakeSemesterState extends SemesterState {
  @override
  Semester? build() => Semester()
    ..id = 1
    ..name = 'Semester 1'
    ..profileId = 1
    ..startDate = DateTime(2026, 1, 1);
}

class _FakeSettings extends Settings {
  @override
  AppSettings build() => const AppSettings(
    notificationsEnabled: true,
    dailyReminderEnabled: true,
    defaultGoalPercentage: 75.0,
    medicalCountsAsPresent: true,
  );
}

class _FakeSubjectRepository implements SubjectRepository {
  _FakeSubjectRepository(this.items);

  final List<Subject> items;
  final List<Subject> updated = [];

  @override
  Stream<List<Subject>> watchAll(int semesterId) => Stream.value(items);

  @override
  Stream<List<Subject>> watchAllActive(int semesterId) =>
      Stream.value(items.where((s) => s.isActive).toList());

  @override
  Future<Subject?> getById(int id) async =>
      items.where((s) => s.id == id).firstOrNull;

  @override
  Future<void> create(Subject subject) async {}

  @override
  Future<void> update(Subject subject) async {
    updated.add(Subject.fromMap(subject.toMap()));
  }

  @override
  Future<SubjectDeletionImpact> getDeletionImpact(int subjectId) async =>
      const SubjectDeletionImpact(
        schedulesCount: 0,
        attendancesCount: 0,
        historyCount: 0,
        tasksCount: 0,
      );

  @override
  Future<void> deletePermanently(int subjectId) async {}
}

List<Subject> _sampleSubjects() => [
  Subject()
    ..id = 1
    ..semesterId = 1
    ..name =
        'Data Structures and Algorithms with Laboratory and Competitive Programming'
    ..isIncludedInOverall = true
    ..isActive = true,
  Subject()
    ..id = 2
    ..semesterId = 1
    ..name = 'Operating Systems'
    ..isIncludedInOverall = false
    ..isActive = true,
  for (var i = 3; i <= 10; i++)
    Subject()
      ..id = i
      ..semesterId = 1
      ..name = 'Elective Subject Number $i With Extended Title'
      ..isIncludedInOverall = i.isEven
      ..isActive = true,
];

void main() {
  setUpAll(() async {
    final tour = ShowcaseView.register();
    addTearDown(tour.unregister);
    PackageInfo.setMockInitialValues(
      appName: 'Attendify',
      packageName: 'attendify',
      version: '1.0',
      buildNumber: '1',
      buildSignature: '',
    );
    SharedPreferences.setMockInitialValues({});
    await PreferencesService.instance.initialize();
    await PreferencesService.instance.setBool(
      PreferencesService.keyHasShownSettingsTutorial,
      true,
    );
  });

  Future<void> openDialog(
    WidgetTester tester, {
    required ThemeData theme,
    required double textScale,
    required _FakeSubjectRepository repo,
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          semesterRepositoryProvider.overrideWithValue(
            _FakeSemesterRepository(),
          ),
          semesterStateProvider.overrideWith(_FakeSemesterState.new),
          settingsProvider.overrideWith(_FakeSettings.new),
          subjectRepositoryProvider.overrideWithValue(repo),
        ],
        child: MaterialApp(
          theme: theme,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!,
          ),
          home: const SettingsScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final tile = find.text('Included in Overall %');
    await tester.dragUntilVisible(
      tile,
      find.byType(ListView),
      const Offset(0, -400),
    );
    await tester.pumpAndSettle();
    await tester.tap(tile);
    await tester.pumpAndSettle();
  }

  for (final entry in [('dark', AppTheme.dark), ('light', AppTheme.light)]) {
    testWidgets(
      'Overall % inclusion dialog switches have visible contrasting thumb (${entry.$1})',
      (tester) async {
        final repo = _FakeSubjectRepository(_sampleSubjects());
        await openDialog(tester, theme: entry.$2, textScale: 1.0, repo: repo);

        final dialog = find.byType(AlertDialog);
        expect(dialog, findsOneWidget);
        expect(find.text('Overall % inclusion'), findsOneWidget);

        final switches = tester
            .widgetList<SwitchListTile>(find.byType(SwitchListTile))
            .toList();
        expect(switches, isNotEmpty);
        final scheme = entry.$2.colorScheme;
        final resolvedSelectedThumb = entry.$2.switchTheme.thumbColor?.resolve({
          WidgetState.selected,
        });
        final resolvedSelectedTrack = entry.$2.switchTheme.trackColor?.resolve({
          WidgetState.selected,
        });
        expect(resolvedSelectedThumb, isNot(equals(resolvedSelectedTrack)));
        expect(resolvedSelectedThumb, equals(scheme.onPrimary));
        expect(resolvedSelectedTrack, equals(scheme.primary));

        for (final tile in switches) {
          // Must not override thumb to primary (which hides it against track).
          expect(tile.activeThumbColor, isNull);
        }

        // Toggle the first switch and verify persistence call.
        await tester.tap(find.byType(SwitchListTile).first);
        await tester.pumpAndSettle();
        expect(repo.updated.length, 1);
        expect(repo.updated.first.isIncludedInOverall, isFalse);

        // Close via Done button.
        await tester.tap(find.text('Done'));
        await tester.pumpAndSettle();
        expect(find.byType(AlertDialog), findsNothing);
      },
    );
  }

  testWidgets(
    'Overall % inclusion dialog handles default and large font scales without clipping',
    (tester) async {
      for (final scale in [1.0, 1.3, 1.5, 2.0]) {
        final repo = _FakeSubjectRepository(_sampleSubjects());
        await openDialog(
          tester,
          theme: AppTheme.dark,
          textScale: scale,
          repo: repo,
        );
        expect(tester.takeException(), isNull);

        final dialogRect = tester.getRect(find.byType(AlertDialog));
        final firstSwitch = find.descendant(
          of: find.byType(SwitchListTile).first,
          matching: find.byType(Switch),
        );
        final switchRect = tester.getRect(firstSwitch);
        // Normal Material switch bounds (52x32 visual inside ~59x48 tap box).
        expect(switchRect.width, lessThanOrEqualTo(72));
        expect(switchRect.height, lessThanOrEqualTo(56));
        expect(switchRect.height, greaterThanOrEqualTo(39.9));
        // Switch stays inside the dialog horizontally even with a long title.
        expect(switchRect.right, lessThanOrEqualTo(dialogRect.right));

        // Dialog list scrolls to reveal later subjects.
        final dialogList = find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byType(ListView),
        );
        await tester.drag(dialogList, const Offset(0, -600));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        // Done button remains visible and tappable.
        final done = find.text('Done');
        expect(done, findsOneWidget);
        await tester.tap(done);
        await tester.pumpAndSettle();
        expect(find.byType(AlertDialog), findsNothing);
      }
    },
  );
}

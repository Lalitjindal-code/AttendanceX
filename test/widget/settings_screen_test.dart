import 'package:package_info_plus/package_info_plus.dart';
import '../helpers/calendar_settings_preview.dart';
import 'package:showcaseview/showcaseview.dart';
import 'package:attendify/core/enums/gt_mode.dart';
import 'package:attendify/features/settings/screens/settings_screen.dart';
import 'package:attendify/services/preferences_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:attendify/features/settings/providers/settings_provider.dart';
import 'package:attendify/core/models/app_settings.dart';
import 'package:golden_toolkit/golden_toolkit.dart';
import '../helpers/golden_helper.dart';
import 'package:attendify/database/repositories/semester_repository.dart';
import 'package:attendify/database/collections/semester_collection.dart';
import 'package:attendify/features/settings/providers/semester_provider.dart';

class FakeSemesterRepository implements SemesterRepository {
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

class FakeSemesterState extends SemesterState {
  @override
  Semester? build() => Semester()
    ..id = 1
    ..name = 'Semester 1'
    ..profileId = 1
    ..startDate = DateTime(2026, 1, 1);
}

class EndedSemester extends FakeSemesterState {
  @override
  Semester build() => super.build()!
    ..startDate = DateTime(2023)
    ..endDate = DateTime(2024);
}

class FakeEnabledSettings extends Settings {
  @override
  AppSettings build() => const AppSettings(
    notificationsEnabled: true,
    dailyReminderEnabled: true,
    dailyReminderTime: '20:00',
    lectureReminderMinutes: 10,
    defaultGoalPercentage: 75.0,
    semesterStartDate: null,
    semesterEndDate: null,
    gtMode: GtMode.exclude,
    medicalCountsAsPresent: true,
  );

  @override
  Future<void> updateThemeMode(ThemeMode mode) async {
    state = state.copyWith(themeMode: mode);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(PreferencesService.keyThemeMode, mode.name);
  }

  @override
  Future<void> updateIsAmoled(bool val) async {
    state = state.copyWith(isAmoled: val);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(PreferencesService.keyIsAmoled, val);
  }

  @override
  Future<void> updateNotificationsEnabled(bool val) async {
    state = state.copyWith(notificationsEnabled: val);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(PreferencesService.keyNotificationsEnabled, val);
  }

  @override
  Future<void> updateGtMode(GtMode val) async {
    state = state.copyWith(gtMode: val);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(PreferencesService.keyGtMode, val.key);
  }

  @override
  Future<void> updateMedicalPolicy(bool val) async {
    state = state.copyWith(medicalCountsAsPresent: val);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(PreferencesService.keyMedicalCountsAsPresent, val);
  }

  @override
  Future<void> updateDefaultGoal(double val) async {
    state = state.copyWith(defaultGoalPercentage: val);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble(PreferencesService.keyDefaultGoal, val);
  }

  @override
  Future<void> updateDailyReminderTime(String time) async {
    state = state.copyWith(dailyReminderTime: time);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(PreferencesService.keyDailyReminderTime, time);
  }

  @override
  Future<void> updateDailyReminderEnabled(bool val) async {
    state = state.copyWith(dailyReminderEnabled: val);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(PreferencesService.keyDailyReminderEnabled, val);
  }
}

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

  setUp(() async {
    SharedPreferences.setMockInitialValues({
      PreferencesService.keyThemeMode: 'system',
      PreferencesService.keyDefaultGoal: 75.0,
      PreferencesService.keyMedicalCountsAsPresent: false,
      PreferencesService.keyGtMode: 'exclude',
      PreferencesService.keyNotificationsEnabled: true,
      PreferencesService.keyDailyReminderEnabled: true,
      PreferencesService.keyDailyReminderTime: '20:00',
      PreferencesService.keyLectureReminderMinutes: 10,
    });
    await PreferencesService.instance.initialize();
    await PreferencesService.instance.setBool(
      PreferencesService.keyHasShownSettingsTutorial,
      true,
    );
  });

  Widget createTestWidget({List<Override> overrides = const []}) {
    return ProviderScope(
      overrides: [
        semesterRepositoryProvider.overrideWithValue(FakeSemesterRepository()),
        semesterStateProvider.overrideWith(() => FakeSemesterState()),
        settingsProvider.overrideWith(() => FakeEnabledSettings()),
        ...overrides,
      ],
      child: const MaterialApp(home: SettingsScreen()),
    );
  }

  testWidgets('Settings compact and standard screens', (tester) async {
    await checkView(
      tester,
      'Settings',
      ProviderScope(
        overrides: [
          semesterRepositoryProvider.overrideWithValue(
            FakeSemesterRepository(),
          ),
          semesterStateProvider.overrideWith(() => FakeSemesterState()),
          settingsProvider.overrideWith(() => FakeEnabledSettings()),
        ],
        child: const SettingsScreen(),
      ),
    );
  });
  testWidgets('Search finds a section and clears', (tester) async {
    await tester.pumpWidget(createTestWidget());
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'goal');
    await tester.pumpAndSettle();
    expect(find.byType(Slider), findsOneWidget);
    expect(find.text('Light'), findsNothing);
    await tester.tap(find.byTooltip('Clear search'));
    await tester.pumpAndSettle();
    expect(find.text('Light'), findsOneWidget);
  });
  testWidgets('Opening settings leaves an ended semester selected', (
    tester,
  ) async {
    await tester.pumpWidget(
      createTestWidget(
        overrides: [semesterStateProvider.overrideWith(() => EndedSemester())],
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('SEMESTER ENDED'), findsOneWidget);
    expect(find.text('Semester 1'), findsWidgets);
    expect(find.byType(AlertDialog), findsNothing);
  });
  testWidgets('Support link is searchable and has a copyable fallback', (
    tester,
  ) async {
    Uri? opened;
    await tester.pumpWidget(
      createTestWidget(
        overrides: [
          supportLinkLauncherProvider.overrideWithValue((url) async {
            opened = url;
            return false;
          }),
        ],
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'coffee');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Buy Me a Coffee'));
    await tester.pumpAndSettle();
    expect(opened.toString(), 'https://buymeacoffee.com/lalitjindal');
    expect(
      tester.widget<SelectableText>(find.byType(SelectableText)).data,
      'https://buymeacoffee.com/lalitjindal',
    );
  });
  group('Settings Widget Tests', () {
    testWidgets('Theme switching works', (WidgetTester tester) async {
      await tester.pumpWidget(createTestWidget());
      await tester.pumpAndSettle();

      expect(find.text('APPEARANCE'), findsOneWidget);

      // The app initialization sets default to dark if not set, but mock values already has keyThemeMode.
      // We toggle to Dark explicitly (even if it matches default) or test toggling to Light to verify state updates.
      final lightFinder = find.text('Light');
      await tester.dragUntilVisible(
        lightFinder,
        find.byType(ListView),
        const Offset(0, -500),
      );
      await tester.pumpAndSettle();

      await tester.tap(lightFinder);
      await tester.pumpAndSettle();

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(PreferencesService.keyThemeMode), 'light');
    });

    testWidgets('Notification toggle updates state and preferences', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(createTestWidget());
      await tester.pumpAndSettle();

      final masterSwitchFinder = find.ancestor(
        of: find.text('Master switch for all alerts'),
        matching: find.byType(ListTile),
      );

      await tester.dragUntilVisible(
        masterSwitchFinder,
        find.byType(ListView),
        const Offset(0, -500),
      );
      await tester.pumpAndSettle();

      final switchFinder = find.descendant(
        of: masterSwitchFinder,
        matching: find.byType(Switch),
      );
      await tester.tap(switchFinder);
      await tester.pumpAndSettle();

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool(PreferencesService.keyNotificationsEnabled), false);
      // The desktop test host has no notification permission implementation.
      await tester.tap(switchFinder);
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Notification permissions denied'),
        findsOneWidget,
      );
      expect(prefs.getBool(PreferencesService.keyNotificationsEnabled), false);
    });

    testWidgets('GT and Medical setting tiles expose working controls', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(createTestWidget());
      await tester.pumpAndSettle();

      final medicalFinder = find.text('Medical Leave (ML)');
      await tester.dragUntilVisible(
        medicalFinder,
        find.byType(ListView),
        const Offset(0, -500),
      );
      await tester.pumpAndSettle();

      expect(find.text('Counts as Present'), findsOneWidget);

      final medicalListTile = find.ancestor(
        of: medicalFinder,
        matching: find.byType(ListTile),
      );
      final medicalSwitch = find.descendant(
        of: medicalListTile,
        matching: find.byType(Switch),
      );
      expect(medicalSwitch, findsOneWidget);
      await tester.tap(medicalSwitch);
      await tester.pumpAndSettle();
      expect(find.text('Excluded from calculation'), findsOneWidget);

      final gtFinder = find.text('Duty Leave (GT)');
      final gtListTile = find.ancestor(
        of: gtFinder,
        matching: find.byType(ListTile),
      );
      expect(
        find.descendant(
          of: gtListTile,
          matching: find.byType(DropdownButton<GtMode>),
        ),
        findsOneWidget,
      );
    });

    testWidgets('Goal percentage slider updates value', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(createTestWidget());
      await tester.pumpAndSettle();

      final sliderFinder = find.byType(Slider);
      await tester.dragUntilVisible(
        sliderFinder,
        find.byType(ListView),
        const Offset(0, -500),
      );
      await tester.pumpAndSettle();

      expect(find.text('75%'), findsOneWidget);

      await tester.tap(sliderFinder);
      await tester.pumpAndSettle();

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getDouble(PreferencesService.keyDefaultGoal), isNot(75.0));
    });

    testWidgets('Daily Missed Reminders toggle works', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        createTestWidget(
          overrides: [
            settingsProvider.overrideWith(() => FakeEnabledSettings()),
          ],
        ),
      );
      await tester.pumpAndSettle();

      final dailyReminderFinder = find.ancestor(
        of: find.text('Daily Missed Reminders'),
        matching: find.byType(ListTile),
      );
      await tester.dragUntilVisible(
        dailyReminderFinder,
        find.byType(ListView),
        const Offset(0, -500),
      );
      await tester.pumpAndSettle();

      final switchFinder = find.descendant(
        of: dailyReminderFinder,
        matching: find.byType(Switch),
      );
      await tester.tap(switchFinder);
      await tester.pumpAndSettle();

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool(PreferencesService.keyDailyReminderEnabled), false);
    });

    testWidgets('Settings text scale regression loop', (
      WidgetTester tester,
    ) async {
      final textScaleFactors = [1.0, 1.3, 1.5, 2.0];
      for (final scale in textScaleFactors) {
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              semesterRepositoryProvider.overrideWithValue(
                FakeSemesterRepository(),
              ),
              semesterStateProvider.overrideWith(() => FakeSemesterState()),
              settingsProvider.overrideWith(() => FakeEnabledSettings()),
            ],
            child: MaterialApp(
              builder: (context, child) {
                return MediaQuery(
                  data: MediaQuery.of(
                    context,
                  ).copyWith(textScaler: TextScaler.linear(scale)),
                  child: child!,
                );
              },
              home: const SettingsScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        // Scroll around
        await tester.drag(find.byType(ListView), const Offset(0, -500));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }
    });
  });

  group('Settings Golden Tests', () {
    testGoldens('Settings UI matches golden', (tester) async {
      if (!isGoldenTestsSupported) return;
      await setupGoldenTests();

      final builder = DeviceBuilder()
        ..overrideDevicesForAllScenarios(devices: defaultDevices)
        ..addScenario(
          widget: ProviderScope(
            overrides: [
              semesterRepositoryProvider.overrideWithValue(
                FakeSemesterRepository(),
              ),
              semesterStateProvider.overrideWith(() => FakeSemesterState()),
              settingsProvider.overrideWith(() => FakeEnabledSettings()),
            ],
            child: const SettingsScreen(),
          ),
          name: 'default_settings',
        );

      await tester.pumpDeviceBuilder(builder, wrapper: materialWrapper());
      await screenMatchesGolden(tester, 'settings_default');
    });
  });
}

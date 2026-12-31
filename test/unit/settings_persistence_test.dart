import 'dart:io';

import 'package:attendify/core/enums/gt_mode.dart';
import 'package:attendify/database/collections/profile_collection.dart';
import 'package:attendify/database/database_providers.dart';
import 'package:attendify/features/settings/providers/settings_provider.dart';
import 'package:attendify/services/preferences_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:isar_community/isar.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/isar_test_core.dart';

/// TEST2-02 remainder: exercise the real Settings mutators (not fakes)
/// against a real Isar profile row + mock SharedPreferences.
void main() {
  late Isar isar;
  late Directory dir;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await initializeTestIsar();
    dir = await Directory.systemTemp.createTemp('settings_test_');
    isar = await Isar.open(
      [ProfileSchema],
      directory: dir.path,
      name: 'settings_test_db',
    );
  });

  tearDownAll(() async {
    await isar.close(deleteFromDisk: true);
    await dir.delete(recursive: true);
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await PreferencesService.instance.initialize();
    await isar.writeTxn(() async => isar.clear());
  });

  test('real mutators persist to profile row and prefs', () async {
    final container = ProviderContainer(
      overrides: [isarProvider.overrideWithValue(isar)],
    );
    addTearDown(container.dispose);
    final settings = container.read(settingsProvider.notifier);

    await settings.updateThemeMode(ThemeMode.light);
    await settings.updateIsAmoled(false);
    await settings.updateDefaultGoal(80);
    await settings.updateMedicalPolicy(true);
    await settings.updateGtMode(GtMode.countAsAbsent);
    await settings.updateNotificationsEnabled(false);
    await settings.updateDailyReminderTime('07:30');

    final state = container.read(settingsProvider);
    expect(state.themeMode, ThemeMode.light);
    expect(state.defaultGoalPercentage, 80);
    expect(state.medicalCountsAsPresent, isTrue);
    expect(state.gtMode, GtMode.countAsAbsent);
    expect(state.notificationsEnabled, isFalse);
    expect(state.dailyReminderTime, '07:30');

    final profile = await isar.profiles.get(1);
    expect(profile, isNotNull);
    expect(profile!.defaultGoalPercentage, 80);
    expect(profile.medicalCountsAsPresent, isTrue);
    expect(profile.gtMode, GtMode.countAsAbsent);
    expect(profile.notificationsEnabled, isFalse);
    expect(profile.dailyReminderTime, '07:30');

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(PreferencesService.keyThemeMode), 'light');
    expect(prefs.getBool(PreferencesService.keyIsAmoled), isFalse);
    expect(prefs.getDouble(PreferencesService.keyDefaultGoal), 80);
  });

  test('invalid goal is rejected without touching state', () async {
    final container = ProviderContainer(
      overrides: [isarProvider.overrideWithValue(isar)],
    );
    addTearDown(container.dispose);
    final settings = container.read(settingsProvider.notifier);
    await expectLater(settings.updateDefaultGoal(0), throwsArgumentError);
    await expectLater(
      settings.updateDefaultGoal(double.nan),
      throwsArgumentError,
    );
  });
}

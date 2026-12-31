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

/// TEST2-02: the settings widget tests use a fake notifier (no Isar in the
/// widget harness), so the REAL mutators are exercised here against a real
/// Isar profile + mock prefs, including restart persistence.
void main() {
  late Directory tempDir;
  late Isar isar;

  setUpAll(() async {
    await initializeTestIsar();
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await PreferencesService.instance.initialize();
    tempDir = await Directory.systemTemp.createTemp('attendify_mutators');
    isar = await Isar.open(
      [ProfileSchema],
      directory: tempDir.path,
      name: 'mutators_${DateTime.now().microsecondsSinceEpoch}',
    );
  });

  tearDown(() async {
    await isar.close(deleteFromDisk: true);
    if (await tempDir.exists()) await tempDir.delete(recursive: true);
  });

  test(
    'real mutators persist theme/notifications/reminder/GT/medical',
    () async {
      final container = ProviderContainer(
        overrides: [isarProvider.overrideWithValue(isar)],
      );
      addTearDown(container.dispose);
      final notifier = container.read(settingsProvider.notifier);

      await notifier.updateThemeMode(ThemeMode.light);
      await notifier.updateIsAmoled(false);
      await notifier.updateNotificationsEnabled(false);
      await notifier.updateDailyReminderEnabled(false);
      await notifier.updateDailyReminderTime('07:30');
      await notifier.updateGtMode(GtMode.countAsAbsent);
      await notifier.updateMedicalPolicy(false);

      final state = container.read(settingsProvider);
      expect(state.themeMode, ThemeMode.light);
      expect(state.isAmoled, isFalse);
      expect(state.notificationsEnabled, isFalse);
      expect(state.dailyReminderEnabled, isFalse);
      expect(state.dailyReminderTime, '07:30');
      expect(state.gtMode, GtMode.countAsAbsent);
      expect(state.medicalCountsAsPresent, isFalse);

      final prefs = PreferencesService.instance;
      expect(
        prefs.getString(PreferencesService.keyThemeMode, defaultValue: ''),
        'light',
      );
      expect(
        prefs.getBool(
          PreferencesService.keyNotificationsEnabled,
          defaultValue: true,
        ),
        isFalse,
      );

      // Restart: fresh container over the same DB/prefs sees saved values.
      final restarted = ProviderContainer(
        overrides: [isarProvider.overrideWithValue(isar)],
      );
      addTearDown(restarted.dispose);
      final restored = restarted.read(settingsProvider);
      expect(restored.themeMode, ThemeMode.light);
      expect(restored.notificationsEnabled, isFalse);
      expect(restored.dailyReminderTime, '07:30');
      expect(restored.gtMode, GtMode.countAsAbsent);
      expect(restored.medicalCountsAsPresent, isFalse);
    },
  );

  test('real mutators reject invalid reminder time', () async {
    final container = ProviderContainer(
      overrides: [isarProvider.overrideWithValue(isar)],
    );
    addTearDown(container.dispose);
    await expectLater(
      container
          .read(settingsProvider.notifier)
          .updateDailyReminderTime('99:99'),
      throwsArgumentError,
    );
  });
}

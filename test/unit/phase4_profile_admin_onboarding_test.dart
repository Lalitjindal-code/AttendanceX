import 'dart:io';

import 'package:attendify/core/enums/gt_mode.dart';
import 'package:attendify/database/collections/profile_collection.dart';
import 'package:attendify/database/database_providers.dart';
import 'package:attendify/features/auth/providers/auth_provider.dart';
import 'package:attendify/features/settings/providers/settings_provider.dart';
import 'package:attendify/services/preferences_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:isar_community/isar.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/isar_test_core.dart';

void main() {
  group('Admin RBAC (hasAdminClaims)', () {
    test('allows custom admin claim', () {
      expect(hasAdminClaims({'admin': true}), isTrue);
    });

    test('allows verified authorized admin email (case-insensitive)', () {
      expect(
        hasAdminClaims({
          'email': 'LalitJindal519@gmail.com',
          'email_verified': true,
        }),
        isTrue,
      );
      expect(
        hasAdminClaims({
          'email': '  lalitjindal519@gmail.com  ',
          'email_verified': true,
        }),
        isTrue,
      );
    });

    test('denies unverified authorized admin email', () {
      expect(
        hasAdminClaims({
          'email': 'lalitjindal519@gmail.com',
          'email_verified': false,
        }),
        isFalse,
      );
      expect(hasAdminClaims({'email': 'lalitjindal519@gmail.com'}), isFalse);
    });

    test('denies normal users and null/empty claims', () {
      expect(hasAdminClaims(null), isFalse);
      expect(hasAdminClaims({}), isFalse);
      expect(
        hasAdminClaims({
          'email': 'student@example.com',
          'email_verified': true,
          'admin': false,
        }),
        isFalse,
      );
    });
  });

  group('Settings persistence (new and existing users)', () {
    late Directory tempDir;
    late Isar isar;

    setUpAll(() async {
      await initializeTestIsar();
    });

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      await PreferencesService.instance.initialize();
      tempDir = await Directory.systemTemp.createTemp('attendify_phase4_test');
      isar = await Isar.open(
        [ProfileSchema],
        directory: tempDir.path,
        name: 'phase4_test_${DateTime.now().microsecondsSinceEpoch}',
      );
    });

    tearDown(() async {
      await isar.close(deleteFromDisk: true);
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    test(
      'new user saves onboarding goal and persists across restart',
      () async {
        final firstContainer = ProviderContainer(
          overrides: [isarProvider.overrideWithValue(isar)],
        );
        addTearDown(firstContainer.dispose);

        expect(
          firstContainer.read(settingsProvider).defaultGoalPercentage,
          75.0,
        );

        await firstContainer
            .read(settingsProvider.notifier)
            .updateDefaultGoal(85);
        expect(
          firstContainer.read(settingsProvider).defaultGoalPercentage,
          85.0,
        );

        // Simulate app restart with a fresh ProviderContainer reading same DB.
        final restartedContainer = ProviderContainer(
          overrides: [isarProvider.overrideWithValue(isar)],
        );
        addTearDown(restartedContainer.dispose);

        expect(
          restartedContainer.read(settingsProvider).defaultGoalPercentage,
          85.0,
        );
        expect(
          PreferencesService.instance.getDouble(
            PreferencesService.keyDefaultGoal,
            defaultValue: -1,
          ),
          85.0,
        );
        final savedProfile = await isar.profiles.get(
          PreferencesService.instance.getInt(
            'active_profile_id',
            defaultValue: 1,
          ),
        );
        expect(savedProfile, isNotNull);
        expect(savedProfile!.defaultGoalPercentage, 85.0);
      },
    );

    test('rejects invalid attendance goal values', () async {
      final container = ProviderContainer(
        overrides: [isarProvider.overrideWithValue(isar)],
      );
      addTearDown(container.dispose);

      final notifier = container.read(settingsProvider.notifier);
      await expectLater(
        () => notifier.updateDefaultGoal(0),
        throwsArgumentError,
      );
      await expectLater(
        () => notifier.updateDefaultGoal(101),
        throwsArgumentError,
      );
      await expectLater(
        () => notifier.updateDefaultGoal(double.nan),
        throwsArgumentError,
      );
    });

    test(
      'existing user keeps settings when updating goal and branch',
      () async {
        final profile = Profile()
          ..id = 1
          ..name = 'Existing Student'
          ..isDefault = true
          ..branch = 'CSE A'
          ..defaultGoalPercentage = 80.0
          ..medicalCountsAsPresent = true
          ..gtMode = GtMode.countAsPresent
          ..notificationsEnabled = false;
        await isar.writeTxn(() async => isar.profiles.put(profile));
        await PreferencesService.instance.setInt('active_profile_id', 1);

        final container = ProviderContainer(
          overrides: [isarProvider.overrideWithValue(isar)],
        );
        addTearDown(container.dispose);

        final notifier = container.read(settingsProvider.notifier);
        await notifier.updateDefaultGoal(90);
        await notifier.updateProfile(branch: 'AIML');

        final restarted = ProviderContainer(
          overrides: [isarProvider.overrideWithValue(isar)],
        );
        addTearDown(restarted.dispose);

        final settings = restarted.read(settingsProvider);
        expect(settings.defaultGoalPercentage, 90.0);
        expect(settings.medicalCountsAsPresent, isTrue);
        expect(settings.gtMode, GtMode.countAsPresent);
        expect(settings.notificationsEnabled, isFalse);

        final saved = await isar.profiles.get(1);
        expect(saved!.name, 'Existing Student');
        expect(saved.branch, 'AIML');
        expect(saved.defaultGoalPercentage, 90.0);
      },
    );

    test(
      'medical/GT/daily-reminder mutators persist on the profile row',
      () async {
        final container = ProviderContainer(
          overrides: [isarProvider.overrideWithValue(isar)],
        );
        addTearDown(container.dispose);
        final notifier = container.read(settingsProvider.notifier);

        // Defaults preserve the long-standing behaviour.
        expect(container.read(settingsProvider).medicalCountsAsPresent, isTrue);
        expect(container.read(settingsProvider).gtMode, GtMode.exclude);

        await notifier.updateMedicalPolicy(false);
        await notifier.updateGtMode(GtMode.countAsAbsent);
        await notifier.updateDailyReminderEnabled(false);

        final saved = await isar.profiles.get(
          PreferencesService.instance.getInt(
            'active_profile_id',
            defaultValue: 1,
          ),
        );
        expect(saved, isNotNull);
        expect(saved!.medicalCountsAsPresent, isFalse);
        expect(saved.gtMode, GtMode.countAsAbsent);
        expect(saved.dailyReminderEnabled, isFalse);

        final restarted = ProviderContainer(
          overrides: [isarProvider.overrideWithValue(isar)],
        );
        addTearDown(restarted.dispose);
        final settings = restarted.read(settingsProvider);
        expect(settings.medicalCountsAsPresent, isFalse);
        expect(settings.gtMode, GtMode.countAsAbsent);
        expect(settings.dailyReminderEnabled, isFalse);
      },
    );
  });
}

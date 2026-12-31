import 'dart:async';

import 'package:attendify/core/ads/ad_eligibility_service.dart';
import 'package:attendify/core/ads/interstitial_ad_manager.dart';
import 'package:attendify/core/ads/providers/ad_free_provider.dart';
import 'package:attendify/core/ads/rewarded_ad_manager.dart';
import 'package:attendify/features/auth/providers/auth_provider.dart';
import 'package:attendify/services/preferences_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await PreferencesService.instance.initialize();
    AdEligibilityService.setAdmin(false);
  });

  tearDown(() {
    AdEligibilityService.setAdmin(false);
  });

  group('isAuthorizedAdminEmail', () {
    test('returns true only for verified authorized admin emails', () {
      expect(
        isAuthorizedAdminEmail(
          '  LalitJindal519@gmail.com ',
          emailVerified: true,
        ),
        isTrue,
      );
      expect(
        isAuthorizedAdminEmail(
          'lalitjindal519@gmail.com',
          emailVerified: false,
        ),
        isFalse,
      );
      expect(
        isAuthorizedAdminEmail('student@example.com', emailVerified: true),
        isFalse,
      );
      expect(isAuthorizedAdminEmail(null, emailVerified: true), isFalse);
    });
  });

  group('AdEligibilityService admin exemption', () {
    test('isAdFree is true when admin even without reward timestamp', () {
      expect(AdEligibilityService.isAdFree, isFalse);

      AdEligibilityService.setAdmin(true);
      expect(AdEligibilityService.isAdmin, isTrue);
      expect(AdEligibilityService.isAdFree, isTrue);

      AdEligibilityService.setAdmin(false);
      expect(AdEligibilityService.isAdmin, isFalse);
      expect(AdEligibilityService.isAdFree, isFalse);
    });

    test('non-admin still respects 24-hour reward timestamp', () async {
      await AdEligibilityService.grantReward();
      expect(AdEligibilityService.isAdFree, isTrue);

      AdEligibilityService.setAdmin(true);
      expect(AdEligibilityService.isAdFree, isTrue);

      AdEligibilityService.setAdmin(false);
      expect(AdEligibilityService.isAdFree, isTrue);
    });

    test('expired reward does not make user ad-free', () async {
      await PreferencesService.instance.setString(
        PreferencesService.keyAdFreeUntil,
        DateTime.now().subtract(const Duration(minutes: 1)).toIso8601String(),
      );
      expect(AdEligibilityService.isAdFree, isFalse);
    });

    test('reward never shortens a longer existing grant', () async {
      final longer = DateTime.now().add(const Duration(days: 7));
      await PreferencesService.instance.setString(
        PreferencesService.keyAdFreeUntil,
        longer.toIso8601String(),
      );
      await AdEligibilityService.grantReward();
      expect(
        PreferencesService.instance.getStringNullable(
          PreferencesService.keyAdFreeUntil,
        ),
        longer.toIso8601String(),
      );
    });
  });

  group('adFreeProvider admin sync', () {
    test(
      'updates reactively when adminAccessProvider resolves to true',
      () async {
        final adminController = Completer<bool>();
        final container = ProviderContainer(
          overrides: [
            adminAccessProvider.overrideWith((ref) => adminController.future),
          ],
        );
        addTearDown(container.dispose);

        expect(container.read(adFreeProvider), isFalse);

        adminController.complete(true);
        await container.read(adminAccessProvider.future);
        await pumpEventQueue();

        expect(AdEligibilityService.isAdmin, isTrue);
        expect(container.read(adFreeProvider), isTrue);
      },
    );

    test(
      'resets admin exemption when adminAccessProvider emits false',
      () async {
        AdEligibilityService.setAdmin(true);
        final adminController = Completer<bool>();
        final container = ProviderContainer(
          overrides: [
            adminAccessProvider.overrideWith((ref) => adminController.future),
          ],
        );
        addTearDown(container.dispose);

        expect(container.read(adFreeProvider), isTrue);

        adminController.complete(false);
        await container.read(adminAccessProvider.future);
        await pumpEventQueue();

        expect(AdEligibilityService.isAdmin, isFalse);
        expect(container.read(adFreeProvider), isFalse);
      },
    );
  });

  group('Ad managers skip ads for admin', () {
    test('InterstitialAdManager navigates immediately for admin', () {
      AdEligibilityService.setAdmin(true);
      var navigated = false;
      InterstitialAdManager.instance.showAdIfAvailable(
        feature: 'analytics',
        onNavigation: () => navigated = true,
      );
      expect(navigated, isTrue);
    });

    test(
      'RewardedAdManager completes immediately without reward for admin',
      () {
        AdEligibilityService.setAdmin(true);
        var rewarded = false;
        var completed = false;
        RewardedAdManager.instance.showAdIfAvailable(
          onRewardEarned: () => rewarded = true,
          onCompletion: () => completed = true,
        );
        expect(rewarded, isFalse);
        expect(completed, isTrue);
      },
    );
  });
}

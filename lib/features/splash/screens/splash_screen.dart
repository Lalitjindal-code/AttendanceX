import 'animated_splash_screen.dart';
import 'launch_artwork.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import '../../../core/widgets/app_dialog.dart';
import '../../../services/preferences_service.dart';
import '../../auth/providers/auth_provider.dart';
import '../../sync/services/firebase_sync_service.dart';
import '../../settings/providers/settings_provider.dart';
import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

import '../../../core/ads/ad_eligibility_service.dart';
import '../../../core/ads/app_open_ad_manager.dart';
import '../../../core/ads/app_lifecycle_reactor.dart';
import '../../../core/ads/consent_manager.dart';
import '../../../core/ads/ad_network_controller.dart';
import '../../../core/ads/providers/ad_free_provider.dart';
import '../../../navigation/app_routes.dart';
import 'package:unity_ads_plugin/unity_ads_plugin.dart';

class SplashScreen extends ConsumerStatefulWidget {
  const SplashScreen({super.key});

  @override
  ConsumerState<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends ConsumerState<SplashScreen> {
  @override
  void initState() {
    super.initState();
    unawaited(_initializeApp());
  }

  Future<void> _initializeApp() async {
    // 1. Mobile Ads are only supported on Android/iOS (not web)
    if (kIsWeb || (!Platform.isAndroid && !Platform.isIOS)) {
      unawaited(_navigateToDashboard());
      return;
    }

    // 2. Skip ad consent, initialization, and app-open ads completely for admins
    final isAdmin = await _checkAdminAdExemption();
    if (!mounted) return;
    if (isAdmin) {
      unawaited(_navigateToDashboard());
      return;
    }

    // 3. Gather consent (UMP) with safety timeout so offline/slow Wi-Fi never stalls splash
    _consentTimeout?.cancel();
    _consentTimeout = Timer(const Duration(seconds: 4), () {
      if (mounted && !_navigating) {
        debugPrint('Consent gathering timed out during splash screen.');
        unawaited(_navigateToDashboard());
      }
    });
    unawaited(
      ConsentManager().gatherConsent((canRequestAds) async {
        _consentTimeout?.cancel();
        if (!mounted || _navigating) return;
        if (!canRequestAds) {
          unawaited(_navigateToDashboard());
          return;
        }
        try {
          await AdNetworkController.instance.initialize();
          await MobileAds.instance.initialize();

          if (!mounted || _navigating) return;
          unawaited(
            UnityAds.init(
              gameId: '800356638',
              testMode: kDebugMode,
              onComplete: () => debugPrint('Unity initialized'),
              onFailed: (error, message) =>
                  debugPrint('Unity failed: $error $message'),
            ),
          );

          // If the active network is Unity, we don't need to show an AdMob App Open Ad.
          // Navigate to dashboard immediately to speed up startup.
          if (AdNetworkController.instance.activeNetwork ==
              AdNetworkType.unity) {
            if (mounted && !_navigating) unawaited(_navigateToDashboard());
            return;
          }

          // 4. Start loading App Open Ad and set up lifecycle reactor for warm starts
          AppLifecycleReactor.instance.listenToAppStateChanges();

          // 5. Try to load and show the ad on cold start with a timeout
          final bool adShown = await _tryShowAppOpenAdWithTimeout();

          // 6. If ad was not shown (failed or timed out), navigate immediately.
          // If it WAS shown, the ad's onAdDismissedFullScreenContent callback
          // will handle the navigation to the dashboard.
          if (!adShown && mounted && !_navigating) {
            unawaited(_navigateToDashboard());
          }
        } catch (error) {
          debugPrint('Startup ads unavailable: $error');
          if (mounted && !_navigating) unawaited(_navigateToDashboard());
        }
      }),
    );
  }

  Future<bool> _checkAdminAdExemption() async {
    if (AdEligibilityService.isAdmin) return true;
    try {
      if (Firebase.apps.isEmpty) return false;
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) return false;
      if (isAuthorizedAdminEmail(
        user.email,
        emailVerified: user.emailVerified,
      )) {
        AdEligibilityService.setAdmin(true);
        if (mounted) ref.read(adFreeProvider.notifier).refresh();
        return true;
      }
      final token = await user.getIdTokenResult().timeout(
        const Duration(seconds: 3),
      );
      final isAdmin = hasAdminClaims(token.claims);
      if (isAdmin) {
        AdEligibilityService.setAdmin(true);
        if (mounted) ref.read(adFreeProvider.notifier).refresh();
      }
      return isAdmin;
    } catch (_) {
      return AdEligibilityService.isAdmin;
    }
  }

  Timer? _consentTimeout;
  Timer? _adTimeout;
  Completer<bool>? _pendingAd;
  @override
  void dispose() {
    _consentTimeout?.cancel();
    _adTimeout?.cancel();
    final pending = _pendingAd;
    if (pending != null && !pending.isCompleted) pending.complete(false);
    super.dispose();
  }

  Future<bool> _tryShowAppOpenAdWithTimeout() async {
    final completer = _pendingAd = Completer<bool>();

    // Set a max timeout for loading the ad
    final timeout = _adTimeout = Timer(const Duration(seconds: 3), () {
      if (!completer.isCompleted) {
        debugPrint('AppOpenAd load timed out during splash screen.');
        completer.complete(false);
      }
    });

    AppOpenAdManager.instance.loadAdWithCallback(
      onAdLoaded: () {
        if (!completer.isCompleted) {
          // If we loaded in time, show the ad!
          debugPrint('AppOpenAd loaded in time. Showing ad.');
          AppOpenAdManager.instance.showAdIfAvailable(
            onAdDismissed: () {
              if (mounted) {
                unawaited(_navigateToDashboard());
              }
            },
          );
          completer.complete(true);
        }
      },
      onAdFailedToLoad: () {
        if (!completer.isCompleted) {
          debugPrint('AppOpenAd failed to load during splash screen.');
          completer.complete(false);
        }
      },
    );

    return completer.future.whenComplete(timeout.cancel);
  }

  bool _navigating = false;
  Future<void> _navigateToDashboard() async {
    if (!mounted || _navigating) return;
    _navigating = true;
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;
    final prefs = PreferencesService.instance;
    final uid = prefs.prefs.getString('session_uid');
    final offeredKey = 'restore_offered_$uid';
    final checkedKey = 'restore_checked_$uid';
    final lastChecked = prefs.prefs.getInt(checkedKey) ?? 0;
    final negativeFresh =
        DateTime.now().millisecondsSinceEpoch - lastChecked <
        const Duration(days: 7).inMilliseconds;
    if (uid != null &&
        !prefs.getBool(
          PreferencesService.keyIsOnboardingComplete,
          defaultValue: false,
        ) &&
        !prefs.getBool(offeredKey, defaultValue: false) &&
        !negativeFresh) {
      try {
        final doc = await FirebaseFirestore.instance
            .collection('users')
            .doc(uid)
            .collection('backups')
            .doc('latest')
            .get(const GetOptions(source: Source.server))
            .timeout(const Duration(seconds: 5));
        if (!mounted) return;
        if (doc.exists) {
          LaunchHost.ready.value = true;
          final restore = await showDialog<bool>(
            context: context,
            builder: (ctx) => AlertDialog(
              title: appDialogTitle(
                ctx,
                icon: Icons.cloud_download_outlined,
                title: 'Restore your saved attendance?',
              ),
              content: const Text(
                'Use your cloud backup on this device? This replaces any local setup for this account.',
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx, false),
                  child: const Text('Set up manually'),
                ),
                TextButton(
                  onPressed: () => Navigator.pop(ctx, true),
                  child: const Text('Restore'),
                ),
              ],
            ),
          );
          if (!mounted) return;
          if (restore == true) {
            final result = await ref
                .read(firebaseSyncServiceProvider)
                .restoreData();
            if (!mounted) return;
            if (result.startsWith('Restore complete')) {
              await prefs.setBool(
                PreferencesService.keyIsOnboardingComplete,
                true,
              );
              await prefs.setBool(offeredKey, true);
              ref.invalidate(settingsProvider);
            } else {
              // Failure: do not mark offered, so next launch can retry.
              ScaffoldMessenger.of(
                context,
              ).showSnackBar(SnackBar(content: Text(result)));
            }
          } else if (restore == false) {
            await prefs.setBool(offeredKey, true);
          }
        } else {
          await prefs.prefs.setInt(
            checkedKey,
            DateTime.now().millisecondsSinceEpoch,
          );
        }
      } catch (_) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Cloud check unavailable. Restore later in Settings.',
              ),
            ),
          );
        }
      }
    }
    if (!mounted) return;
    context.go(AppRoutes.dashboard);
  }

  @override
  Widget build(BuildContext context) => SplashArtwork(
    dark: Theme.of(context).brightness == Brightness.dark,
    amoled: Theme.of(context).colorScheme.surface == Colors.black,
  );
}

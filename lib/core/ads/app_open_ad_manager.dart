import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'ad_eligibility_service.dart';
import 'ad_network_controller.dart';

class AppOpenAdManager {
  static final AppOpenAdManager instance = AppOpenAdManager._internal();
  AppOpenAdManager._internal();

  AppOpenAd? _appOpenAd;
  bool _isShowingAd = false;
  bool _isLoadingAd = false;
  final List<(VoidCallback?, VoidCallback?)> _pendingCallbacks = [];
  DateTime? _appOpenLoadTime;
  bool isPaused = false;

  final String _realAdUnitId = 'ca-app-pub-1540123321445233/1526631786';

  // Test IDs provided by Google for development
  final String _testAdUnitIdAndroid = 'ca-app-pub-3940256099942544/9257395921';
  final String _testAdUnitIdIOS = 'ca-app-pub-3940256099942544/5575463023';

  String get _adUnitId {
    if (kIsWeb || Platform.isWindows) return '';
    if (kDebugMode) {
      return Platform.isAndroid ? _testAdUnitIdAndroid : _testAdUnitIdIOS;
    }
    return _realAdUnitId;
  }

  /// Load an AppOpenAd.
  void loadAd() {
    loadAdWithCallback();
  }

  /// Load an AppOpenAd with optional callbacks.
  void loadAdWithCallback({
    VoidCallback? onAdLoaded,
    VoidCallback? onAdFailedToLoad,
  }) {
    if (kIsWeb || Platform.isWindows) {
      onAdFailedToLoad?.call();
      return;
    }
    if (AdEligibilityService.isAdFree) {
      debugPrint('Ad-Free is active. Skipping AppOpenAd load.');
      onAdFailedToLoad?.call();
      return;
    }

    if (AdNetworkController.instance.activeNetwork != AdNetworkType.admob) {
      debugPrint('AdMob is not active. Skipping AppOpenAd load.');
      onAdFailedToLoad?.call();
      return;
    }

    try {
      if (FirebaseAuth.instance.currentUser == null || isPaused) {
        debugPrint(
          'User not logged in or ads paused. Skipping AppOpenAd load.',
        );
        onAdFailedToLoad?.call();
        return;
      }
    } catch (_) {
      // Optional eligibility check; fall through to normal ad flow.
    }

    if (_appOpenAd != null && !_isAdExpired()) {
      onAdLoaded?.call();
      return;
    }
    if (_isLoadingAd) {
      _pendingCallbacks.add((onAdLoaded, onAdFailedToLoad));
      return;
    }
    _isLoadingAd = true;
    AppOpenAd.load(
      adUnitId: _adUnitId,
      request: const AdRequest(),
      adLoadCallback: AppOpenAdLoadCallback(
        onAdLoaded: (ad) {
          debugPrint('AppOpenAd loaded');
          _isLoadingAd = false;
          _appOpenAd?.dispose();
          _appOpenLoadTime = DateTime.now();
          _appOpenAd = ad;
          onAdLoaded?.call();
          for (final callback in _pendingCallbacks) {
            callback.$1?.call();
          }
          _pendingCallbacks.clear();
        },
        onAdFailedToLoad: (error) {
          debugPrint('AppOpenAd failed to load: $error');
          _isLoadingAd = false;
          onAdFailedToLoad?.call();
          for (final callback in _pendingCallbacks) {
            callback.$2?.call();
          }
          _pendingCallbacks.clear();
        },
      ),
    );
  }

  /// Whether an ad is available to be shown.
  bool get isAdAvailable {
    return _appOpenAd != null;
  }

  bool _isAdExpired() {
    if (_appOpenLoadTime == null) return true;
    // App Open ads expire after 4 hours
    return DateTime.now().difference(_appOpenLoadTime!).inHours >= 4;
  }

  /// Shows the ad, if one exists and is not already being shown.
  void showAdIfAvailable({VoidCallback? onAdDismissed}) {
    if (AdEligibilityService.isAdFree) {
      debugPrint('Ad-Free is active. Skipping AppOpenAd show.');
      onAdDismissed?.call();
      return;
    }

    if (AdNetworkController.instance.activeNetwork != AdNetworkType.admob) {
      debugPrint('AdMob is not active. Skipping AppOpenAd show.');
      onAdDismissed?.call();
      return;
    }

    try {
      if (FirebaseAuth.instance.currentUser == null || isPaused) {
        debugPrint(
          'User not logged in or ads paused. Skipping AppOpenAd show.',
        );
        onAdDismissed?.call();
        return;
      }
    } catch (_) {
      // Optional eligibility check; fall through to normal ad flow.
    }

    if (!isAdAvailable) {
      debugPrint('Tried to show ad before available.');
      loadAd();
      onAdDismissed?.call();
      return;
    }
    if (_isShowingAd) {
      debugPrint('Tried to show ad while already showing an ad.');
      onAdDismissed?.call();
      return;
    }
    if (_isAdExpired()) {
      debugPrint('Ad expired.');
      _appOpenAd?.dispose();
      _appOpenAd = null;
      loadAd();
      onAdDismissed?.call();
      return;
    }

    // Claim the show synchronously: onAdShowedFullScreenContent arrives
    // later, and a second call in between must not show twice.
    _isShowingAd = true;
    _appOpenAd!.fullScreenContentCallback = FullScreenContentCallback(
      onAdShowedFullScreenContent: (ad) {
        _isShowingAd = true;
        debugPrint('$ad onAdShowedFullScreenContent');
      },
      onAdFailedToShowFullScreenContent: (ad, error) {
        debugPrint('$ad onAdFailedToShowFullScreenContent: $error');
        _isShowingAd = false;
        ad.dispose();
        _appOpenAd = null;
        onAdDismissed?.call();
      },
      onAdDismissedFullScreenContent: (ad) {
        debugPrint('$ad onAdDismissedFullScreenContent');
        _isShowingAd = false;
        ad.dispose();
        _appOpenAd = null;
        loadAd(); // Load a new one right away
        onAdDismissed?.call();
      },
    );
    _appOpenAd!.show();
  }
}

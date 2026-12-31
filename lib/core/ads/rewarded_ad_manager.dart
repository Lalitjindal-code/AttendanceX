import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:unity_ads_plugin/unity_ads_plugin.dart';
import 'ad_eligibility_service.dart';
import 'ad_network_controller.dart';

class RewardedAdManager {
  static final RewardedAdManager instance = RewardedAdManager._internal();
  RewardedAdManager._internal();

  RewardedAd? _rewardedAd;
  bool _isAdLoaded = false;
  bool _isShowingAd = false;
  AdNetworkType? _loadedNetwork;
  AdNetworkType? _loadingNetwork;
  int _loadGeneration = 0;

  final String _realAdMobUnitId = 'ca-app-pub-1540123321445233/5445631850';
  final String _testAdMobUnitIdAndroid =
      'ca-app-pub-3940256099942544/5224354917';
  final String _testAdMobUnitIdIOS = 'ca-app-pub-3940256099942544/1712485313';

  final String _unityAdUnitIdAndroid = 'Rewarded_Android';
  final String _unityAdUnitIdIOS = 'Rewarded_iOS';

  String get _adMobUnitId {
    if (kIsWeb || Platform.isWindows) return '';
    if (kDebugMode) {
      return Platform.isAndroid ? _testAdMobUnitIdAndroid : _testAdMobUnitIdIOS;
    }
    return _realAdMobUnitId;
  }

  String get _unityAdUnitId {
    return Platform.isAndroid ? _unityAdUnitIdAndroid : _unityAdUnitIdIOS;
  }

  bool get isLoaded =>
      _isAdLoaded &&
      _loadedNetwork == AdNetworkController.instance.activeNetwork;

  void loadAd() {
    if (kIsWeb || Platform.isWindows) return;
    if (AdEligibilityService.isAdmin) return;
    final network = AdNetworkController.instance.activeNetwork;
    if (_loadingNetwork == network) return;
    if (_isAdLoaded && _loadedNetwork == network) return;
    if (_isAdLoaded && _loadedNetwork != network) {
      _isAdLoaded = false;
      _loadedNetwork = null;
    }
    _loadingNetwork = network;
    // A callback from a superseded load (network flipped mid-flight)
    // must not clobber the newer load's state.
    final generation = ++_loadGeneration;

    if (network == AdNetworkType.admob) {
      _loadAdMobAd(generation);
    } else {
      _loadUnityAd(generation);
    }
  }

  void _loadAdMobAd(int generation) {
    RewardedAd.load(
      adUnitId: _adMobUnitId,
      request: const AdRequest(),
      rewardedAdLoadCallback: RewardedAdLoadCallback(
        onAdLoaded: (ad) {
          if (generation != _loadGeneration) {
            ad.dispose();
            return;
          }
          debugPrint('AdMob RewardedAd loaded.');
          _rewardedAd = ad;
          _isAdLoaded = true;
          _loadedNetwork = AdNetworkType.admob;
          _loadingNetwork = null;
        },
        onAdFailedToLoad: (error) {
          if (generation != _loadGeneration) return;
          debugPrint('AdMob RewardedAd failed to load: $error');
          _rewardedAd = null;
          _isAdLoaded = false;
          _loadedNetwork = null;
          _loadingNetwork = null;
        },
      ),
    );
  }

  void _loadUnityAd(int generation) {
    UnityAds.load(
      placementId: _unityAdUnitId,
      onComplete: (placementId) {
        if (generation != _loadGeneration) return;
        debugPrint('Unity RewardedAd loaded: $placementId');
        _isAdLoaded = true;
        _loadedNetwork = AdNetworkType.unity;
        _loadingNetwork = null;
      },
      onFailed: (placementId, error, message) {
        if (generation != _loadGeneration) return;
        debugPrint('Unity RewardedAd failed to load: $error $message');
        _isAdLoaded = false;
        _loadedNetwork = null;
        _loadingNetwork = null;
      },
    );
  }

  void showAdIfAvailable({
    required VoidCallback onRewardEarned,
    required VoidCallback onCompletion,
  }) {
    if (AdEligibilityService.isAdmin || !isLoaded || _isShowingAd) {
      onCompletion();
      return;
    }

    _isShowingAd = true;
    final network = _loadedNetwork;

    if (network == AdNetworkType.admob) {
      _showAdMobAd(onRewardEarned, onCompletion);
    } else {
      _showUnityAd(onRewardEarned, onCompletion);
    }
  }

  void _showAdMobAd(VoidCallback onRewardEarned, VoidCallback onCompletion) {
    if (_rewardedAd == null) {
      _isShowingAd = false;
      onCompletion();
      return;
    }

    _rewardedAd!.fullScreenContentCallback = FullScreenContentCallback(
      onAdShowedFullScreenContent: (ad) {},
      onAdDismissedFullScreenContent: (ad) {
        _isShowingAd = false;
        ad.dispose();
        _rewardedAd = null;
        _isAdLoaded = false;
        _loadedNetwork = null;
        onCompletion();
        loadAd(); // Preload next one
      },
      onAdFailedToShowFullScreenContent: (ad, error) {
        debugPrint('AdMob RewardedAd failed to show: $error');
        _isShowingAd = false;
        ad.dispose();
        _rewardedAd = null;
        _isAdLoaded = false;
        _loadedNetwork = null;
        onCompletion();
        loadAd(); // Retry preload
      },
    );

    _rewardedAd!.show(
      onUserEarnedReward: (AdWithoutView ad, RewardItem reward) {
        onRewardEarned();
      },
    );
  }

  void _showUnityAd(VoidCallback onRewardEarned, VoidCallback onCompletion) {
    UnityAds.showVideoAd(
      placementId: _unityAdUnitId,
      onStart: (placementId) => debugPrint('Unity ad started'),
      onClick: (placementId) => debugPrint('Unity ad clicked'),
      onSkipped: (placementId) {
        debugPrint('Unity ad skipped');
        _isShowingAd = false;
        _isAdLoaded = false;
        _loadedNetwork = null;
        onCompletion();
        loadAd();
      },
      onComplete: (placementId) {
        debugPrint('Unity ad completed');
        _isShowingAd = false;
        _isAdLoaded = false;
        onRewardEarned();
        onCompletion();
        loadAd();
      },
      onFailed: (placementId, error, message) {
        debugPrint('Unity ad failed to show: $message');
        _isShowingAd = false;
        _isAdLoaded = false;
        _loadedNetwork = null;
        onCompletion();
        loadAd();
      },
    );
  }
}

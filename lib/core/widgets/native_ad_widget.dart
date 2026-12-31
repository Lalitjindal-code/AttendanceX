import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../ads/providers/ad_free_provider.dart';
import '../ads/ad_eligibility_service.dart';
import '../ads/ad_network_controller.dart';
import '../theme/app_color_scheme.dart';

class NativeAdWidget extends ConsumerStatefulWidget {
  const NativeAdWidget({super.key});

  @override
  ConsumerState<NativeAdWidget> createState() => _NativeAdWidgetState();
}

class _NativeAdWidgetState extends ConsumerState<NativeAdWidget> {
  NativeAd? _nativeAd;
  bool _nativeAdIsLoaded = false;

  final String _realAdUnitId =
      'ca-app-pub-1540123321445233/3965029224'; // Using a generic one
  final String _testAdUnitIdAndroid = 'ca-app-pub-3940256099942544/2247696110';
  final String _testAdUnitIdIOS = 'ca-app-pub-3940256099942544/3986624511';

  @override
  void initState() {
    super.initState();
    AdNetworkController.instance.networkNotifier.addListener(_onNetworkChanged);
    _loadAd();
  }

  void _onNetworkChanged() {
    if (!mounted) return;
    if (AdNetworkController.instance.activeNetwork == AdNetworkType.admob) {
      if (_nativeAd == null) _loadAd();
    } else {
      _nativeAd?.dispose();
      setState(() {
        _nativeAd = null;
        _nativeAdIsLoaded = false;
      });
    }
  }

  void _loadAd() {
    if (_nativeAd != null) return;
    if (kIsWeb || Platform.isWindows) return;
    if (AdEligibilityService.isAdFree) return;

    // Only load native ads if AdMob is the active network
    if (AdNetworkController.instance.activeNetwork != AdNetworkType.admob) {
      return;
    }

    _nativeAd = NativeAd(
      adUnitId: kDebugMode
          ? (Platform.isAndroid ? _testAdUnitIdAndroid : _testAdUnitIdIOS)
          : _realAdUnitId,
      request: const AdRequest(),
      listener: NativeAdListener(
        onAdLoaded: (Ad ad) {
          debugPrint('NativeAd loaded.');
          if (!mounted) {
            ad.dispose();
            return;
          }
          setState(() {
            _nativeAdIsLoaded = true;
          });
        },
        onAdFailedToLoad: (Ad ad, LoadAdError error) {
          debugPrint('NativeAd failedToLoad: $error');
          ad.dispose();
          if (mounted) {
            setState(() {
              _nativeAd = null;
              _nativeAdIsLoaded = false;
            });
          } else {
            _nativeAd = null;
            _nativeAdIsLoaded = false;
          }
        },
        onAdOpened: (Ad ad) => debugPrint('NativeAd onAdOpened.'),
        onAdClosed: (Ad ad) => debugPrint('NativeAd onAdClosed.'),
      ),
      nativeTemplateStyle: NativeTemplateStyle(
        templateType: TemplateType.medium,
        mainBackgroundColor: const Color(0xFF141820),
        callToActionTextStyle: NativeTemplateTextStyle(
          size: 16.0,
          textColor: Colors.white,
          backgroundColor: AppColorScheme.seedColor,
          style: NativeTemplateFontStyle.bold,
        ),
        primaryTextStyle: NativeTemplateTextStyle(
          textColor: Colors.white,
          backgroundColor: Colors.transparent,
        ),
        secondaryTextStyle: NativeTemplateTextStyle(
          textColor: Colors.white70,
          backgroundColor: Colors.transparent,
        ),
        tertiaryTextStyle: NativeTemplateTextStyle(
          textColor: Colors.white70,
          backgroundColor: Colors.transparent,
        ),
      ),
    )..load();
  }

  @override
  void dispose() {
    AdNetworkController.instance.networkNotifier.removeListener(
      _onNetworkChanged,
    );
    _nativeAd?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isAdFree = ref.watch(adFreeProvider);
    final isAdMobActive =
        AdNetworkController.instance.networkNotifier.value ==
        AdNetworkType.admob;

    ref.listen(adFreeProvider, (_, next) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        if (next) {
          _nativeAd?.dispose();
          setState(() {
            _nativeAd = null;
            _nativeAdIsLoaded = false;
          });
        } else if (_nativeAd == null) {
          _loadAd();
        }
      });
    });
    if (isAdFree) return const SizedBox.shrink();

    if (!_nativeAdIsLoaded ||
        _nativeAd == null ||
        kIsWeb ||
        Platform.isWindows ||
        !isAdMobActive) {
      return const SizedBox.shrink();
    }

    return ConstrainedBox(
      constraints: const BoxConstraints(
        minWidth: 320,
        minHeight: 320,
        maxWidth: 400,
        maxHeight: 400,
      ),
      child: AdWidget(ad: _nativeAd!),
    );
  }
}

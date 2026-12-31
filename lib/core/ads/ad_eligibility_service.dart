import '../../services/preferences_service.dart';

/// Pure static service that acts as the absolute source of truth for Ad Eligibility.
class AdEligibilityService {
  static bool _isAdmin = false;

  /// Whether the currently signed-in user has admin ad exemption.
  static bool get isAdmin => _isAdmin;

  /// Updates the admin ad-exemption flag for the active session.
  static void setAdmin(bool value) {
    _isAdmin = value;
  }

  /// Evaluates whether the user is currently in an ad-free state.
  ///
  /// Admins are always ad-free. For other users, this depends on the ISO-8601
  /// timestamp string `keyAdFreeUntil` stored in [PreferencesService].
  static bool get isAdFree {
    if (_isAdmin) return true;

    final adFreeUntilStr = PreferencesService.instance.getStringNullable(
      PreferencesService.keyAdFreeUntil,
    );
    if (adFreeUntilStr == null) return false;

    final adFreeUntil = DateTime.tryParse(adFreeUntilStr);
    if (adFreeUntil == null) return false;

    return DateTime.now().isBefore(adFreeUntil);
  }

  /// Grants the 24-hour ad-free reward.
  ///
  /// This must ONLY be called from the `onUserEarnedReward` callback
  /// provided by the Google Mobile Ads SDK.
  static Future<void> grantReward() async {
    final candidate = DateTime.now().add(const Duration(hours: 24));
    final existing = DateTime.tryParse(
      PreferencesService.instance.getStringNullable(
            PreferencesService.keyAdFreeUntil,
          ) ??
          '',
    );
    // Never shorten a longer existing grant.
    final until = (existing != null && existing.isAfter(candidate))
        ? existing
        : candidate;
    await PreferencesService.instance.setString(
      PreferencesService.keyAdFreeUntil,
      until.toIso8601String(),
    );
  }
}

import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../ad_eligibility_service.dart';

/// Provider exposing the current Ad-Free state to the UI.
///
/// Refreshes periodically so expired 24-hour rewards update the UI.
/// Admin ad-exemption is synced by the app entry point (main.dart listens
/// to the auth feature's admin provider) so core never imports features.
final adFreeProvider = StateNotifierProvider<AdFreeNotifier, bool>(
  (ref) => AdFreeNotifier(),
);

class AdFreeNotifier extends StateNotifier<bool> {
  Timer? _timer;

  AdFreeNotifier() : super(AdEligibilityService.isAdFree) {
    _startTimer();
  }

  void _startTimer() {
    // Check every minute if the status has changed (expired).
    _timer = Timer.periodic(const Duration(minutes: 1), (_) {
      final currentStatus = AdEligibilityService.isAdFree;
      if (state != currentStatus) {
        state = currentStatus;
      }
    });
  }

  /// Applies admin ad-exemption pushed by the app entry point.
  void syncAdminExemption(bool isAdmin) {
    AdEligibilityService.setAdmin(isAdmin);
    refresh();
  }

  /// Manually force a re-evaluation (e.g. immediately after reward is earned)
  void refresh() {
    state = AdEligibilityService.isAdFree;
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}

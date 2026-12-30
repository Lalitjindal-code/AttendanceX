import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../features/auth/providers/auth_provider.dart';
import '../ad_eligibility_service.dart';

/// Provider exposing the current Ad-Free state to the UI.
///
/// Automatically keeps admin ad-exemption in sync with [adminAccessProvider]
/// and refreshes periodically so expired 24-hour rewards update the UI.
final adFreeProvider = StateNotifierProvider<AdFreeNotifier, bool>((ref) {
  final initialAdmin = ref.read(adminAccessProvider).valueOrNull;
  if (initialAdmin != null) {
    AdEligibilityService.setAdmin(initialAdmin);
  }
  final notifier = AdFreeNotifier();
  ref.listen<AsyncValue<bool>>(adminAccessProvider, (_, next) {
    final isAdmin = next.valueOrNull;
    if (isAdmin != null) {
      AdEligibilityService.setAdmin(isAdmin);
      notifier.refresh();
    }
  });
  return notifier;
});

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

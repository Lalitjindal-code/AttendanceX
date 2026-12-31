import 'dart:async' show unawaited;

import 'package:flutter/services.dart';

/// Consistent haptic feedback. Fire-and-forget by design: callers must
/// never block UI work on a platform haptic, so these return void and
/// swallow platform errors instead of leaking unawaited futures.
class Haptics {
  const Haptics._();

  static void _fire(Future<void> Function() effect) {
    unawaited(effect().catchError((Object _) {}));
  }

  /// Small interactions like toggling a switch or selecting a chip.
  static void selection() => _fire(HapticFeedback.selectionClick);

  /// Successful actions like marking attendance or completing a task.
  static void light() => _fire(HapticFeedback.lightImpact);

  /// More significant actions, like opening a bottom sheet.
  static void medium() => _fire(HapticFeedback.mediumImpact);

  /// Destructive actions or errors.
  static void heavy() => _fire(HapticFeedback.heavyImpact);
}

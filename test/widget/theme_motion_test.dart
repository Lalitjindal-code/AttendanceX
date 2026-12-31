import 'package:attendify/core/constants/app_durations.dart';
import 'package:attendify/core/theme/app_color_scheme.dart';
import 'package:attendify/features/dashboard/widgets/header_illustration.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Theme foregrounds stay readable on their surfaces', () {
    for (final s in [
      AppColorScheme.light,
      AppColorScheme.dark,
      AppColorScheme.amoled,
    ]) {
      for (final (ink, paper) in [
        (s.onPrimary, s.primary),
        (s.onSecondary, s.secondary),
        (s.onTertiary, s.tertiary),
        (s.onError, s.error),
        (s.onSurface, s.surface),
        (s.onSurfaceVariant, s.surfaceContainerLow),
      ]) {
        final a = ink.computeLuminance() + .05;
        final b = paper.computeLuminance() + .05;
        expect(
          a > b ? a / b : b / a,
          greaterThanOrEqualTo(4.5),
          reason: '$ink on $paper',
        );
      }
    }
    expect(AppColorScheme.amoled.surface, Colors.black);
  });

  for (final reduced in [false, true]) {
    testWidgets('Sky stops ticking, reduced motion = $reduced', (tester) async {
      await tester.pumpWidget(
        MediaQuery(
          data: MediaQueryData(disableAnimations: reduced),
          child: const Center(child: HeaderIllustration()),
        ),
      );
      if (!reduced) {
        expect(tester.binding.transientCallbackCount, greaterThan(0));
        await tester.pump(const Duration(seconds: 1));
        expect(tester.binding.transientCallbackCount, greaterThan(0));
        await tester.pump(AppDurations.skyEntrance);
      }
      expect(tester.binding.transientCallbackCount, 0);
    });
  }
}

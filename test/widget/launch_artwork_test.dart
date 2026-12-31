import 'package:attendify/features/splash/screens/launch_artwork.dart';
import 'package:attendify/core/theme/app_theme.dart';
import 'package:attendify/features/splash/screens/animated_splash_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('The same three points travel from the throw to the final check', () {
    expect(CheckInMotion.flight(180).dy, lessThan(0));
    expect(CheckInMotion.flight(320), CheckInMotion.start);
    for (var i = 0; i < 3; i++) {
      expect(const CheckInMotion(320).point(i), CheckInMotion.start);
      expect(const CheckInMotion(615).point(i).dy.abs(), lessThan(14));
      expect(const CheckInMotion(965).point(i), CheckInMotion.tick[i]);
      expect(const CheckInMotion(1175).point(i), CheckInMotion.docked[i]);
      for (var ms = 321; ms <= 1750; ms++) {
        final delta =
            CheckInMotion(ms.toDouble()).point(i) -
            CheckInMotion(ms - 1.0).point(i);
        expect(
          delta.distance,
          lessThan(2.5),
          reason: 'Stroke discontinuity at $ms ms',
        );
      }
    }
  });
  testWidgets('AMOLED cutout matches the unlit background', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: SplashArtwork(dark: true, amoled: true)),
    );
    final mark = find.byWidgetPredicate(
      (w) => w is CustomPaint && w.painter is AttendifyLogoPainter,
    );
    expect(
      (tester.widget<CustomPaint>(mark).painter! as AttendifyLogoPainter)
          .background,
      Colors.black,
    );
  });
  test('Pen trace is anchored while the tip moves and the stroke tapers', () {
    const early = CheckInMotion(430), full = CheckInMotion(615);
    expect(early.trace(.2), full.trace(.2));
    expect(full.trace(.18).dy, greaterThan(2));
    expect(full.trace(.5).dy, lessThan(-2));
    expect(CheckInMotion.pressure(.5), greaterThan(CheckInMotion.pressure(0)));
    expect(full.point(2), CheckInMotion.end);
  });
  test('String flexes between fixed ends and settles before docking', () {
    const wave = CheckInMotion(655);
    expect(wave.deflection(0), 0);
    expect(wave.deflection(1), 0);
    expect(wave.deflection(.5), greaterThan(2));
    expect(const CheckInMotion(850).deflection(.5), 0);
  });
  test('Badge reaches exactly 15 percent overshoot', () {
    expect(AttendifyLogoPainter.badgeScale(975), 0);
    expect(AttendifyLogoPainter.badgeScale(1175), 1.15);
    expect(AttendifyLogoPainter.badgeScale(1300), 1);
  });
  for (final dark in [false, true]) {
    testWidgets('One check-in, brand reveal and handoff, dark=$dark', (
      tester,
    ) async {
      var taps = 0, done = 0;
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'HapticFeedback.vibrate' &&
            call.arguments == 'HapticFeedbackType.lightImpact') {
          taps++;
        }
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );
      Widget app(bool ready) => MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(
            platformBrightness: dark ? Brightness.dark : Brightness.light,
            textScaler: const TextScaler.linear(2),
          ),
          child: Center(
            child: SizedBox(
              width: 230,
              height: 240,
              child: AnimatedSplashScreen(
                amoled: false,
                ready: ready,
                onAnimationComplete: () => done++,
                child: const Text('Destination'),
              ),
            ),
          ),
        ),
      );
      await tester.pumpWidget(app(!dark));
      final mark = find.byWidgetPredicate(
        (w) => w is CustomPaint && w.painter is AttendifyLogoPainter,
      );
      final paint =
          tester.widget<CustomPaint>(mark).painter! as AttendifyLogoPainter;
      expect(paint.background, dark ? const Color(0xff0e1116) : Colors.white);
      final fades = find.descendant(
        of: find.byType(AnimatedSplashScreen),
        matching: find.byType(FadeTransition),
      );
      final letterFades = find.descendant(
        of: find.byType(Row),
        matching: find.byType(FadeTransition),
      );
      double opacity(Finder f) =>
          tester.widget<FadeTransition>(f).opacity.value;
      const hapticMs = 1150 ~/ AnimatedSplashScreen.defaultPlaybackRate;
      await tester.pump(const Duration(milliseconds: hapticMs - 1));
      expect(taps, 0);
      expect(done, 0);
      expect(
        AnimatedSplashScreen.duration,
        const Duration(
          milliseconds:
              AnimatedSplashScreen.timelineMs ~/
              AnimatedSplashScreen.defaultPlaybackRate,
        ),
      );
      await tester.pump(const Duration(milliseconds: 2));
      expect(
        taps,
        1,
        reason:
            'clock ${paint.clock.value} lifecycle ${tester.binding.lifecycleState}',
      );
      expect(opacity(letterFades.last), 0);
      await tester.pump(const Duration(milliseconds: 550));
      expect(
        opacity(letterFades.first),
        greaterThan(opacity(letterFades.last)),
      );
      expect(opacity(letterFades.last), inExclusiveRange(0, 1));
      await tester.pump(const Duration(milliseconds: 500));
      expect(opacity(letterFades.last), 1);
      if (dark) {
        await tester.pump(AnimatedSplashScreen.duration);
        expect(done, 0);
        expect(opacity(fades.first), 1);
        await tester.pumpWidget(app(true));
      }
      await tester.pump(const Duration(milliseconds: 250));
      expect(opacity(fades.first), inExclusiveRange(0, 1));
      await tester.pumpAndSettle();
      expect(done, 1);
      expect(
        taps,
        1,
        reason:
            'clock ${paint.clock.value} lifecycle ${tester.binding.lifecycleState}',
      );
      expect(find.byType(SplashArtwork), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }
  testWidgets('Reduced motion skips artwork and preserves destination', (
    tester,
  ) async {
    var done = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: AnimatedSplashScreen(
            onAnimationComplete: () => done++,
            child: const Text('Destination'),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(done, 1);
    expect(find.byType(SplashArtwork), findsNothing);
    expect(find.text('Destination'), findsOneWidget);
  });
  testWidgets(
    'Session bootstrap retains one splash and releases the destination',
    (tester) async {
      LaunchHost.complete = false;
      LaunchHost.ready.value = false;
      addTearDown(() {
        LaunchHost.ready.value = false;
        LaunchHost.complete = false;
      });
      await tester.pumpWidget(const LaunchHost(session: SizedBox.expand()));
      final state = tester.state(find.byType(AnimatedSplashScreen));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpWidget(
        const LaunchHost(session: MaterialApp(home: Text('Ready'))),
      );
      expect(tester.state(find.byType(AnimatedSplashScreen)), same(state));
      await tester.pump(AnimatedSplashScreen.duration);
      expect(LaunchHost.complete, isFalse);
      LaunchHost.ready.value = true;
      await tester.pumpAndSettle();
      expect(LaunchHost.complete, isTrue);
      expect(find.byType(SplashArtwork), findsNothing);
    },
  );
  testWidgets('Dispose mid-animation cancels completion', (tester) async {
    var calls = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: AnimatedSplashScreen(
          onAnimationComplete: () => calls++,
          child: const SizedBox.expand(),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 230));
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(AnimatedSplashScreen.duration);
    expect(calls, 0);
    expect(tester.takeException(), isNull);
  });
  test('All themes use bundled typography', () {
    for (final theme in [AppTheme.light, AppTheme.dark, AppTheme.amoled]) {
      expect(theme.textTheme.bodyMedium!.fontFamily, 'PlusJakartaSans');
      expect(theme.textTheme.headlineLarge!.fontFamily, 'PlusJakartaSans');
    }
  });
}

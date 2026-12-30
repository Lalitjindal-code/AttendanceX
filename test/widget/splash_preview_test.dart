import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:attendify/features/splash/screens/animated_splash_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('Render vector timeline and export preview on request', (
    tester,
  ) async {
    const export = bool.fromEnvironment('EXPORT_SPLASH');
    if (export) {
      final loader = FontLoader('PlusJakartaSans')
        ..addFont(rootBundle.load('assets/fonts/PlusJakartaSans.ttf'));
      await tester.runAsync(loader.load);
    }
    final key = GlobalKey();
    await tester.binding.setSurfaceSize(const Size(1200, 400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: RepaintBoundary(
          key: key,
          child: Column(
            children: [
              for (final dark in [false, true])
                Expanded(
                  child: Row(
                    children: [
                      for (final ms in [190, 740, 940, 1120, 1430, 1750])
                        Expanded(
                          child: SplashArtwork(
                            dark: dark,
                            amoled: dark,
                            clock: AlwaysStoppedAnimation(
                              ms / AnimatedSplashScreen.timelineMs,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
    expect(find.byType(SplashArtwork), findsNWidgets(12));
    if (export) {
      final boundary =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      await tester.runAsync(() async {
        final image = await boundary.toImage(pixelRatio: 1.5);
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        await File(
          'build/splash-preview.png',
        ).writeAsBytes(bytes!.buffer.asUint8List());
        image.dispose();
      });
    }
  });

  // Use the production controller and exact Flutter paint output. The review
  // page is a build artifact, never loaded by the application.
  if (const bool.fromEnvironment('EXPORT_MOTION')) {
    testWidgets('Export the real launch sequence at 60 samples per second', (
      tester,
    ) async {
      final loader = FontLoader('PlusJakartaSans')
        ..addFont(rootBundle.load('assets/fonts/PlusJakartaSans.ttf'));
      await tester.runAsync(loader.load);
      await tester.binding.setSurfaceSize(const Size(320, 330));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final sequences = <List<String>>[];
      for (final background in [
        Colors.black,
        const Color(0xff0f172a),
        Colors.white,
      ]) {
        final key = GlobalKey();
        final frames = <String>[];
        var completions = 0;
        await tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: RepaintBoundary(
              key: key,
              child: AnimatedSplashScreen(
                amoled: background == Colors.black,
                brightness: background == Colors.white
                    ? Brightness.light
                    : Brightness.dark,
                onAnimationComplete: () => completions++,
                child: ColoredBox(color: background),
              ),
            ),
          ),
        );
        var us = 0;
        for (
          var frame = 0;
          frame <= AnimatedSplashScreen.duration.inSeconds * 60;
          frame++
        ) {
          final next = (frame * 1000000 / 60).round();
          if (frame > 0) await tester.pump(Duration(microseconds: next - us));
          us = next;
          final boundary =
              key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
          await tester.runAsync(() async {
            final image = await boundary.toImage(pixelRatio: 1.5);
            try {
              final data = await image.toByteData(
                format: ui.ImageByteFormat.png,
              );
              frames.add(base64Encode(data!.buffer.asUint8List()));
            } finally {
              image.dispose();
            }
          });
          expect(tester.takeException(), isNull);
        }
        await tester.pumpAndSettle();
        expect(completions, 1);
        expect(frames, hasLength(241));
        sequences.add(frames);
      }
      final template = await tester.runAsync(
        () => File('tool/splash_review.html').readAsString(),
      );
      await tester.runAsync(
        () => File('build/attendify-motion.html').writeAsString(
          template!.replaceFirst('/*FRAMES*/', jsonEncode(sequences)),
        ),
      );
    });
  }
}

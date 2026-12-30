import 'package:flutter/material.dart';
import 'animated_splash_screen.dart';

/// One controller spans Firebase startup, database opening and router creation.
/// Replacing the session still unmounts the previous account before Isar closes.
class LaunchHost extends StatelessWidget {
  const LaunchHost({super.key, required this.session});
  final Widget session;
  static final ready = ValueNotifier(false);
  static bool complete = false;
  // Read the last session's visual preferences once, before the first frame.
  static Brightness? brightness;
  static bool amoled = true;
  static double playbackRate = AnimatedSplashScreen.defaultPlaybackRate;

  @override
  Widget build(BuildContext context) => Directionality(
        textDirection: TextDirection.ltr,
        child: ValueListenableBuilder<bool>(
          valueListenable: ready,
          child: session,
          builder: (context, canExit, child) => AnimatedSplashScreen(
            brightness: brightness,
            amoled: amoled,
            playbackRate: playbackRate,
            ready: canExit,
            onAnimationComplete: () {
              complete = true;
            },
            child: child!,
          ),
        ),
      );
}

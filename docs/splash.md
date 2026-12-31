# Attendify launch animation

The Flutter entry point is already wired. Run from the Attendify project root with the Flutter SDK and Android device configured.

```powershell
flutter pub get
flutter run
```

Use a cold launch. Hot reload preserves the current session and does not replay the animation.

## Wiring

1. In `lib/main.dart`, call `WidgetsFlutterBinding.ensureInitialized()`, then `_showLaunch()` after loading saved appearance preferences and before opening Firebase or Isar. This mounts `LaunchHost` with a full-size placeholder while Firebase and Isar initialize.
2. Keep `LaunchHost` as the root in `_openSession`. Pass the keyed `ProviderScope` containing `AttendifyApp` as its session. The key belongs on the provider scope so the same animation clock continues through account initialization.
3. In `lib/navigation/app_router.dart`, keep `initialLocation: AppRoutes.splash` and map `AppRoutes.splash` to `const SplashScreen()`. This route owns consent, ad startup and restore. It requests `context.go(AppRoutes.dashboard)` and the existing router handles login and onboarding redirects.
4. The router delegate listener in `AttendifyApp` releases `LaunchHost.ready` after a destination frame. A restore prompt or app lock also releases the overlay so the user can interact. Keep these paths intact.
5. In `lib/features/splash/screens/launch_artwork.dart`, the host passes the live session underneath `AnimatedSplashScreen`. The single `onAnimationComplete` callback records completion. The destination is mounted before the cross-fade, so a second navigation push inside this callback would duplicate the route.
6. Keep the bundled PlusJakartaSans family registered in `pubspec.yaml`. The wordmark uses `AppConfig.appName`. Android launch backgrounds and the Android 12 launch dot live under `android/app/src/main/res`. Regenerating native splash resources may replace them.

## Motion sequence

| Time in ms | Action |
| --- | --- |
| 0–320 | A glowing point follows a ballistic arc and turns into a thin trail. |
| 320–615 | The moving point draws a five-stop timeline with a handwritten curve and tapered pen pressure. |
| 615–965 | The string flexes, a highlight runs along it and the line folds into a checkmark. |
| 965–1320 | The checkmark moves into the teal badge. The A grows from behind it. A single light impact and a ripple begin at 1150 ms. |
| 1250–1750 | Letters rise and fade in at 26 ms intervals, followed by a short hold. |
| 1750–2000 | The finished artwork fades over the ready destination. |

The painter samples absolute time. The static preview and reduced-motion state use the same vector geometry. The saved theme determines the background. A system theme follows platform brightness, and the AMOLED option uses pure black when dark.

## Timing and checks

The controller timeline draws the logo and wordmark over 1750 ms and fades over the last 250 ms. Wall-clock time is longer: playbackRate is 0.3 on first launch (about 6.7 s for the full 2000 ms timeline) and 0.6 on returning launches (about 3.3 s), unless the destination/lock/restore prompt releases the overlay earlier. A slow session holds the completed mark at 1750 ms without a repeating timer. The operating system launch window, consent UI, ads and external services can add wall-clock time. Reduced motion skips the timeline and haptic.

```powershell
flutter test test/widget/launch_artwork_test.dart
flutter test --dart-define=EXPORT_SPLASH=true --dart-define=EXPORT_MOTION=true test/widget/splash_preview_test.dart
flutter build apk --debug
```

The preview test writes `build/splash-preview.png`. Columns show 190, 740, 940, 1120, 1430 and 1750 ms in light and AMOLED modes. Open `build/attendify-motion.html` for a standalone interactive viewer with all three themes. Each theme includes 121 time samples from 0 to 2000 ms, including both endpoints. The preview fades to a solid surface to avoid embedding account data. Neither the PNGs nor the viewer ship in the APK.

![Flutter-rendered timeline](splash-preview.png)

For frame pacing, connect a physical Android device, run `flutter run --profile --start-paused`, open DevTools Performance, start recording and resume. Inspect the UI and raster timelines for frames exceeding 16.67 ms at 60 Hz. Repeat cold launches in both themes and with reduced motion. Check a signed-out account, an unlocked returning account, app lock and a restore prompt. Automated timing tests use a simulated clock and do not establish hardware FPS.

import 'dart:io' show Platform;
import 'dart:ui';
import 'package:flutter/foundation.dart' show kIsWeb, kReleaseMode;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:attendify/firebase_options.dart';

final firebaseInitProvider = FutureProvider<FirebaseApp?>((ref) async {
  if (!kIsWeb && Platform.isWindows) {
    return null;
  }

  // A Firebase init failure must not block the app: local data opens
  // offline and every Firebase-backed feature checks for a null app.
  FirebaseApp? app;
  try {
    app = Firebase.apps.isNotEmpty
        ? Firebase.app()
        : await Firebase.initializeApp(
            options: DefaultFirebaseOptions.currentPlatform,
          );
  } catch (_) {
    return null;
  }

  if (kReleaseMode && !kIsWeb && (Platform.isAndroid || Platform.isIOS)) {
    final previousFlutterHandler = FlutterError.onError;
    FlutterError.onError = (details) {
      FirebaseCrashlytics.instance.recordFlutterError(details);
      previousFlutterHandler?.call(details);
    };
    PlatformDispatcher.instance.onError = (error, stack) {
      // Record as non-fatal: marking every async error fatal/swallowed
      // hides persistence failures from users and crash triage.
      FirebaseCrashlytics.instance.recordError(error, stack, fatal: false);
      return true;
    };
  }

  return app;
});

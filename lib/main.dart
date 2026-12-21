import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'firebase_options.dart';
import 'dart:io' show Platform;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/config/app_config.dart';
import 'core/theme/app_theme.dart';
import 'features/splash/screens/launch_artwork.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter/foundation.dart'
    show LicenseRegistry, LicenseEntryWithLineBreaks;
import 'database/isar_service.dart';
import 'database/repositories/subject_repository.dart';
import 'features/settings/providers/settings_provider.dart';
import 'features/notifications/providers/notification_provider.dart';
import 'navigation/app_router.dart';
import 'navigation/app_routes.dart';
import 'services/preferences_service.dart';
import 'services/notification_service.dart';
import 'features/sync/services/firebase_sync_service.dart';
import 'features/security/widgets/app_lock_wrapper.dart';
import 'services/widget_service.dart';
import 'package:home_widget/home_widget.dart';
import 'core/providers/firebase_provider.dart';
import 'services/fcm_service.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(() async* {
    for (final family in ['Inter', 'PlusJakartaSans']) {
      final text = await rootBundle.loadString('assets/fonts/$family-OFL.txt');
      yield LicenseEntryWithLineBreaks([family], text);
    }
  });

  await PreferencesService.instance.initialize();
  final visualPrefs = PreferencesService.instance.prefs;
  final last = visualPrefs.getString('session_namespace') ?? '';
  LaunchHost.brightness =
      switch (visualPrefs.getString(last + PreferencesService.keyThemeMode)) {
    'light' => Brightness.light,
    'dark' => Brightness.dark,
    _ => null,
  };
  LaunchHost.amoled =
      visualPrefs.getBool(last + PreferencesService.keyIsAmoled) ?? true;
  _showLaunch();
  if (!kIsWeb && !Platform.isWindows) {
    await HomeWidget.registerInteractivityCallback(widgetInteractiveCallback);
  }

  if (!kIsWeb && Platform.isWindows) {
    await _openSession(null);
    return;
  }
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  final auth = FirebaseAuth.instance;
  final prefs = PreferencesService.instance.prefs;
  // Only the session already present at upgrade may keep the original database.
  if (!prefs.containsKey('legacy_owner')) {
    await prefs.setString('legacy_owner', auth.currentUser?.uid ?? '');
  }
  await for (final user in auth.authStateChanges()) {
    try {
      await _openSession(user?.uid);
    } catch (error, stack) {
      FlutterError.reportError(
          FlutterErrorDetails(exception: error, stack: stack));
      runApp(const MaterialApp(
          home: Scaffold(
              body: Center(
                  child: Text(
                      'Unable to open local data. Please restart Attendify.')))));
    }
  }
}

void _showLaunch() {
  runApp(LaunchHost(
      session: LaunchHost.complete
          ? MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: AppTheme.light,
              darkTheme: AppTheme.dark,
              home: const Scaffold(
                  body: Center(child: CircularProgressIndicator())))
          : const SizedBox.expand()));
}

Future<void> _openSession(String? uid) async {
  final store = PreferencesService.instance;
  final raw = store.prefs;
  final legacy = uid != null && raw.getString('legacy_owner') == uid;
  final name = legacy
      ? AppConfig.isarDbName
      : (uid == null
          ? 'signed_out'
          : 'account_${sha256.convert(utf8.encode(uid))}');
  _showLaunch();
  await WidgetsBinding.instance.endOfFrame;
  await IsarService.instance.close();
  if (raw.getString('session_uid') != uid || uid == null) {
    try {
      await NotificationService.instance.cancelAllNotifications();
    } catch (_) {}
    try {
      await WidgetService.instance.clear();
    } catch (_) {}
  }
  await raw.remove('session_uid');
  store.namespace = legacy ? '' : '$name.';
  await IsarService.instance.initialize(name: name);
  await raw.setString('session_store', name);
  await raw.setString('session_namespace', store.namespace);
  if (uid != null) await raw.setString('session_uid', uid);
  if (!kIsWeb &&
      !Platform.isWindows &&
      FirebaseAuth.instance.currentUser?.uid != uid) {
    return;
  }

  // Set Dark and AMOLED theme configuration as default on first startup launch
  final prefs = PreferencesService.instance;
  if (!prefs.containsKey(PreferencesService.keyThemeMode)) {
    await prefs.setString(PreferencesService.keyThemeMode, 'dark');
  }
  if (!prefs.containsKey(PreferencesService.keyIsAmoled)) {
    await prefs.setBool(PreferencesService.keyIsAmoled, true);
  }

  // Migration for existing users: disable tutorials if they've already onboarded
  if (prefs.getBool(PreferencesService.keyIsOnboardingComplete,
      defaultValue: false)) {
    if (!prefs.containsKey(PreferencesService.keyTutorialsMigrated)) {
      await Future.wait([
        prefs.setBool(PreferencesService.keyHasShownDashboardTutorial, true),
        prefs.setBool(PreferencesService.keyHasShownSubjectsTutorial, true),
        prefs.setBool(PreferencesService.keyHasShownPlannerTutorial, true),
        prefs.setBool(PreferencesService.keyHasShownScheduleTutorial, true),
        prefs.setBool(PreferencesService.keyHasShownMoreTutorial, true),
        prefs.setBool(PreferencesService.keyHasShownAnalyticsTutorial, true),
        prefs.setBool(PreferencesService.keyHasShownCalendarTutorial, true),
        prefs.setBool(PreferencesService.keyHasShownFeedbackTutorial, true),
        prefs.setBool(PreferencesService.keyHasShownBottomNavTutorial, true),
        prefs.setBool(PreferencesService.keyHasShownSettingsTutorial, true),
        prefs.setBool(PreferencesService.keyTutorialsMigrated, true),
      ]);
    }
  }

  runApp(LaunchHost(
      session: ProviderScope(
    key: UniqueKey(),
    child: const AttendifyApp(),
  )));

  // Defer non-critical background services to run after the first frame has painted
  WidgetsBinding.instance.addPostFrameCallback((_) {
    if (uid == null) return;
    final bool notificationsEnabled = PreferencesService.instance.getBool(
      PreferencesService.keyNotificationsEnabled,
      defaultValue: true,
    );

    if (notificationsEnabled) {
      NotificationService.instance.init().then((_) {
        NotificationService.instance.requestPermissions();
      });
    }

    // Run DB migrations asynchronously in background
    SubjectRepository(IsarService.instance.isar).migrateNotificationDefaults();

    WidgetService.instance.initialize().then((_) {
      WidgetService.instance.updateWidget();
    });
  });
}

class AttendifyApp extends ConsumerWidget {
  const AttendifyApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Initialize Firebase in the background
    ref.listen(firebaseInitProvider, (_, __) {});
    // Keep the notification orchestrator alive and reacting to changes globally
    if (PreferencesService.instance.prefs.containsKey('session_uid')) {
      ref.listen(notificationOrchestratorProvider, (_, __) {});
    }
    // Keep the Firebase sync orchestrator alive to watch local DB changes
    ref.listen(firebaseSyncOrchestratorProvider, (_, __) {});
    // Keep the FCM token orchestrator alive
    ref.listen(fcmTokenOrchestratorProvider, (_, __) {});

    final router = ref.watch(appRouterProvider); // Generated router provider
    final settings = ref.watch(settingsProvider); // Watches ThemeMode changes

    return MaterialApp.router(
      title: AppConfig.appName,
      debugShowCheckedModeBanner: false,
      themeMode: settings.themeMode,
      theme: AppTheme.light,
      darkTheme: settings.isAmoled ? AppTheme.amoled : AppTheme.dark,
      routerConfig: router,
      builder: (context, child) {
        return ListenableBuilder(
          listenable: router.routerDelegate,
          child: AppLockWrapper(child: child!),
          builder: (context, destination) {
            if (!LaunchHost.ready.value) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (!context.mounted || LaunchHost.ready.value) return;
                final route = router.routerDelegate.currentConfiguration;
                if (settings.isAppLockEnabled ||
                    (route.matches.isNotEmpty &&
                        route.uri.path != AppRoutes.splash)) {
                  LaunchHost.ready.value = true;
                }
              });
            }
            return destination!;
          },
        );
      },
    );
  }
}

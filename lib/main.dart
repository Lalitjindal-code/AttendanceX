import 'dart:async';
import 'core/widgets/startup_recovery.dart';
import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'firebase_options.dart';
import 'dart:io' show Platform;
import 'package:flutter/foundation.dart' show debugPrint, kIsWeb, kDebugMode;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'core/ads/ad_eligibility_service.dart';
import 'core/ads/providers/ad_free_provider.dart';
import 'core/config/app_config.dart';
import 'core/theme/app_theme.dart';
import 'features/auth/providers/auth_provider.dart';
import 'features/splash/screens/launch_artwork.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter/foundation.dart'
    show LicenseRegistry, LicenseEntryWithLineBreaks;
import 'database/isar_service.dart';
import 'database/legacy_claim.dart';
import 'features/settings/providers/settings_provider.dart';
import 'features/notifications/providers/notification_provider.dart';
import 'navigation/app_router.dart';
import 'navigation/app_routes.dart';
import 'services/preferences_service.dart';
import 'services/notification_service.dart';
import 'package:attendify/core/models/reminder_payload.dart';
import 'features/sync/services/firebase_sync_service.dart';
import 'features/security/widgets/app_lock_wrapper.dart';
import 'core/utils/widget_refresh.dart';
import 'services/widget_service.dart';
import 'package:home_widget/home_widget.dart';
import 'core/providers/firebase_provider.dart';
import 'services/fcm_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Release builds must not write ad/FCM/update diagnostics to logcat.
  if (!kDebugMode) debugPrint = (message, {wrapWidth}) {};
  LicenseRegistry.addLicense(() async* {
    for (final family in ['Inter', 'PlusJakartaSans']) {
      final text = await rootBundle.loadString('assets/fonts/$family-OFL.txt');
      yield LicenseEntryWithLineBreaks([family], text);
    }
  });

  await StartupRunner(_start, (error, stack, retry) {
    if (kDebugMode) {
      debugPrint('Startup failed: ${error.runtimeType}\n$stack');
    }
    runApp(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light,
        darkTheme: LaunchHost.amoled ? AppTheme.amoled : AppTheme.dark,
        home: StartupRecovery(
          retry: () {
            LaunchHost.ready.value = false;
            _showLaunch();
            retry();
          },
        ),
      ),
    );
  }).run();
}

Future<void> _optionalService(
  String name,
  Future<void> Function() action,
) async {
  try {
    await action();
  } catch (error, stack) {
    if (kDebugMode) {
      debugPrint('$name unavailable: ${error.runtimeType}\n$stack');
    }
  }
}

ReminderPayload? _pendingNotificationTap;
void _deliverNotificationTap() {
  final payload = _pendingNotificationTap;
  final context = rootNavigatorKey.currentContext;
  if (payload == null || context == null || !context.mounted) return;
  // Do not navigate under splash/login/lock; router redirect will settle
  // first and AttendifyApp retries delivery after frames.
  final path = GoRouter.of(
    context,
  ).routerDelegate.currentConfiguration.uri.path;
  if (path == AppRoutes.splash || path == AppRoutes.login) return;
  _pendingNotificationTap = null;
  switch (payload.type) {
    case 'Planner':
      context.go(AppRoutes.planner);
    case 'Class':
      context.go(AppRoutes.schedule);
    case 'Attendance':
      context.push(AppRoutes.calendar);
  }
}

Future<void> _start() async {
  WidgetRefresh.onDataChanged = () =>
      unawaited(WidgetService.instance.updateWidget());
  await PreferencesService.instance.initialize().timeout(
    const Duration(seconds: 15),
  );
  final visualPrefs = PreferencesService.instance.prefs;
  final last = visualPrefs.getString('session_namespace') ?? '';
  LaunchHost.brightness = switch (visualPrefs.getString(
    last + PreferencesService.keyThemeMode,
  )) {
    'light' => Brightness.light,
    'dark' => Brightness.dark,
    _ => null,
  };
  LaunchHost.amoled =
      visualPrefs.getBool(last + PreferencesService.keyIsAmoled) ?? true;
  final seenSplash = visualPrefs.getBool('has_seen_intro_splash') ?? false;
  LaunchHost.playbackRate = seenSplash ? 0.6 : 0.3;
  if (!seenSplash) {
    unawaited(visualPrefs.setBool('has_seen_intro_splash', true));
  }
  _showLaunch();
  NotificationService.instance.onNotificationTap = (payload) {
    _pendingNotificationTap = payload;
    _deliverNotificationTap();
  };
  if (!kIsWeb && !Platform.isWindows) {
    unawaited(
      _optionalService('Home widget', () async {
        await HomeWidget.registerInteractivityCallback(
          widgetInteractiveCallback,
        );
      }),
    );
  }

  if (!kIsWeb && Platform.isWindows) {
    await _openSession(null);
    return;
  }
  if (Firebase.apps.isEmpty) {
    try {
      await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      ).timeout(const Duration(seconds: 30));
    } catch (error) {
      // Firebase being unavailable must not block the app: open the last
      // local session offline so attendance data stays reachable.
      // Sync/FCM/admin features check Firebase.apps and stay dormant.
      if (kDebugMode) {
        debugPrint('Firebase unavailable, opening offline: $error');
      }
      final lastUid = PreferencesService.instance.prefs.getString(
        'session_uid',
      );
      await _openSession(lastUid, firebaseAvailable: false);
      return;
    }
  }
  final auth = FirebaseAuth.instance;
  final prefs = PreferencesService.instance.prefs;
  // Only the session already present at upgrade may keep the original
  // database. If signed out, leave legacy_owner unset (unclaimed) so the
  // first sign-in can still claim it; writing '' orphaned the data.
  if (!prefs.containsKey('legacy_owner') && auth.currentUser != null) {
    await prefs.setString('legacy_owner', auth.currentUser!.uid);
  }
  await for (final user in auth.authStateChanges()) {
    await _openSession(user?.uid);
  }
  throw StateError('Account stream closed');
}

void _showLaunch() {
  runApp(
    LaunchHost(
      session: LaunchHost.complete
          ? MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: AppTheme.light,
              darkTheme: AppTheme.dark,
              home: const Scaffold(
                body: Center(child: CircularProgressIndicator()),
              ),
            )
          : const SizedBox.expand(),
    ),
  );
}

bool get _firebaseReady => Firebase.apps.isNotEmpty;

/// Asks whether pre-account local data found on this device should be
/// used for the account that just signed in. Shown before any session
/// store opens; the legacy data is only attached on an explicit yes.
Future<bool> _promptLegacyClaim() {
  final completer = Completer<bool>();
  void answer(bool value) {
    if (!completer.isCompleted) completer.complete(value);
  }

  runApp(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      home: Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text(
                        'Existing data found on this device',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 12),
                      const Text(
                        'Attendify data from before accounts were introduced '
                        'is stored on this device. Use it for the account '
                        'you just signed in with, or start fresh? Starting '
                        'fresh does not delete the old data.',
                      ),
                      const SizedBox(height: 20),
                      FilledButton(
                        onPressed: () => answer(true),
                        child: const Text('Use this data'),
                      ),
                      const SizedBox(height: 8),
                      TextButton(
                        onPressed: () => answer(false),
                        child: const Text('Start fresh'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  return completer.future;
}

Future<void> _openSession(String? uid, {bool firebaseAvailable = true}) async {
  final store = PreferencesService.instance;
  final raw = store.prefs;
  // Rescue an unclaimed legacy store for the first signed-in account that
  // has no data of its own. Onboarding flags are the data signal; no
  // database is opened or deleted to decide this.
  if (uid != null && firebaseAvailable && _firebaseReady) {
    final accountName = 'account_${sha256.convert(utf8.encode(uid))}';
    final decision = decideLegacyClaim(
      legacyOwner: raw.getString('legacy_owner'),
      uid: uid,
      legacyHasData:
          raw.getBool(PreferencesService.keyIsOnboardingComplete) ?? false,
      accountHasData:
          raw.getBool(
            '$accountName.${PreferencesService.keyIsOnboardingComplete}',
          ) ??
          false,
      declined: raw.getString('legacy_claim_declined_uid') == uid,
    );
    if (decision == LegacyClaimDecision.claim &&
        FirebaseAuth.instance.currentUser?.uid == uid) {
      // Never auto-claim: attaching pre-account local data to this
      // account is the user's explicit choice.
      final accepted = await _promptLegacyClaim();
      if (FirebaseAuth.instance.currentUser?.uid != uid) return;
      if (accepted) {
        await raw.setString('legacy_owner', uid);
        // Do not immediately upload rescued data to the claimant account.
        await raw.remove('sync_pending');
        await raw.setBool('legacy_claimed_notice', true);
      } else {
        // Remember the decline for this account; the legacy store is
        // left untouched on disk, just not opened for this account.
        await raw.setString('legacy_claim_declined_uid', uid);
      }
    }
  }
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
    } catch (e) {
      debugPrint('Session switch: notification cancel failed: $e');
    }
    try {
      await WidgetService.instance.clear();
    } catch (e) {
      debugPrint('Session switch: widget clear failed: $e');
    }
  }
  await raw.remove('session_uid');
  // Account deletion local wipe: remove the deleted account's store and
  // its namespaced prefs during the signed-out session switch.
  final pendingWipe = raw.getString('pending_local_wipe');
  if (uid == null && pendingWipe != null) {
    try {
      await IsarService.instance.wipeStore(pendingWipe);
    } catch (e) {
      debugPrint('Session switch: pending wipe failed: $e');
    }
    final prefix = '$pendingWipe.';
    for (final key in raw.getKeys().where((k) => k.startsWith(prefix))) {
      await raw.remove(key);
    }
    if (pendingWipe == AppConfig.isarDbName) {
      await raw.remove('legacy_owner');
      await raw.remove(PreferencesService.keyIsOnboardingComplete);
      await raw.remove(PreferencesService.keyActiveProfileId);
      await raw.remove(PreferencesService.keyActiveSemesterId);
    }
    await raw.remove('pending_local_wipe');
  }
  // Auth may have changed while the previous store was closing. Do not
  // open the stale account's database; the queued auth event will open
  // the current session next.
  if (firebaseAvailable &&
      !kIsWeb &&
      !Platform.isWindows &&
      FirebaseAuth.instance.currentUser?.uid != uid) {
    return;
  }
  store.namespace = legacy ? '' : '$name.';
  await IsarService.instance.initialize(name: name);

  // Auth may have changed while the store was opening. Never publish a
  // stale account as the session (widget background entry trusts
  // session_store/session_namespace) and never leave its DB open; the
  // queued auth event opens the current session next.
  if (firebaseAvailable &&
      !kIsWeb &&
      !Platform.isWindows &&
      FirebaseAuth.instance.currentUser?.uid != uid) {
    await IsarService.instance.close();
    await raw.remove('session_store');
    await raw.remove('session_namespace');
    return;
  }
  await raw.setString('session_store', name);
  await raw.setString('session_namespace', store.namespace);

  if (uid != null) await raw.setString('session_uid', uid);
  final currentUser = (firebaseAvailable && !kIsWeb && !Platform.isWindows)
      ? FirebaseAuth.instance.currentUser
      : null;
  AdEligibilityService.setAdmin(
    currentUser != null &&
        currentUser.uid == uid &&
        isAuthorizedAdminEmail(
          currentUser.email,
          emailVerified: currentUser.emailVerified,
        ),
  );
  // Set Dark and AMOLED theme configuration as default on first startup launch
  final prefs = PreferencesService.instance;
  if (!prefs.containsKey(PreferencesService.keyThemeMode)) {
    await prefs.setString(PreferencesService.keyThemeMode, 'dark');
  }
  if (!prefs.containsKey(PreferencesService.keyIsAmoled)) {
    await prefs.setBool(PreferencesService.keyIsAmoled, true);
  }

  // Migration for existing users: disable tutorials if they've already onboarded
  if (prefs.getBool(
    PreferencesService.keyIsOnboardingComplete,
    defaultValue: false,
  )) {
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

  runApp(
    LaunchHost(
      session: ProviderScope(key: UniqueKey(), child: const AttendifyApp()),
    ),
  );

  // Defer non-critical background services to run after the first frame has painted
  WidgetsBinding.instance.addPostFrameCallback((_) {
    if (uid == null) return;
    bool active() =>
        (!firebaseAvailable || FirebaseAuth.instance.currentUser?.uid == uid) &&
        raw.getString('session_uid') == uid;
    bool notificationsEnabled() => store.getBool(
      PreferencesService.keyNotificationsEnabled,
      defaultValue: true,
    );
    if (!active()) return;
    if (notificationsEnabled()) {
      unawaited(
        _optionalService('Notifications', () async {
          await NotificationService.instance.init();
          if (active() && notificationsEnabled()) {
            await NotificationService.instance.requestPermissions();
          }
        }),
      );
    }
    unawaited(
      _optionalService('Widget refresh', () async {
        await WidgetService.instance.initialize();
        if (active()) await WidgetService.instance.updateWidget();
      }),
    );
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
    // Keep ad-free state synced globally; admin exemption is pushed from
    // the auth feature here so core/ads never imports features (CORE-20).
    ref.listen(adFreeProvider, (_, __) {});
    ref.listen<AsyncValue<bool>>(adminAccessProvider, (_, next) {
      final isAdmin = next.valueOrNull;
      if (isAdmin != null) {
        ref.read(adFreeProvider.notifier).syncAdminExemption(isAdmin);
      }
    });

    WidgetsBinding.instance.addPostFrameCallback((_) {
      NotificationService.instance.deliverPendingLaunch();
      _deliverNotificationTap();
    });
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

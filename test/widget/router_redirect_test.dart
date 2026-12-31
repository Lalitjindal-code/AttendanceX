import 'dart:async';

import 'package:attendify/features/auth/providers/auth_provider.dart';
import 'package:attendify/features/settings/models/app_settings.dart';
import 'package:attendify/features/settings/providers/settings_provider.dart';
import 'package:attendify/navigation/app_router.dart';
import 'package:attendify/navigation/app_routes.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:attendify/services/preferences_service.dart';

class FakeSettings extends Settings {
  FakeSettings(this.onboardingComplete);
  final bool onboardingComplete;

  @override
  AppSettings build() => AppSettings(isOnboardingComplete: onboardingComplete);

  void flipOnboarding() {
    state = state.copyWith(isOnboardingComplete: true);
  }
}

void main() {
  testWidgets('router instance survives onboarding/auth changes', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await PreferencesService.instance.initialize();
    final authController = StreamController<User?>();
    addTearDown(authController.close);
    final settings = FakeSettings(false);

    late GoRouter router;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          settingsProvider.overrideWith(() => settings),
          authStateProvider.overrideWith((ref) => authController.stream),
        ],
        child: Consumer(
          builder: (context, ref, _) {
            router = ref.watch(appRouterProvider);
            return MaterialApp.router(routerConfig: router);
          },
        ),
      ),
    );
    await tester.pump();

    final before = router;
    router.go(AppRoutes.login);
    await tester.pump();
    authController.add(MockUser());
    await tester.pump();
    await tester.pump();

    expect(identical(before, router), isTrue);
    // Auth was loading during the first go(): held on splash. Now that
    // auth resolved, navigating again applies onboarding redirect.
    router.go(AppRoutes.login);
    await tester.pump();
    await tester.pump();
    // Signed in but onboarding incomplete: redirect lands on onboarding
    // without recreating the router (which used to reset to splash).
    expect(
      router.routeInformationProvider.value.uri.path,
      AppRoutes.onboarding,
    );
  });
}

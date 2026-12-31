import 'package:attendify/features/security/widgets/app_lock_wrapper.dart';
import 'package:attendify/features/settings/models/app_settings.dart';
import 'package:attendify/features/settings/providers/settings_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _LockSettings extends Settings {
  @override
  AppSettings build() => const AppSettings(isAppLockEnabled: true);

  @override
  Future<void> updateIsAppLockEnabled(bool enabled) async {
    state = state.copyWith(isAppLockEnabled: enabled);
  }
}

void main() {
  testWidgets('inactive does not lock; paused locks; disabling unlocks', (
    tester,
  ) async {
    late ProviderContainer container;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [settingsProvider.overrideWith(_LockSettings.new)],
        child: Builder(
          builder: (context) {
            container = ProviderScope.containerOf(context);
            return const MaterialApp(
              home: AppLockWrapper(child: Scaffold(body: Text('Secret'))),
            );
          },
        ),
      ),
    );
    await tester.pump();
    expect(find.text('App locked'), findsOneWidget);

    await container
        .read(settingsProvider.notifier)
        .updateIsAppLockEnabled(false);
    await tester.pump();
    expect(find.text('App locked'), findsNothing);
    expect(find.text('Secret'), findsOneWidget);

    await container
        .read(settingsProvider.notifier)
        .updateIsAppLockEnabled(true);
    await tester.pump();
    expect(find.text('App locked'), findsNothing);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump();
    expect(find.text('App locked'), findsNothing);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(find.text('App locked'), findsOneWidget);

    await container
        .read(settingsProvider.notifier)
        .updateIsAppLockEnabled(false);
    await tester.pump();
    expect(find.text('App locked'), findsNothing);
  });
}

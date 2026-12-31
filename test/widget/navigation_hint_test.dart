import 'package:attendify/navigation/shell_scaffold.dart';
import 'package:attendify/services/preferences_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:showcaseview/showcaseview.dart';

void main() {
  for (final change in [false, true]) {
    testWidgets('Navigation hint respects branch changes ($change)', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = PreferencesService.instance;
      await prefs.initialize();
      final router = GoRouter(
        initialLocation: '/tab0',
        routes: [
          StatefulShellRoute.indexedStack(
            builder: (_, state, shell) => ShellScaffold(navigationShell: shell),
            branches: [
              for (int i = 0; i < 5; i++)
                StatefulShellBranch(
                  routes: [
                    GoRoute(
                      path: '/tab$i',
                      builder: (_, state) => Center(child: Text('Page $i')),
                    ),
                  ],
                ),
            ],
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        ProviderScope(child: MaterialApp.router(routerConfig: router)),
      );
      await tester.pump(const Duration(milliseconds: 100));
      if (change) {
        await tester.tap(find.text('Planner'));
        await tester.pump();
      }
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump();
      expect(find.text(change ? 'Page 3' : 'Page 0'), findsOneWidget);
      // Marked shown only on finish/dismiss, not at tour start.
      expect(
        prefs.getBool(
          PreferencesService.keyHasShownBottomNavTutorial,
          defaultValue: false,
        ),
        isFalse,
      );
      if (!change) {
        ShowcaseView.get().dismiss();
        await tester.pump();
        expect(
          prefs.getBool(
            PreferencesService.keyHasShownBottomNavTutorial,
            defaultValue: false,
          ),
          isTrue,
        );
      }
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
      expect(tester.takeException(), isNull);
    });
  }
}

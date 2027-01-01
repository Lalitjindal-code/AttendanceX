import 'package:attendify/features/onboarding/screens/onboarding_screen.dart';
import 'package:attendify/core/models/app_settings.dart';
import 'package:attendify/features/settings/providers/settings_provider.dart';
import 'package:attendify/features/settings/providers/semester_provider.dart';
import 'package:attendify/features/college/providers/college_auth_provider.dart';
import 'package:attendify/core/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _Settings extends Settings {
  @override
  AppSettings build() => const AppSettings();
  @override
  Future<void> updateDefaultGoal(double goal) async {
    state = state.copyWith(defaultGoalPercentage: goal);
  }

  @override
  Future<void> updateProfile({
    String? name,
    String? branch,
    String? currentSemester,
    bool? isCollegeEmail,
  }) async {}
}

class _Semester extends SemesterState {
  @override
  Never? build() => null;
  @override
  Future<void> updateSemester(String name, DateTime startDate) async {}
}

void main() {
  for (final reduced in [false, true]) {
    testWidgets(
      'Target reaches manual setup after semester, reduced=$reduced',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(340, 600));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              settingsProvider.overrideWith(_Settings.new),
              semesterStateProvider.overrideWith(_Semester.new),
              isCollegeUserProvider.overrideWithValue(false),
            ],
            child: MaterialApp(
              theme: AppTheme.light,
              home: MediaQuery(
                data: MediaQueryData(disableAnimations: reduced),
                child: const OnboardingScreen(),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        Future<void> tap(String label) async {
          final finder = find.text(label);
          await tester.ensureVisible(finder);
          await tester.pumpAndSettle();
          await tester.tap(finder);
          await tester.pumpAndSettle();
        }

        await tap('Get started');
        await tap('85%');
        await tap('Save target');
        await tester.enterText(find.byType(TextFormField), 'Lalit');
        await tap('Continue');
        await tester.tap(find.byTooltip('Back'));
        await tester.pumpAndSettle();
        expect(find.text('Lalit'), findsOneWidget);
        await tap('Continue');
        await tap('Next');
        expect(find.text('Import timetable QR'), findsOneWidget);
        await tap('Add a subject manually');
        expect(find.text('85.0'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }
}

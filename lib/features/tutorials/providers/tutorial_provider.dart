import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:showcaseview/showcaseview.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import '../../../services/preferences_service.dart';

part 'tutorial_provider.g.dart';

/// Starts a tutorial tour and marks it shown only when the user
/// finishes or dismisses it — not at start, so killing the app
/// mid-tour does not permanently skip the tutorial. If the tour
/// cannot start at all (target not rendered), it is marked shown
/// immediately rather than nagging on every launch.
void startTutorial(List<GlobalKey> keys, void Function() markShown) {
  final tour = ShowcaseView.get();
  var done = false;
  late final VoidCallback onFinish;
  late final OnDismissCallback onDismiss;
  void complete() {
    if (done) return;
    done = true;
    // ShowcaseView iterates its callbacks while notifying; removing
    // ours synchronously would throw ConcurrentModificationError.
    scheduleMicrotask(() {
      tour.removeOnFinishCallback(onFinish);
      tour.removeOnDismissCallback(onDismiss);
      markShown();
    });
  }

  onFinish = complete;
  onDismiss = (_) => complete();
  tour.addOnFinishCallback(onFinish);
  tour.addOnDismissCallback(onDismiss);
  tour.startShowCase(keys);
  WidgetsBinding.instance.addPostFrameCallback((_) {
    if (!done && !tour.isShowcaseRunning) complete();
  });
}

Future<void> resetAllTutorials(WidgetRef ref) async {
  final prefs = PreferencesService.instance;
  const keys = [
    PreferencesService.keyHasShownDashboardTutorial,
    PreferencesService.keyHasShownSubjectsTutorial,
    PreferencesService.keyHasShownPlannerTutorial,
    PreferencesService.keyHasShownScheduleTutorial,
    PreferencesService.keyHasShownMoreTutorial,
    PreferencesService.keyHasShownAnalyticsTutorial,
    PreferencesService.keyHasShownCalendarTutorial,
    PreferencesService.keyHasShownFeedbackTutorial,
    PreferencesService.keyHasShownBottomNavTutorial,
    PreferencesService.keyHasShownSettingsTutorial,
  ];
  for (final key in keys) {
    await prefs.setBool(key, false);
  }
  ref.invalidate(dashboardTutorialNotifierProvider);
  ref.invalidate(subjectsTutorialNotifierProvider);
  ref.invalidate(plannerTutorialNotifierProvider);
  ref.invalidate(scheduleTutorialNotifierProvider);
  ref.invalidate(moreTutorialNotifierProvider);
  ref.invalidate(analyticsTutorialNotifierProvider);
  ref.invalidate(calendarTutorialNotifierProvider);
  ref.invalidate(feedbackTutorialNotifierProvider);
  ref.invalidate(bottomNavTutorialNotifierProvider);
  ref.invalidate(settingsTutorialNotifierProvider);
}

@riverpod
class DashboardTutorialNotifier extends _$DashboardTutorialNotifier {
  @override
  bool build() {
    return PreferencesService.instance.getBool(
      PreferencesService.keyHasShownDashboardTutorial,
      defaultValue: false,
    );
  }

  Future<void> markShown() async {
    await PreferencesService.instance.setBool(
      PreferencesService.keyHasShownDashboardTutorial,
      true,
    );
    state = true;
  }
}

@riverpod
class SubjectsTutorialNotifier extends _$SubjectsTutorialNotifier {
  @override
  bool build() {
    return PreferencesService.instance.getBool(
      PreferencesService.keyHasShownSubjectsTutorial,
      defaultValue: false,
    );
  }

  Future<void> markShown() async {
    await PreferencesService.instance.setBool(
      PreferencesService.keyHasShownSubjectsTutorial,
      true,
    );
    state = true;
  }
}

@riverpod
class PlannerTutorialNotifier extends _$PlannerTutorialNotifier {
  @override
  bool build() {
    return PreferencesService.instance.getBool(
      PreferencesService.keyHasShownPlannerTutorial,
      defaultValue: false,
    );
  }

  Future<void> markShown() async {
    await PreferencesService.instance.setBool(
      PreferencesService.keyHasShownPlannerTutorial,
      true,
    );
    state = true;
  }
}

@riverpod
class ScheduleTutorialNotifier extends _$ScheduleTutorialNotifier {
  @override
  bool build() {
    return PreferencesService.instance.getBool(
      PreferencesService.keyHasShownScheduleTutorial,
      defaultValue: false,
    );
  }

  Future<void> markShown() async {
    await PreferencesService.instance.setBool(
      PreferencesService.keyHasShownScheduleTutorial,
      true,
    );
    state = true;
  }
}

@riverpod
class MoreTutorialNotifier extends _$MoreTutorialNotifier {
  @override
  bool build() {
    return PreferencesService.instance.getBool(
      PreferencesService.keyHasShownMoreTutorial,
      defaultValue: false,
    );
  }

  Future<void> markShown() async {
    await PreferencesService.instance.setBool(
      PreferencesService.keyHasShownMoreTutorial,
      true,
    );
    state = true;
  }
}

@riverpod
class AnalyticsTutorialNotifier extends _$AnalyticsTutorialNotifier {
  @override
  bool build() {
    return PreferencesService.instance.getBool(
      PreferencesService.keyHasShownAnalyticsTutorial,
      defaultValue: false,
    );
  }

  Future<void> markShown() async {
    await PreferencesService.instance.setBool(
      PreferencesService.keyHasShownAnalyticsTutorial,
      true,
    );
    state = true;
  }
}

@riverpod
class CalendarTutorialNotifier extends _$CalendarTutorialNotifier {
  @override
  bool build() {
    return PreferencesService.instance.getBool(
      PreferencesService.keyHasShownCalendarTutorial,
      defaultValue: false,
    );
  }

  Future<void> markShown() async {
    await PreferencesService.instance.setBool(
      PreferencesService.keyHasShownCalendarTutorial,
      true,
    );
    state = true;
  }
}

@riverpod
class FeedbackTutorialNotifier extends _$FeedbackTutorialNotifier {
  @override
  bool build() {
    return PreferencesService.instance.getBool(
      PreferencesService.keyHasShownFeedbackTutorial,
      defaultValue: false,
    );
  }

  Future<void> markShown() async {
    await PreferencesService.instance.setBool(
      PreferencesService.keyHasShownFeedbackTutorial,
      true,
    );
    state = true;
  }
}

// Notifier for bottom nav tutorial
@riverpod
class BottomNavTutorialNotifier extends _$BottomNavTutorialNotifier {
  @override
  bool build() {
    return PreferencesService.instance.getBool(
      PreferencesService.keyHasShownBottomNavTutorial,
      defaultValue: false,
    );
  }

  Future<void> markShown() async {
    await PreferencesService.instance.setBool(
      PreferencesService.keyHasShownBottomNavTutorial,
      true,
    );
    state = true;
  }
}

@riverpod
class SettingsTutorialNotifier extends _$SettingsTutorialNotifier {
  @override
  bool build() {
    return PreferencesService.instance.getBool(
      PreferencesService.keyHasShownSettingsTutorial,
      defaultValue: false,
    );
  }

  Future<void> markShown() async {
    await PreferencesService.instance.setBool(
      PreferencesService.keyHasShownSettingsTutorial,
      true,
    );
    state = true;
  }
}

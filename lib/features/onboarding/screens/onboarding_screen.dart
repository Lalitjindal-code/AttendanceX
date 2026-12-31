import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/config/app_config.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/enums/attendance_status.dart';
import '../widgets/timetable_setup.dart';
import '../../schedule/screens/timetable_qr_screen.dart';
import '../../../navigation/app_routes.dart';
import '../../settings/providers/settings_provider.dart';
import '../widgets/onboarding_page.dart';
import '../widgets/onboarding_subject_form.dart';
import '../widgets/onboarding_semester_form.dart';
import '../widgets/onboarding_profile_form.dart';

class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  int _step = 0;
  int _furthest = 0;
  bool _busy = false;
  bool _reverse = false;
  late double _goal = ref
      .read(settingsProvider)
      .defaultGoalPercentage
      .clamp(10, 100)
      .toDouble();

  void _saving(bool busy) {
    if (mounted) setState(() => _busy = busy);
  }

  void _move(int step) {
    if (!mounted || _busy || _step == step) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _reverse = step < _step;
      _step = step;
      if (step > _furthest) _furthest = step;
    });
  }

  Future<void> _saveGoal() async {
    if (_busy) return;
    final validated = _goal.isFinite
        ? _goal
              .clamp(AppConfig.minGoalPercentage, AppConfig.maxGoalPercentage)
              .toDouble()
        : null;
    if (validated == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Enter a valid attendance target (1–100%).'),
          ),
        );
      }
      return;
    }
    _saving(true);
    try {
      await ref.read(settingsProvider.notifier).updateDefaultGoal(validated);
      _goal = validated;
      _saving(false);
      if (_furthest > 3) _furthest = 3;
      _move(2);
    } catch (_) {
      _saving(false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not save your target. Try again.'),
          ),
        );
      }
    }
  }

  Future<void> _finish() async {
    if (_busy || !mounted) return;
    _saving(true);
    try {
      if (_step == 1 && _goal.isFinite) {
        final validated = _goal
            .clamp(AppConfig.minGoalPercentage, AppConfig.maxGoalPercentage)
            .toDouble();
        await ref.read(settingsProvider.notifier).updateDefaultGoal(validated);
      }
      await ref.read(settingsProvider.notifier).completeOnboarding();
      if (mounted) context.go(AppRoutes.dashboard);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not finish setup. Try again.')),
        );
      }
    } finally {
      _saving(false);
    }
  }

  Future<void> _import() async {
    if (_busy) return;
    _saving(true);
    final int? count;
    try {
      count = await Navigator.of(
        context,
      ).push<int>(MaterialPageRoute(builder: (_) => const TimetableQrScreen()));
    } finally {
      _saving(false);
    }
    if (mounted && count != null && count > 0) await _finish();
  }

  @override
  Widget build(BuildContext context) {
    const total = 6;
    final number = (_step + 1).clamp(1, total);
    final theme = Theme.of(context);
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 260);
    Widget content(int step) => switch (step) {
      0 => OnboardingPage(goal: _goal, onNext: () => _move(1)),
      1 => OnboardingPage(
        goal: _goal,
        onNext: _saveGoal,
        onChanged: (v) => setState(() => _goal = v),
      ),
      2 => OnboardingProfileForm(onSaving: _saving, onComplete: () => _move(3)),
      3 => OnboardingSemesterForm(
        onImported: _finish,
        onSaving: _saving,
        onComplete: () => _move(4),
      ),
      4 => TimetableSetup(
        onImport: _import,
        onManual: () => _move(5),
        onLater: _finish,
      ),
      _ => OnboardingSubjectForm(onSaving: _saving, onComplete: _finish),
    };
    return PopScope(
      canPop: _step == 0 && !_busy,
      onPopInvokedWithResult: (popped, result) {
        if (!popped && _step > 0) _move(_step - 1);
      },
      child: Scaffold(
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    child: Row(
                      children: [
                        if (_step > 0)
                          IconButton(
                            tooltip: 'Back',
                            onPressed: _busy ? null : () => _move(_step - 1),
                            icon: const Icon(Icons.arrow_back_rounded),
                          ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Semantics(
                            liveRegion: true,
                            child: Text(
                              'Step $number of $total',
                              style: theme.textTheme.labelLarge?.copyWith(
                                color: theme.colorScheme.primary,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ),
                        if (_step < 4)
                          TextButton(
                            onPressed: _busy ? null : _finish,
                            child: const Text('Skip setup'),
                          ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                    child: Row(
                      children: [
                        for (var i = 0; i < total; i++)
                          Expanded(
                            child: AnimatedContainer(
                              duration: duration,
                              height: 7,
                              margin: const EdgeInsets.symmetric(horizontal: 2),
                              decoration: BoxDecoration(
                                color: i == number - 1
                                    ? theme.colorScheme.primary
                                    : i < number
                                    ? AppColors.statusInk(
                                        AttendanceStatus.present,
                                        theme.brightness,
                                      )
                                    : theme.colorScheme.surfaceContainerHighest,
                                borderRadius: BorderRadius.circular(8),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  Expanded(
                    child: IgnorePointer(
                      ignoring: _busy,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onHorizontalDragEnd: _step > 1
                            ? null
                            : (details) {
                                final speed =
                                    (details.primaryVelocity ?? 0) *
                                    (Directionality.of(context) ==
                                            TextDirection.ltr
                                        ? 1
                                        : -1);
                                if (_step == 0 && speed < -300) _move(1);
                                if (_step == 1 && speed > 300) _move(0);
                              },
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            for (int i = 0; i <= _furthest; i++)
                              Offstage(
                                offstage: i != _step,
                                child: TickerMode(
                                  enabled: i == _step,
                                  child: TweenAnimationBuilder<double>(
                                    duration: i == _step
                                        ? duration
                                        : Duration.zero,
                                    curve: Curves.easeOutCubic,
                                    tween: Tween(
                                      begin: 0,
                                      end: i == _step ? 1 : 0,
                                    ),
                                    builder: (context, v, child) => Opacity(
                                      opacity: v,
                                      child: FractionalTranslation(
                                        translation: Offset(
                                          (_reverse ? -.08 : .08) * (1 - v),
                                          0,
                                        ),
                                        child: child,
                                      ),
                                    ),
                                    child: content(i),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

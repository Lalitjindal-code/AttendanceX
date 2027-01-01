import '../features/dashboard/widgets/dashboard_prompts.dart';
import 'dart:async';
import '../core/widgets/motion.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:showcaseview/showcaseview.dart';
import '../core/constants/app_icons.dart';
import '../core/constants/app_strings.dart';
import '../features/tutorials/providers/tutorial_provider.dart';

/// Keeps phone-first screens readable on tablets instead of stretching
/// content edge-to-edge. Below [maxWidth] this is a no-op.
class TabletContentConstraint extends StatelessWidget {
  const TabletContentConstraint({
    super.key,
    required this.child,
    this.maxWidth = 1100,
  });

  final Widget child;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: child,
      ),
    );
  }
}

/// The root scaffold for the application's bottom navigation bar.
///
/// Meridian-styled: top border separator, pill indicator, custom icons.
/// Wraps [StatefulNavigationShell] branches for persistent navigation state.
class ShellScaffold extends ConsumerStatefulWidget {
  const ShellScaffold({super.key, required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  @override
  ConsumerState<ShellScaffold> createState() => _ShellScaffoldState();
}

class _ShellScaffoldState extends ConsumerState<ShellScaffold> {
  final GlobalKey _moreTabKey = GlobalKey();

  late final ShowcaseView _tour;
  Timer? _hint;
  bool _hintShown = false;

  @override
  void initState() {
    super.initState();
    // All retained navigation branches share one overlay registration.
    _tour = ShowcaseView.register(onFinish: _scheduleHint);
    WidgetsBinding.instance.addPostFrameCallback((_) => _scheduleHint());
  }

  void _scheduleHint() {
    if (!mounted || _hintShown || _tour.isShowcaseRunning) return;
    _hint?.cancel();
    _hint = Timer(const Duration(milliseconds: 500), () {
      if (!mounted ||
          widget.navigationShell.currentIndex != 0 ||
          _tour.isShowcaseRunning ||
          !_tour.isTargetRendered(_moreTabKey) ||
          ModalRoute.of(context)?.isCurrent != true ||
          ref.read(bottomNavTutorialNotifierProvider)) {
        return;
      }
      _hintShown = true;
      startTutorial([_moreTabKey], () {
        if (mounted) {
          ref.read(bottomNavTutorialNotifierProvider.notifier).markShown();
        }
      });
    });
  }

  void _beforeTabChange() {
    _hint?.cancel();
    if (_tour.isShowcaseRunning) _tour.dismiss();
    HapticFeedback.selectionClick();
  }

  @override
  void dispose() {
    _hint?.cancel();
    _tour.unregister();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      body: TabletContentConstraint(
        child: DashboardVisibility(
          visible:
              (ModalRoute.isCurrentOf(context) ?? true) &&
              widget.navigationShell.currentIndex == 0,
          child: widget.navigationShell,
        ),
      ),
      bottomNavigationBar: SwipeSteps(
        onStep: (delta) {
          final next = widget.navigationShell.currentIndex + delta;
          if (next < 0 || next >= 5) return;
          _beforeTabChange();
          widget.navigationShell.goBranch(next);
        },
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Meridian: hairline top border on nav bar
            Divider(height: 1, thickness: 1, color: scheme.outlineVariant),
            NavigationBar(
              animationDuration: MediaQuery.disableAnimationsOf(context)
                  ? Duration.zero
                  : const Duration(milliseconds: 230),
              selectedIndex: widget.navigationShell.currentIndex,
              onDestinationSelected: (index) {
                _beforeTabChange();
                widget.navigationShell.goBranch(
                  index,
                  initialLocation: index == widget.navigationShell.currentIndex,
                );
              },
              destinations: [
                const NavigationDestination(
                  icon: Icon(AppIcons.dashboardOutlined),
                  selectedIcon: Icon(AppIcons.dashboard),
                  label: AppStrings.navDashboard,
                ),
                const NavigationDestination(
                  icon: Icon(AppIcons.subjectsOutlined),
                  selectedIcon: Icon(AppIcons.subjects),
                  label: AppStrings.navSubjects,
                ),
                const NavigationDestination(
                  icon: Icon(AppIcons.scheduleOutlined),
                  selectedIcon: Icon(AppIcons.schedule),
                  label: AppStrings.navSchedule,
                ),
                const NavigationDestination(
                  icon: Icon(Icons.check_circle_outline_rounded),
                  selectedIcon: Icon(Icons.check_circle_rounded),
                  label: 'Planner',
                ),
                NavigationDestination(
                  icon: Showcase(
                    key: _moreTabKey,
                    description:
                        'Open More for Bunk Simulator, College Zone, Calendar, Analytics, and Settings.',
                    child: const Icon(Icons.grid_view_outlined),
                  ),
                  selectedIcon: const Icon(Icons.grid_view_rounded),
                  label: 'More',
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

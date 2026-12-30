import 'package:flutter/material.dart';
import 'package:showcaseview/showcaseview.dart';

/// A retained branch can be current in its own Navigator while a root dialog
/// or a different tab covers it.
class DashboardVisibility extends InheritedWidget {
  const DashboardVisibility({
    super.key,
    required this.visible,
    required super.child,
  });
  final bool visible;
  @override
  bool updateShouldNotify(DashboardVisibility oldWidget) =>
      visible != oldWidget.visible;
}

enum DashboardPrompt { mandatoryUpdate, whatsNew, update, profile }

class DashboardPrompts extends StatefulWidget {
  const DashboardPrompts({super.key, required this.child});
  final Widget child;
  static void enqueue(
    BuildContext context,
    DashboardPrompt id,
    Future<void> Function() show,
  ) {
    final host = context.findAncestorStateOfType<_DashboardPromptsState>()!;
    host.pending[id] = show;
    host.schedule();
  }

  @override
  State<DashboardPrompts> createState() => _DashboardPromptsState();
}

class _DashboardPromptsState extends State<DashboardPrompts> {
  final pending = <DashboardPrompt, Future<void> Function()>{};
  late final ShowcaseView tour;
  bool visible = false, scheduled = false, presenting = false;
  @override
  void initState() {
    super.initState();
    tour = ShowcaseView.get();
    tour.addOnFinishCallback(schedule);
    tour.addOnDismissCallback(_onDismiss);
  }

  void _onDismiss(GlobalKey? key) => schedule();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final shell = context
        .dependOnInheritedWidgetOfExactType<DashboardVisibility>();
    visible =
        (shell?.visible ?? true) &&
        (ModalRoute.isCurrentOf(context) ?? true) &&
        TickerMode.valuesOf(context).enabled;
    schedule();
  }

  void schedule() {
    if (!mounted || scheduled || presenting || pending.isEmpty || !visible) {
      return;
    }
    scheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      scheduled = false;
      if (!mounted || !visible || tour.isShowcaseRunning || pending.isEmpty) {
        return;
      }
      final id = DashboardPrompt.values.firstWhere(pending.containsKey);
      presenting = true;
      try {
        await pending.remove(id)!();
      } catch (error, stack) {
        FlutterError.reportError(
          FlutterErrorDetails(
            exception: error,
            stack: stack,
            library: 'Attendify dashboard',
          ),
        );
      } finally {
        presenting = false;
        schedule();
      }
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  @override
  void dispose() {
    tour.removeOnFinishCallback(schedule);
    tour.removeOnDismissCallback(_onDismiss);
    pending.clear();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

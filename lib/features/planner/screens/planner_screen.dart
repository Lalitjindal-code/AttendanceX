import 'dart:async';
import 'package:flutter/material.dart';
import '../../../core/widgets/scene_card.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:showcaseview/showcaseview.dart';
import '../../../core/enums/task_status.dart';
import '../../../core/widgets/banner_ad_widget.dart';
import '../../../core/widgets/motion.dart';
import '../../../database/collections/academic_task_collection.dart';
import '../../../database/collections/subject_collection.dart';
import '../../../engines/planner_engine.dart';
import '../../../navigation/app_routes.dart';
import '../../settings/providers/semester_provider.dart';
import '../../subjects/providers/subject_providers.dart';
import '../../tutorials/providers/tutorial_provider.dart';
import '../models/planner_filter.dart';
import '../providers/planner_provider.dart';
import '../widgets/task_card.dart';
import '../widgets/task_filter_chips.dart';
import 'task_form_screen.dart';

class PlannerScreen extends ConsumerStatefulWidget {
  const PlannerScreen({super.key});
  @override
  ConsumerState<PlannerScreen> createState() => _PlannerScreenState();
}

class _PlannerScreenState extends ConsumerState<PlannerScreen>
    with WidgetsBindingObserver {
  final addKey = GlobalKey();
  Timer? timer;
  bool active = true;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !ref.read(plannerTutorialNotifierProvider)) {
        ShowcaseView.get().startShowCase([addKey]);
        ref.read(plannerTutorialNotifierProvider.notifier).markShown();
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    tick();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    active = state == AppLifecycleState.resumed;
    if (mounted) setState(tick);
  }

  void tick() {
    timer?.cancel();
    if (!active || !TickerMode.valuesOf(context).enabled) return;
    final now = DateTime.now();
    timer = Timer(
        Duration(milliseconds: 60001 - now.second * 1000 - now.millisecond),
        () {
      if (mounted) setState(tick);
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    timer?.cancel();
    super.dispose();
  }

  Future<void> refresh() async {
    ref.invalidate(plannerTasksProvider);
    ref.invalidate(subjectsProvider);
    try {
      await Future.wait([
        ref.read(plannerTasksProvider.future),
        ref.read(subjectsProvider.future)
      ]);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Could not refresh planner.')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final tasks = ref.watch(plannerTasksProvider);
    final subjects = ref.watch(subjectsProvider);
    final semester = ref.watch(semesterStateProvider);
    final filter = ref.watch(plannerFilterProvider);
    void add() {
      if (semester == null) {
        context.push(AppRoutes.settings);
      } else if (subjects.valueOrNull?.isEmpty == true) {
        context.go(AppRoutes.subjects);
      } else {
        showTaskFormSheet(context);
      }
    }

    return Scaffold(
        appBar: AppBar(title: const Text('Planner'), actions: [
          IconButton(
              tooltip: 'Filter tasks',
              onPressed: () async {
                final next = await showTaskFilters(
                    context, filter, subjects.valueOrNull ?? []);
                if (mounted &&
                    next != null &&
                    ref.read(semesterStateProvider)?.id == semester?.id) {
                  ref.read(plannerFilterProvider.notifier).state = next;
                }
              },
              icon: Badge(
                  isLabelVisible: !filter.isEmpty,
                  child: const Icon(Icons.tune_rounded))),
          Showcase(
              key: addKey,
              description: 'Create a task with a deadline and reminders.',
              child: IconButton.filled(
                  tooltip: 'Add task',
                  onPressed: add,
                  icon: const Icon(Icons.add))),
          const SizedBox(width: 12)
        ]),
        body: tasks.hasError || subjects.hasError
            ? Center(
                child: TextButton(
                    onPressed: refresh,
                    child: const Text('Retry loading planner')))
            : !tasks.hasValue || !subjects.hasValue
                ? const Center(child: CircularProgressIndicator())
                : RefreshIndicator(
                    onRefresh: refresh,
                    child: PlannerAgenda(
                        key: ValueKey(semester?.id),
                        tasks: tasks.requireValue,
                        subjects: subjects.requireValue,
                        now: DateTime.now(),
                        filter: filter,
                        onReset: () => ref
                            .read(plannerFilterProvider.notifier)
                            .state = const PlannerFilter(),
                        onAdd: add,
                        hasSemester: semester != null)));
  }
}

class PlannerAgenda extends StatefulWidget {
  const PlannerAgenda(
      {super.key,
      required this.tasks,
      required this.subjects,
      required this.now,
      required this.filter,
      required this.onReset,
      required this.onAdd,
      this.hasSemester = true,
      this.banner = true});
  final List<AcademicTask> tasks;
  final List<Subject> subjects;
  final DateTime now;
  final PlannerFilter filter;
  final VoidCallback onReset, onAdd;
  final bool hasSemester, banner;
  @override
  State<PlannerAgenda> createState() => _AgendaState();
}

class _AgendaState extends State<PlannerAgenda> {
  int tab = 0;
  void select(int i) {
    if (i >= 0 && i < 4 && tab != i) setState(() => tab = i);
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context), c = t.colorScheme;
    final reduced = MediaQuery.disableAnimationsOf(context);
    final now = widget.now, f = widget.filter;
    final subjects = {for (final s in widget.subjects) s.id: s};
    final tasks = PlannerEngine.sortTasks(widget.tasks.where((e) {
      if (f.subjectId != null && e.subjectId != f.subjectId) return false;
      if (f.priority != null && e.priority != f.priority) return false;
      if (f.status != null && e.status != f.status) return false;
      if (f.type != null && e.type != f.type) return false;
      if (f.dueFilter != null) {
        final diff = PlannerEngine.daysUntil(e, now);
        switch (f.dueFilter!) {
          case DueDateFilter.overdue:
            if (!PlannerEngine.isOverdue(e, now: now)) return false;
            break;
          case DueDateFilter.today:
            if (diff != 0) return false;
            break;
          case DueDateFilter.thisWeek:
            if (diff < 0 || diff > 7) return false;
            break;
          case DueDateFilter.upcoming:
            if (diff <= 0) return false;
            break;
        }
      }
      return true;
    }).toList());
    final open = tasks.where(PlannerEngine.active).toList();
    final done = tasks.where((e) => e.status == TaskStatus.completed).length;
    final lateCount =
        open.where((e) => PlannerEngine.isOverdue(e, now: now)).length;
    final total = done + open.length;
    final groups = <String, List<AcademicTask>>{
      for (final k in [
        'Overdue',
        'Today',
        'Tomorrow',
        'Upcoming',
        'Completed',
        'Cancelled'
      ])
        k: []
    };
    for (final task in tasks) {
      final diff = PlannerEngine.daysUntil(task, now);
      if (tab == 0 && !PlannerEngine.active(task) ||
          tab == 1 && (!PlannerEngine.active(task) || diff != 0) ||
          tab == 2 && task.status != TaskStatus.completed) {
        continue;
      }
      final group = task.status == TaskStatus.completed
          ? 'Completed'
          : task.status == TaskStatus.cancelled
              ? 'Cancelled'
              : PlannerEngine.isOverdue(task, now: now)
                  ? 'Overdue'
                  : diff == 0
                      ? 'Today'
                      : diff == 1
                          ? 'Tomorrow'
                          : 'Upcoming';
      groups[group]!.add(task);
    }
    final labels = ['Open', 'Today', 'Done', 'All'];
    return CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverToBoxAdapter(
              child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 6, 16, 4),
                  child: Column(children: [
                    SceneCard(
                        placement: SkyPlacement.besideProgress,
                        scene: CardScene.flight,
                        padding: const EdgeInsets.all(20),
                        decoration: BoxDecoration(
                            gradient: const LinearGradient(
                                colors: [Color(0xff142954), Color(0xff454593)]),
                            borderRadius: BorderRadius.circular(24)),
                        child: Row(children: [
                          Expanded(
                              child: DefaultTextStyle(
                                  style: const TextStyle(
                                      fontFamily: 'PlusJakartaSans',
                                      color: Colors.white,
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600),
                                  child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                            f.isEmpty
                                                ? 'Semester progress'
                                                : 'Filtered progress',
                                            style: const TextStyle(
                                                color: Color(0xffd3e3ff))),
                                        const SizedBox(height: 6),
                                        Text('${open.length} open',
                                            style: const TextStyle(
                                                fontSize: 28,
                                                fontWeight: FontWeight.w800)),
                                        const SizedBox(height: 8),
                                        Text(
                                            '$done done   ·   $lateCount overdue')
                                      ]))),
                          const SizedBox(width: 10),
                          TweenAnimationBuilder<double>(
                              tween: Tween(
                                  begin: 0, end: total == 0 ? 0 : done / total),
                              duration: reduced
                                  ? Duration.zero
                                  : const Duration(milliseconds: 540),
                              curve: Curves.easeOutCubic,
                              builder: (_, v, child) => SizedBox.square(
                                  dimension: 78,
                                  child: Stack(fit: StackFit.expand, children: [
                                    CircularProgressIndicator(
                                        value: v,
                                        strokeCap: StrokeCap.round,
                                        strokeWidth: 7,
                                        color: const Color(0xff5ad2dc),
                                        backgroundColor: Colors.white24),
                                    Center(
                                        child: FittedBox(
                                            fit: BoxFit.scaleDown,
                                            child: Text('${(100 * v).round()}%',
                                                style: const TextStyle(
                                                    fontSize: 18,
                                                    color: Colors.white,
                                                    fontWeight:
                                                        FontWeight.w800))))
                                  ])))
                        ])),
                    if (!f.isEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: ActionChip(
                          avatar: const Icon(Icons.close_rounded, size: 16),
                          label: Text([
                            subjects[f.subjectId]?.name ??
                                (f.subjectId == null ? '' : 'Missing subject'),
                            f.status?.name ?? '',
                            f.priority?.name ?? '',
                            f.type?.name ?? '',
                            f.dueFilter?.label ?? '',
                            'Reset'
                          ].where((s) => s.isNotEmpty).join(' · ')),
                          onPressed: widget.onReset,
                        ),
                      ),
                    const SizedBox(height: 14),
                    SwipeSteps(
                        onStep: (delta) => select(tab + delta),
                        child: Container(
                            padding: const EdgeInsets.all(4),
                            decoration: BoxDecoration(
                                color: c.surfaceContainerHigh,
                                borderRadius: BorderRadius.circular(18),
                                border: Border.all(
                                    color: c.outlineVariant
                                        .withValues(alpha: .55))),
                            child: Row(children: [
                              for (int i = 0; i < labels.length; i++)
                                Expanded(
                                    child: Semantics(
                                        selected: i == tab,
                                        button: true,
                                        child: GestureDetector(
                                            behavior: HitTestBehavior.opaque,
                                            onTap: () => select(i),
                                            child: AnimatedContainer(
                                                duration: reduced
                                                    ? Duration.zero
                                                    : const Duration(
                                                        milliseconds: 190),
                                                decoration: BoxDecoration(
                                                    color: i == tab
                                                        ? c.primary
                                                        : Colors.transparent,
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                            14)),
                                                constraints:
                                                    const BoxConstraints(
                                                        minHeight: 44),
                                                alignment: Alignment.center,
                                                child: Text(labels[i],
                                                    textAlign: TextAlign.center,
                                                    style: t
                                                        .textTheme.labelLarge
                                                        ?.copyWith(
                                                            color: i == tab
                                                                ? c.onPrimary
                                                                : c.onSurfaceVariant))))))
                            ])))
                  ]))),
          if (groups.values.every((list) => list.isEmpty))
            SliverToBoxAdapter(
                child: Padding(
                    padding: const EdgeInsets.all(30),
                    child: Column(children: [
                      Icon(Icons.task_alt_rounded, size: 48, color: c.primary),
                      const SizedBox(height: 12),
                      Text(
                          !f.isEmpty
                              ? 'No matching tasks'
                              : tab == 2
                                  ? 'No completed tasks'
                                  : tab == 1
                                      ? 'No open tasks due today'
                                      : total > 0
                                          ? 'All caught up'
                                          : 'Plan your first task',
                          textAlign: TextAlign.center,
                          style: t.textTheme.titleMedium),
                      const SizedBox(height: 12),
                      FilledButton(
                          onPressed: !f.isEmpty ? widget.onReset : widget.onAdd,
                          child: Text(!f.isEmpty
                              ? 'Reset filters'
                              : !widget.hasSemester
                                  ? 'Open settings'
                                  : widget.subjects.isEmpty
                                      ? 'Add subject'
                                      : 'Add task'))
                    ]))),
          for (final group in groups.entries)
            if (group.value.isNotEmpty) ...[
              SliverToBoxAdapter(
                  child: Padding(
                      padding: const EdgeInsets.fromLTRB(18, 16, 18, 10),
                      child: Row(children: [
                        Expanded(
                            child: Text(group.key,
                                style: t.textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.w800,
                                    color: group.key == 'Overdue'
                                        ? c.error
                                        : c.onSurface))),
                        Text('${group.value.length}',
                            style: t.textTheme.labelLarge)
                      ]))),
              SliverList.builder(
                  itemCount: group.value.length,
                  itemBuilder: (context, i) {
                    final task = group.value[i];
                    return Padding(
                        key: ValueKey(task.id),
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                        child: TaskCard(
                            task: task,
                            subject: subjects[task.subjectId],
                            now: now,
                            onEdit: () =>
                                showTaskFormSheet(context, taskId: task.id)));
                  })
            ],
          if (widget.banner) const SliverToBoxAdapter(child: BannerAdWidget()),
          const SliverToBoxAdapter(child: SizedBox(height: 32))
        ]);
  }
}

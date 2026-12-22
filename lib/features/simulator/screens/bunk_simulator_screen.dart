import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/ads/interstitial_ad_manager.dart';
import '../../../core/widgets/banner_ad_widget.dart';
import '../../../core/widgets/motion.dart';
import '../../../database/collections/attendance_collection.dart';
import '../../../database/collections/semester_collection.dart';
import '../../../database/collections/subject_collection.dart';
import '../../../engines/attendance_engine.dart';
import '../../../engines/leave_projection.dart';
import '../../../navigation/app_routes.dart';
import '../../analytics/widgets/attendance_overview.dart';
import '../../attendance/providers/attendance_providers.dart';
import '../../settings/models/app_settings.dart';
import '../../settings/providers/semester_provider.dart';
import '../../settings/providers/settings_provider.dart';
import '../../subjects/providers/subject_providers.dart';
import 'leave_planner.dart';

final _marks =
    StreamProvider.autoDispose.family<List<Attendance>, int>((ref, id) {
  final now = DateTime.now();
  final timer = Timer(nextDay(now).difference(now), ref.invalidateSelf);
  ref.onDispose(timer.cancel);
  return ref.watch(attendanceRepositoryProvider).watchAll(id);
});

class BunkSimulatorScreen extends ConsumerStatefulWidget {
  const BunkSimulatorScreen({super.key});
  @override
  ConsumerState<BunkSimulatorScreen> createState() =>
      _BunkSimulatorScreenState();
}

class _BunkSimulatorScreenState extends ConsumerState<BunkSimulatorScreen> {
  int reset = 0;
  @override
  Widget build(BuildContext context) {
    final semester = ref.watch(semesterStateProvider);
    final subjects = ref.watch(subjectsProvider);
    final settings = ref.watch(settingsProvider);
    final marks = semester == null ? null : ref.watch(_marks(semester.id));
    return Scaffold(
        appBar: AppBar(
            title: const FittedBox(
                fit: BoxFit.scaleDown, child: Text('Bunk simulator')),
            leading: BackButton(
                onPressed: () =>
                    InterstitialAdManager.instance.showAdIfAvailable(
                        feature: 'bunk_sim_exit',
                        onNavigation: () {
                          if (mounted) Navigator.of(context).maybePop();
                        })),
            actions: [
              IconButton(
                  tooltip: 'Reset simulation',
                  onPressed: () => setState(() => reset++),
                  icon: const Icon(Icons.restart_alt_rounded))
            ]),
        body: semester == null
            ? Center(
                child: FilledButton(
                    onPressed: () => context.push(AppRoutes.settings),
                    child: const Text('Set up semester')))
            : subjects.hasError || marks!.hasError
                ? Center(
                    child: TextButton(
                        onPressed: () {
                          ref.invalidate(subjectsProvider);
                          ref.invalidate(_marks(semester.id));
                        },
                        child: const Text('Retry simulation')))
                : !subjects.hasValue || !marks.hasValue
                    ? const Center(child: CircularProgressIndicator())
                    : subjects.requireValue.isEmpty
                        ? Center(
                            child: FilledButton(
                                onPressed: () => context.go(AppRoutes.subjects),
                                child: const Text('Add a subject')))
                        : SimulatorPanel(
                            key: ValueKey((semester.id, reset)),
                            semester: semester,
                            subjects: subjects.requireValue,
                            settings: settings,
                            records: marks.requireValue));
  }
}

class SimulatorPanel extends StatefulWidget {
  const SimulatorPanel(
      {super.key,
      required this.semester,
      required this.subjects,
      required this.settings,
      required this.records,
      this.banner = true});
  final Semester semester;
  final List<Subject> subjects;
  final AppSettings settings;
  final List<Attendance> records;
  final bool banner;
  @override
  State<SimulatorPanel> createState() => _SimulatorPanelState();
}

class _SimulatorPanelState extends State<SimulatorPanel> {
  int selected = 0;
  bool dates = false;
  DateTimeRange? range;
  @override
  void didUpdateWidget(SimulatorPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.subjects.any((s) => s.id == selected)) {
      selected = 0;
    }
  }

  @override
  Widget build(BuildContext context) {
    final included = widget.subjects
        .where((s) =>
            s.isActive &&
            (selected == 0 ? s.isIncludedInOverall : s.id == selected))
        .toList();
    final ids = included.map((s) => s.id).toSet();
    final today = calendarDay(DateTime.now());
    final records = widget.records
        .where((a) =>
            a.semesterId == widget.semester.id &&
            ids.contains(a.subjectId) &&
            (!dates || !calendarDay(a.date).isAfter(today)))
        .toList();
    final summary = AttendanceEngine.calculateOverallSummary(
        records, widget.settings, widget.semester);
    final goal = selected == 0 || included.isEmpty
        ? widget.settings.defaultGoalPercentage
        : included.first.goalPercentage;
    return ListView(
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 32),
        children: [
          DropdownButtonFormField<int>(
              key: ValueKey(selected),
              initialValue: selected,
              isExpanded: true,
              decoration: const InputDecoration(
                  labelText: 'Simulate for',
                  prefixIcon: Icon(Icons.auto_stories_outlined)),
              items: [
                const DropdownMenuItem(
                    value: 0, child: Text('Overall attendance')),
                for (final s in widget.subjects)
                  DropdownMenuItem(
                      value: s.id,
                      child: Text(s.name, overflow: TextOverflow.ellipsis))
              ],
              onChanged: (value) => setState(() {
                    selected = value ?? 0;
                    range = null;
                  })),
          const SizedBox(height: 14),
          SwipeSteps(
              onStep: (d) => setState(() => dates = d > 0),
              child: SegmentedButton<bool>(
                  style: SegmentedButton.styleFrom(
                      selectedBackgroundColor:
                          Theme.of(context).colorScheme.primary,
                      selectedForegroundColor:
                          Theme.of(context).colorScheme.onPrimary),
                  segments: const [
                    ButtonSegment(
                        value: false,
                        label: Text('Classes',
                            style: TextStyle(
                                fontFamily: 'PlusJakartaSans',
                                fontWeight: FontWeight.w700))),
                    ButtonSegment(
                        value: true,
                        label: Text('Leave dates',
                            style: TextStyle(
                                fontFamily: 'PlusJakartaSans',
                                fontWeight: FontWeight.w700)))
                  ],
                  selected: {dates},
                  showSelectedIcon: false,
                  onSelectionChanged: (v) => setState(() => dates = v.first))),
          const SizedBox(height: 16),
          if (included.isEmpty)
            const Text(
                'Choose an individual subject or include subjects in overall attendance.')
          else ...[
            Offstage(
                offstage: dates,
                child: TickerMode(
                    enabled: !dates,
                    child: ClassScenario(
                        key: ValueKey(selected),
                        present: summary.effectivePresent,
                        total: summary.effectiveTotal,
                        goal: goal))),
            if (dates)
              LeavePlanner(
                  semester: widget.semester,
                  subjects: included,
                  records: widget.records,
                  present: summary.effectivePresent,
                  total: summary.effectiveTotal,
                  goal: goal,
                  range: range,
                  onPick: (r) => setState(() => range = r))
          ],
          if (widget.banner) const BannerAdWidget()
        ]);
  }
}

class ClassScenario extends StatefulWidget {
  const ClassScenario(
      {super.key,
      required this.present,
      required this.total,
      required this.goal});
  final int present, total;
  final double goal;
  @override
  State<ClassScenario> createState() => _ClassScenarioState();
}

class _ClassScenarioState extends State<ClassScenario> {
  final values = [0, 0, 0, 0];
  void preset(int present, int absent) =>
      setState(() => values.setAll(0, [present, absent, 0, 0]));
  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context), c = t.colorScheme;
    final result = projectClasses(
        present: widget.present,
        total: widget.total,
        attend: values[0],
        miss: values[1],
        medical: values[2],
        gt: values[3]);
    final labels = ['Present', 'Absent', 'Medical', 'GT / Duty'];
    final palette = [
      t.brightness == Brightness.dark
          ? const Color(0xff62e2c4)
          : const Color(0xff00765d),
      c.error,
      c.primary,
      c.onSurfaceVariant
    ];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      AttendanceOverview(
          present: result.present,
          total: result.total,
          before: widget.present,
          beforeTotal: widget.total,
          goal: widget.goal),
      const SizedBox(height: 12),
      Wrap(spacing: 8, runSpacing: 4, children: [
        for (final (label, p, a) in [
          ('Attend 5', 5, 0),
          ('Miss 1', 0, 1),
          ('Miss 3', 0, 3),
          ('Clear', 0, 0)
        ])
          ActionChip(
              label: Text(label,
                  style: const TextStyle(
                      fontFamily: 'PlusJakartaSans',
                      fontWeight: FontWeight.w700)),
              onPressed: () => preset(p, a))
      ]),
      const SizedBox(height: 14),
      Text('Future classes',
          style: t.textTheme.titleLarge
              ?.copyWith(fontWeight: FontWeight.w800, fontSize: 19)),
      const SizedBox(height: 4),
      Text('Preview only. Your attendance stays unchanged.',
          style: t.textTheme.bodySmall),
      const SizedBox(height: 12),
      Material(
          color: t.cardTheme.color,
          borderRadius: BorderRadius.circular(22),
          child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              child: Column(children: [
                for (int i = 0; i < 4; i++) ...[
                  if (i > 0) const Divider(height: 12),
                  Row(children: [
                    CircleAvatar(radius: 5, backgroundColor: palette[i]),
                    const SizedBox(width: 9),
                    Expanded(
                        child: Text(labels[i],
                            style: t.textTheme.titleSmall
                                ?.copyWith(fontWeight: FontWeight.w800))),
                    IconButton(
                        tooltip: 'Decrease ${labels[i]}',
                        onPressed: values[i] == 0
                            ? null
                            : () => setState(() => values[i]--),
                        icon: const Icon(Icons.remove_circle_outline_rounded)),
                    Text('${values[i]}',
                        style: t.textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.w800)),
                    IconButton(
                        tooltip: 'Increase ${labels[i]}',
                        onPressed: values[i] == 30
                            ? null
                            : () => setState(() => values[i]++),
                        icon: const Icon(Icons.add_circle_outline_rounded))
                  ]),
                  if (i >= 2)
                    Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                            i == 2
                                ? 'Counts as present'
                                : 'Excluded from attendance',
                            style: t.textTheme.bodySmall)),
                  Semantics(
                      label: labels[i],
                      child: Slider(
                          activeColor: palette[i],
                          value: values[i].toDouble(),
                          max: 30,
                          divisions: 30,
                          label: '${values[i]}',
                          onChanged: (value) {
                            if (values[i] != value.round()) {
                              setState(() => values[i] = value.round());
                            }
                          }))
                ]
              ])))
    ]);
  }
}

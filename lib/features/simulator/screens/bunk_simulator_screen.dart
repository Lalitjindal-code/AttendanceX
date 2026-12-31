import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/ads/interstitial_ad_manager.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/widgets/banner_ad_widget.dart';
import '../../../core/widgets/motion.dart';
import '../../../core/enums/gt_mode.dart';
import '../../../database/collections/attendance_collection.dart';
import '../../../database/collections/semester_collection.dart';
import '../../../database/collections/subject_collection.dart';
import '../../../engines/attendance_engine.dart';
import '../../../engines/leave_projection.dart';
import '../../../navigation/app_routes.dart';
import '../../analytics/widgets/attendance_overview.dart';
import '../../attendance/providers/attendance_providers.dart';
import 'package:attendify/core/models/app_settings.dart';
import '../../settings/providers/semester_provider.dart';
import '../../settings/providers/settings_provider.dart';
import '../../subjects/providers/subject_providers.dart';
import 'leave_planner.dart';

final _marks = StreamProvider.autoDispose.family<List<Attendance>, int>((
  ref,
  id,
) {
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
          fit: BoxFit.scaleDown,
          child: Text('Bunk simulator'),
        ),
        leading: BackButton(
          onPressed: () => InterstitialAdManager.instance.showAdIfAvailable(
            feature: 'bunk_sim_exit',
            onNavigation: () {
              if (mounted) Navigator.of(context).maybePop();
            },
          ),
        ),
        actions: [
          IconButton(
            tooltip: 'Reset simulation',
            onPressed: () => setState(() => reset++),
            icon: const Icon(Icons.restart_alt_rounded),
          ),
        ],
      ),
      body: semester == null
          ? Center(
              child: FilledButton(
                onPressed: () => context.push(AppRoutes.settings),
                child: const Text('Set up semester'),
              ),
            )
          : subjects.hasError || marks!.hasError
          ? Center(
              child: TextButton(
                onPressed: () {
                  ref.invalidate(subjectsProvider);
                  ref.invalidate(_marks(semester.id));
                },
                child: const Text('Retry simulation'),
              ),
            )
          : !subjects.hasValue || !marks.hasValue
          ? const Center(child: CircularProgressIndicator())
          : subjects.requireValue.isEmpty
          ? Center(
              child: FilledButton(
                onPressed: () => context.go(AppRoutes.subjects),
                child: const Text('Add a subject'),
              ),
            )
          : SimulatorPanel(
              key: ValueKey((semester.id, reset)),
              semester: semester,
              subjects: subjects.requireValue,
              settings: settings,
              records: marks.requireValue,
            ),
    );
  }
}

class SimulatorPanel extends StatefulWidget {
  const SimulatorPanel({
    super.key,
    required this.semester,
    required this.subjects,
    required this.settings,
    required this.records,
    this.banner = true,
  });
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
        .where(
          (s) =>
              s.isActive &&
              (selected == 0 ? s.isIncludedInOverall : s.id == selected),
        )
        .toList();
    final ids = included.map((s) => s.id).toSet();
    final today = calendarDay(DateTime.now());
    final records = widget.records
        .where(
          (a) =>
              a.semesterId == widget.semester.id &&
              ids.contains(a.subjectId) &&
              (!dates || !calendarDay(a.date).isAfter(today)),
        )
        .toList();
    final summary = AttendanceEngine.calculateOverallSummary(
      records,
      widget.settings,
      widget.semester,
    );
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
            prefixIcon: Icon(Icons.auto_stories_outlined),
          ),
          items: [
            const DropdownMenuItem(value: 0, child: Text('Overall attendance')),
            for (final s in widget.subjects.where((s) => s.isActive))
              DropdownMenuItem(
                value: s.id,
                child: Text(s.name, overflow: TextOverflow.ellipsis),
              ),
          ],
          onChanged: (value) => setState(() {
            selected = value ?? 0;
            range = null;
          }),
        ),
        const SizedBox(height: 14),
        SwipeSteps(
          onStep: (d) => setState(() => dates = d > 0),
          child: SegmentedButton<bool>(
            style: SegmentedButton.styleFrom(
              minimumSize: const Size(0, 44),
              side: BorderSide(
                color: Theme.of(
                  context,
                ).colorScheme.outlineVariant.withValues(alpha: .55),
              ),
              selectedBackgroundColor: Theme.of(context).colorScheme.primary,
              selectedForegroundColor: Theme.of(context).colorScheme.onPrimary,
            ),
            segments: const [
              ButtonSegment(
                value: false,
                label: Text(
                  'Classes',
                  style: TextStyle(
                    fontFamily: 'PlusJakartaSans',
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              ButtonSegment(
                value: true,
                label: Text(
                  'Leave dates',
                  style: TextStyle(
                    fontFamily: 'PlusJakartaSans',
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
            selected: {dates},
            showSelectedIcon: false,
            onSelectionChanged: (v) => setState(() => dates = v.first),
          ),
        ),
        const SizedBox(height: 16),
        if (included.isEmpty)
          Text(
            // Distinguish "everything is inactive" (nothing to choose)
            // from "active but excluded from overall" (choice exists).
            widget.subjects.every((s) => !s.isActive)
                ? 'All subjects in this semester are inactive. '
                      'Activate a subject to simulate attendance.'
                : 'Choose an individual subject or include subjects in '
                      'overall attendance.',
          )
        else ...[
          Offstage(
            offstage: dates,
            child: TickerMode(
              enabled: !dates,
              child: ClassScenario(
                key: ValueKey(selected),
                present: summary.effectivePresent,
                total: summary.effectiveTotal,
                goal: goal,
                medicalCountsAsPresent: widget.settings.medicalCountsAsPresent,
                gtMode: widget.settings.gtMode,
              ),
            ),
          ),
          if (dates)
            LeavePlanner(
              semester: widget.semester,
              subjects: included,
              records: widget.records,
              present: summary.effectivePresent,
              total: summary.effectiveTotal,
              goal: goal,
              range: range,
              onPick: (r) => setState(() => range = r),
              medicalCountsAsPresent: widget.settings.medicalCountsAsPresent,
              gtMode: widget.settings.gtMode,
            ),
        ],
        if (widget.banner) const BannerAdWidget(),
      ],
    );
  }
}

class ClassScenario extends StatefulWidget {
  const ClassScenario({
    super.key,
    required this.present,
    required this.total,
    required this.goal,
    this.medicalCountsAsPresent = true,
    this.gtMode = GtMode.exclude,
  });
  final int present, total;
  final double goal;
  final bool medicalCountsAsPresent;
  final GtMode gtMode;
  @override
  State<ClassScenario> createState() => _ClassScenarioState();
}

class _ClassScenarioState extends State<ClassScenario> {
  final values = [0, 0, 0, 0];
  void preset(int present, int absent) =>
      setState(() => values.setAll(0, [present, absent, 0, 0]));

  double _pct(int present, int total) =>
      total <= 0 ? 0.0 : (present / total) * 100;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context), c = t.colorScheme;
    final isDark = t.brightness == Brightness.dark;
    final result = projectClasses(
      present: widget.present,
      total: widget.total,
      attend: values[0],
      miss: values[1],
      medical: values[2],
      gt: values[3],
      medicalCountsAsPresent: widget.medicalCountsAsPresent,
      gtMode: widget.gtMode,
    );

    final beforePct = _pct(widget.present, widget.total);
    final afterPct = _pct(result.present, result.total);
    final delta = afterPct - beforePct;
    final nextSkipPct = _pct(result.present, result.total + 1);
    final nextSkipDrop = nextSkipPct - afterPct;
    final totalPlanned = values[0] + values[1] + values[2] + values[3];

    final suggestion = AttendanceEngine.calculateSmartSuggestion(
      effectivePresent: result.present,
      effectiveTotal: result.total,
      goalPercentage: widget.goal,
    );

    final isSafe = result.total > 0 && afterPct >= widget.goal;
    final isCritical =
        result.total > 0 && afterPct < (widget.goal - 10).clamp(0, 100);
    final statusColor = result.total == 0
        ? c.onSurfaceVariant
        : isSafe
        ? (isDark ? AppColors.presentDark : AppColors.present)
        : isCritical
        ? (isDark ? AppColors.absentDark : AppColors.absent)
        : (isDark ? AppColors.medicalDark : AppColors.medical);
    final statusLabel = result.total == 0
        ? 'No data'
        : isSafe
        ? 'Safe Zone'
        : isCritical
        ? 'High Risk'
        : 'Below Goal';

    final categories = [
      (
        label: 'Present',
        subtitle: 'Increases attended & total',
        icon: Icons.check_circle_rounded,
        color: isDark ? const Color(0xff62e2c4) : const Color(0xff00765d),
      ),
      (
        label: 'Absent',
        subtitle: 'Lowers projected percentage',
        icon: Icons.cancel_rounded,
        color: c.error,
      ),
      (
        label: 'Medical',
        subtitle: 'Counts as present',
        icon: Icons.local_hospital_rounded,
        color: c.primary,
      ),
      (
        label: 'GT / Duty',
        subtitle: 'Excluded from attendance',
        icon: Icons.verified_user_rounded,
        color: c.onSurfaceVariant,
      ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AttendanceOverview(
          present: result.present,
          total: result.total,
          before: widget.present,
          beforeTotal: widget.total,
          goal: widget.goal,
        ),
        const SizedBox(height: 12),

        // Risk & Safe Bunk Projection Card
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: statusColor.withValues(alpha: isDark ? 0.14 : 0.08),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: statusColor.withValues(alpha: isDark ? 0.35 : 0.25),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 6,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: statusColor.withValues(alpha: 0.18),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          isSafe
                              ? Icons.shield_outlined
                              : isCritical
                              ? Icons.warning_amber_rounded
                              : Icons.trending_down_rounded,
                          size: 14,
                          color: statusColor,
                        ),
                        const SizedBox(width: 5),
                        Text(
                          statusLabel,
                          style: t.textTheme.labelSmall?.copyWith(
                            color: statusColor,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (totalPlanned > 0 && widget.total > 0)
                    Text(
                      '${beforePct.toStringAsFixed(1)}% → ${afterPct.toStringAsFixed(1)}% (${delta >= 0 ? '+' : ''}${delta.toStringAsFixed(1)}%)',
                      style: t.textTheme.labelMedium?.copyWith(
                        color: statusColor,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                suggestion.message,
                style: t.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: c.onSurface,
                ),
              ),
              if (result.total > 0) ...[
                const SizedBox(height: 4),
                Text(
                  'Skipping 1 more class would move you to ${nextSkipPct.toStringAsFixed(1)}% (${nextSkipDrop.toStringAsFixed(1)}%).',
                  style: t.textTheme.bodySmall?.copyWith(
                    color: c.onSurfaceVariant,
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 14),

        // Quick Scenario Presets
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            for (final (label, p, a, icon) in [
              ('Attend 5', 5, 0, Icons.trending_up_rounded),
              ('Miss 1', 0, 1, Icons.remove_circle_outline_rounded),
              ('Miss 3', 0, 3, Icons.warning_amber_rounded),
              ('Clear', 0, 0, Icons.refresh_rounded),
            ])
              ActionChip(
                avatar: Icon(icon, size: 16),
                label: Text(
                  label,
                  style: const TextStyle(
                    fontFamily: 'PlusJakartaSans',
                    fontWeight: FontWeight.w700,
                  ),
                ),
                onPressed: () => preset(p, a),
              ),
          ],
        ),
        const SizedBox(height: 18),

        // Future Classes Header
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          runSpacing: 4,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Future classes',
                  style: t.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                    fontSize: 19,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Preview only. Your attendance stays unchanged.',
                  style: t.textTheme.bodySmall?.copyWith(
                    color: c.onSurfaceVariant,
                  ),
                ),
              ],
            ),
            if (totalPlanned > 0)
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: c.primaryContainer,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Text(
                  '$totalPlanned planned',
                  style: t.textTheme.labelSmall?.copyWith(
                    color: c.onPrimaryContainer,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 12),

        // Individual Class Scenario Cards
        for (int i = 0; i < categories.length; i++) ...[
          _buildScenarioCard(
            context,
            index: i,
            label: categories[i].label,
            subtitle: categories[i].subtitle,
            icon: categories[i].icon,
            color: categories[i].color,
            count: values[i],
            beforePct: beforePct,
          ),
          if (i < categories.length - 1) const SizedBox(height: 10),
        ],
      ],
    );
  }

  Widget _buildScenarioCard(
    BuildContext context, {
    required int index,
    required String label,
    required String subtitle,
    required IconData icon,
    required Color color,
    required int count,
    required double beforePct,
  }) {
    final t = Theme.of(context), c = t.colorScheme;
    final hasValue = count > 0;

    // Isolated impact preview for this category alone
    String? impactText;
    if (hasValue && widget.total > 0) {
      final isolated = projectClasses(
        present: widget.present,
        total: widget.total,
        attend: index == 0 ? count : 0,
        miss: index == 1 ? count : 0,
        medical: index == 2 ? count : 0,
        gt: index == 3 ? count : 0,
        medicalCountsAsPresent: widget.medicalCountsAsPresent,
        gtMode: widget.gtMode,
      );
      final diff = _pct(isolated.present, isolated.total) - beforePct;
      impactText = '${diff >= 0 ? '+' : ''}${diff.toStringAsFixed(1)}%';
    }

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 12, 10, 6),
      decoration: BoxDecoration(
        color: t.cardTheme.color ?? c.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: hasValue
              ? color.withValues(alpha: 0.45)
              : c.outlineVariant.withValues(alpha: 0.35),
          width: hasValue ? 1.2 : 1,
        ),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(icon, size: 19, color: color),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 6,
                      runSpacing: 2,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          label,
                          style: t.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        if (impactText != null)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 1,
                            ),
                            decoration: BoxDecoration(
                              color: color.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              impactText,
                              style: t.textTheme.labelSmall?.copyWith(
                                color: color,
                                fontWeight: FontWeight.w700,
                                fontSize: 11,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                    Text(
                      subtitle,
                      style: t.textTheme.bodySmall?.copyWith(
                        color: c.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Decrease $label',
                visualDensity: VisualDensity.compact,
                onPressed: count == 0
                    ? null
                    : () => setState(() => values[index]--),
                icon: const Icon(Icons.remove_circle_outline_rounded),
              ),
              SizedBox(
                width: 24,
                child: Text(
                  '$count',
                  textAlign: TextAlign.center,
                  style: t.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: hasValue ? color : c.onSurface,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Increase $label',
                visualDensity: VisualDensity.compact,
                onPressed: count == 30
                    ? null
                    : () => setState(() => values[index]++),
                icon: const Icon(Icons.add_circle_outline_rounded),
              ),
            ],
          ),
          Semantics(
            label: label,
            child: SliderTheme(
              data: SliderTheme.of(context).copyWith(
                trackHeight: 4,
                thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
                overlayShape: const RoundSliderOverlayShape(overlayRadius: 16),
              ),
              child: Slider(
                activeColor: color,
                inactiveColor: color.withValues(alpha: 0.16),
                value: count.toDouble(),
                max: 30,
                divisions: 30,
                label: '$count',
                onChanged: (value) {
                  if (values[index] != value.round()) {
                    setState(() => values[index] = value.round());
                  }
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:showcaseview/showcaseview.dart';
import '../../../core/enums/day_of_week.dart';
import '../../../core/enums/attendance_status.dart';
import '../../../core/extensions/attendance_status_extension.dart';
import '../../../core/utils/haptics.dart';
import '../../../core/widgets/banner_ad_widget.dart';
import '../../../core/widgets/motion.dart';
import '../../../database/collections/attendance_collection.dart';
import '../../../database/collections/schedule_collection.dart';
import '../../../database/collections/subject_collection.dart';
import '../../../engines/attendance_engine.dart';
import '../../../engines/schedule_engine.dart';
import '../../../navigation/app_routes.dart';
import '../../attendance/providers/attendance_providers.dart';
import '../../tutorials/providers/tutorial_provider.dart';
import '../../settings/providers/semester_provider.dart';
import '../../subjects/providers/subject_providers.dart';
import '../providers/schedule_providers.dart';
import '../widgets/day_selector_pills.dart';
import '../widgets/schedule_timeline_card.dart';
import 'schedule_form_screen.dart';
import 'ocr_import_screen.dart';
import 'timetable_qr_screen.dart';

final _marks = StreamProvider.autoDispose.family<List<Attendance>, DateTime>((
  ref,
  date,
) {
  final semester = ref.watch(semesterStateProvider);
  if (semester == null) return Stream.value([]);
  return ref
      .watch(attendanceRepositoryProvider)
      .watchByDateRange(semester.id, date, date);
});

class ScheduleScreen extends ConsumerStatefulWidget {
  const ScheduleScreen({super.key});
  @override
  ConsumerState<ScheduleScreen> createState() => _ScheduleState();
}

class _ScheduleState extends ConsumerState<ScheduleScreen>
    with WidgetsBindingObserver {
  final qrKey = GlobalKey();
  final importKey = GlobalKey();
  DateTime now = DateTime.now();
  late int day = now.weekday - 1;
  Timer? timer;
  bool active = true;
  final saving = <int>{};
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !ref.read(scheduleTutorialNotifierProvider)) {
        startTutorial([qrKey, importKey], () {
          ref.read(scheduleTutorialNotifierProvider.notifier).markShown();
        });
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
    final date = DateTime.now();
    if (day == now.weekday - 1) day = date.weekday - 1;
    now = date;
    timer = Timer(
      Duration(milliseconds: 60000 - now.second * 1000 - now.millisecond),
      () {
        if (mounted) setState(tick);
      },
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    timer?.cancel();
    super.dispose();
  }

  void change(int value) {
    if (value < 0 || value > 6 || value == day) return;
    Haptics.selection();
    setState(() => day = value);
  }

  Future<void> refresh() async {
    ref.invalidate(subjectsProvider);
    ref.invalidate(allSchedulesProvider);
    ref.invalidate(_marks);
    try {
      await Future.wait([
        ref.read(subjectsProvider.future),
        ref.read(allSchedulesProvider.future),
      ]);
    } catch (_) {
      if (mounted) message('Could not refresh the timetable.');
    }
  }

  void message(String text, [SnackBarAction? action]) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text), action: action));
  }

  Future<void> mark(Schedule slot, AttendanceStatus status) async {
    final current = DateTime.now();
    final semester = ref.read(semesterStateProvider);
    if (semester == null ||
        semester.id != slot.semesterId ||
        slot.dayOfWeek != current.weekday ||
        !AttendanceEngine.isWithinSemester(current, semester) ||
        !DateUtils.isSameDay(current, now)) {
      return;
    }
    if (!saving.add(slot.id)) return;
    final repo = ref.read(attendanceRepositoryProvider);
    try {
      final change = await repo.markWithUndo(
        Attendance()
          ..date = DateTime(current.year, current.month, current.day)
          ..scheduleId = slot.id
          ..subjectId = slot.subjectId
          ..semesterId = semester.id
          ..status = status,
      );
      if (!mounted || ref.read(semesterStateProvider)?.id != semester.id) {
        return;
      }
      if (change == null) {
        message('No attendance change made.');
        return;
      }
      message(
        'Marked ${status.displayName}',
        SnackBarAction(
          label: 'Undo',
          onPressed: () async {
            if (!mounted ||
                ref.read(semesterStateProvider)?.id != semester.id) {
              return;
            }
            try {
              final ok = await repo.undoMark(change);
              if (mounted && !ok) message('A newer mark was kept.');
            } catch (_) {
              if (mounted) message('Unable to undo attendance.');
            }
          },
        ),
      );
    } catch (_) {
      if (mounted) message('Attendance could not be saved.');
    } finally {
      saving.remove(slot.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final subs = ref.watch(subjectsProvider),
        slots = ref.watch(allSchedulesProvider);
    final semester = ref.watch(semesterStateProvider);
    final date = DateTime(now.year, now.month, now.day);
    final today =
        day + 1 == now.weekday &&
        semester != null &&
        AttendanceEngine.isWithinSemester(now, semester);
    final marks = today ? ref.watch(_marks(date)) : null;
    final ready = subs.valueOrNull?.isNotEmpty == true;
    void edit([Schedule? s]) =>
        showScheduleFormSheet(context, scheduleId: s?.id, dayOfWeek: day + 1);
    return Scaffold(
      appBar: AppBar(
        title: const FittedBox(fit: BoxFit.scaleDown, child: Text('Schedule')),
        actions: [
          Showcase(
            key: qrKey,
            description: 'Share your timetable or scan a classmate QR code.',
            child: IconButton(
              tooltip: 'Share or scan timetable QR',
              icon: const Icon(Icons.qr_code_rounded),
              onPressed: () async {
                final count = await Navigator.of(context).push<int>(
                  MaterialPageRoute(builder: (_) => const TimetableQrScreen()),
                );
                if (count != null && mounted) {
                  message('Added $count classes.');
                }
              },
            ),
          ),
          Showcase(
            key: importKey,
            description: 'Import your timetable from a photo.',
            child: IconButton(
              tooltip: 'Import from photo',
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const OcrImportScreen()),
              ),
              icon: const Icon(Icons.document_scanner_outlined),
            ),
          ),
          if (ready)
            IconButton.filled(
              tooltip: 'Add class',
              onPressed: () => edit(),
              icon: const Icon(Icons.add),
            ),
          const SizedBox(width: 12),
        ],
      ),
      body: subs.hasError || slots.hasError
          ? Center(
              child: FilledButton(
                onPressed: refresh,
                child: const Text('Retry loading timetable'),
              ),
            )
          : !subs.hasValue || !slots.hasValue
          ? const Center(child: CircularProgressIndicator())
          : !ready
          ? Center(
              child: FilledButton.icon(
                onPressed: () => context.go(AppRoutes.subjects),
                icon: const Icon(Icons.auto_stories_rounded),
                label: const Text('Add your first subject'),
              ),
            )
          : RefreshIndicator(
              onRefresh: refresh,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                children: [
                  if (marks?.hasError == true)
                    TextButton(
                      onPressed: () => ref.invalidate(_marks(date)),
                      child: const Text('Retry loading attendance'),
                    ),
                  WeekAgenda(
                    day: day,
                    now: now,
                    subjects: subs.requireValue,
                    slots: slots.requireValue,
                    change: change,
                    onEdit: edit,
                    onMark: marks?.hasValue == true && !marks!.hasError
                        ? mark
                        : null,
                    marks: marks?.valueOrNull ?? const [],
                  ),
                  const BannerAdWidget(),
                  const SizedBox(height: 28),
                ],
              ),
            ),
    );
  }
}

class WeekAgenda extends StatelessWidget {
  const WeekAgenda({
    super.key,
    required this.day,
    required this.now,
    required this.subjects,
    required this.slots,
    required this.change,
    required this.onEdit,
    required this.onMark,
    required this.marks,
  });
  final int day;
  final DateTime now;
  final List<Subject> subjects;
  final List<Schedule> slots;
  final List<Attendance> marks;
  final ValueChanged<int> change;
  final void Function([Schedule?]) onEdit;
  final Future<void> Function(Schedule, AttendanceStatus)? onMark;
  @override
  Widget build(BuildContext context) {
    final byId = {for (final s in subjects) s.id: s};
    final statuses = {
      for (final m in marks) (m.scheduleId, m.subjectId): m.status,
    };
    final counts = List.filled(7, 0);
    final list = <Schedule>[];
    for (final s in slots) {
      if (!byId.containsKey(s.subjectId) ||
          s.dayOfWeek < 1 ||
          s.dayOfWeek > 7) {
        continue;
      }
      counts[s.dayOfWeek - 1]++;
      if (s.dayOfWeek == day + 1) list.add(s);
    }
    int minutes(String time) {
      try {
        return ScheduleEngine.timeToMinutes(time);
      } catch (_) {
        return -1;
      }
    }

    list.sort((a, b) => minutes(a.startTime).compareTo(minutes(b.startTime)));
    final minute = now.hour * 60 + now.minute;
    final t = Theme.of(context);
    final label = DayOfWeek.values[day].label;
    final total = list.fold<int>(
      0,
      (n, s) =>
          n +
          (minutes(s.endTime) - minutes(s.startTime)).clamp(0, 1440).toInt(),
    );
    final duration = [
      if (total >= 60) '${total ~/ 60}h',
      if (total % 60 != 0) '${total % 60}m',
    ].join(' ');
    return Column(
      children: [
        DaySelectorPills(
          counts: counts,
          selectedDayIndex: day,
          onDaySelected: change,
          today: now.weekday - 1,
        ),
        SwipeSteps(
          onStep: (d) => change(day + d),
          child: Row(
            children: [
              IconButton(
                tooltip: 'Previous day',
                onPressed: day > 0 ? () => change(day - 1) : null,
                icon: const Icon(Icons.chevron_left),
              ),
              Expanded(
                child: Column(
                  children: [
                    Text(
                      label,
                      style: t.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    if (list.isNotEmpty)
                      Text(
                        '${list.length} ${list.length == 1 ? 'class' : 'classes'}  ·  $duration',
                        style: t.textTheme.bodySmall,
                      ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Next day',
                onPressed: day < 6 ? () => change(day + 1) : null,
                icon: const Icon(Icons.chevron_right),
              ),
            ],
          ),
        ),
        if (onMark != null && list.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text(
              'Swipe left for absent  ·  Right for present',
              textAlign: TextAlign.center,
              style: t.textTheme.bodySmall,
            ),
          ),
        TweenAnimationBuilder<double>(
          key: ValueKey(day),
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 270),
          curve: Curves.easeOutCubic,
          tween: Tween(begin: 0, end: 1),
          builder: (_, v, child) => Transform.translate(
            offset: Offset(0, 14 * (1 - v)),
            child: Opacity(opacity: v, child: child),
          ),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                if (list.isEmpty) ...[
                  const SizedBox(height: 28),
                  Icon(
                    Icons.event_available_rounded,
                    size: 46,
                    color: t.colorScheme.primary,
                  ),
                  const SizedBox(height: 12),
                  Text('No classes on $label', style: t.textTheme.titleMedium),
                  const SizedBox(height: 14),
                  OutlinedButton.icon(
                    onPressed: () => onEdit(),
                    icon: const Icon(Icons.add),
                    label: const Text('Add class'),
                  ),
                ],
                for (int i = 0; i < list.length; i++)
                  Builder(
                    builder: (context) {
                      final s = list[i],
                          start = minutes(s.startTime),
                          end = minutes(s.endTime);
                      final gap = i == 0
                          ? 0
                          : start - minutes(list[i - 1].endTime);
                      return Column(
                        children: [
                          if (gap >= 15)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 12),
                              child: Text(
                                '$gap min break',
                                style: t.textTheme.labelMedium,
                              ),
                            ),
                          Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: ScheduleTimelineCard(
                              key: ValueKey(s.id),
                              schedule: s,
                              subject: byId[s.subjectId]!,
                              live:
                                  day + 1 == now.weekday &&
                                  start >= 0 &&
                                  start <= minute &&
                                  minute < end,
                              status: statuses[(s.id, s.subjectId)],
                              onEdit: () => onEdit(s),
                              onMark: onMark == null
                                  ? null
                                  : (status) => onMark!(s, status),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

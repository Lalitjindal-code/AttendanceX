import '../../../core/widgets/motion.dart';
import 'timetable_qr_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/constants/app_spacing.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/enums/day_of_week.dart';
import '../../../navigation/app_routes.dart';
import '../../subjects/providers/subject_providers.dart';
import '../providers/schedule_providers.dart';
import '../widgets/day_selector_pills.dart';
import '../widgets/schedule_timeline_card.dart';
import 'schedule_form_screen.dart';
import '../../../core/utils/haptics.dart';
import 'package:flutter/rendering.dart';
import '../../../core/widgets/banner_ad_widget.dart';
import 'ocr_import_screen.dart';
import 'package:showcaseview/showcaseview.dart';
import '../../tutorials/providers/tutorial_provider.dart';

class ScheduleScreen extends ConsumerStatefulWidget {
  const ScheduleScreen({super.key});

  @override
  ConsumerState<ScheduleScreen> createState() => _ScheduleScreenState();
}

class _ScheduleScreenState extends ConsumerState<ScheduleScreen> {
  final ScrollController _scrollController = ScrollController();
  int _currentDayIndex = 0;
  int _direction = 1;
  void _changeDay(int index) {
    if (index == _currentDayIndex ||
        index < 0 ||
        index >= DayOfWeek.values.length) return;
    Haptics.selection();
    setState(() {
      _direction = index > _currentDayIndex ? 1 : -1;
      _currentDayIndex = index;
    });
  }

  bool _isFabExtended = true;
  final GlobalKey _importScheduleKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    _currentDayIndex = DateTime.now().weekday - 1;
    _scrollController.addListener(_onScroll);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final hasShown = ref.read(scheduleTutorialNotifierProvider);
      if (!hasShown) {
        ShowCaseWidget.of(context).startShowCase([_importScheduleKey]);
        ref.read(scheduleTutorialNotifierProvider.notifier).markShown();
      }
    });
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_scrollController.position.userScrollDirection ==
        ScrollDirection.reverse) {
      if (_isFabExtended) {
        setState(() => _isFabExtended = false);
      }
    } else if (_scrollController.position.userScrollDirection ==
        ScrollDirection.forward) {
      if (!_isFabExtended) {
        setState(() => _isFabExtended = true);
      }
    }
  }

  Future<void> _onRefresh() async {
    Haptics.selection();
    ref.invalidate(subjectsProvider);
    ref.invalidate(allSchedulesProvider);
    await Future.delayed(const Duration(milliseconds: 500));
  }

  @override
  Widget build(BuildContext context) {
    final subjectsAsync = ref.watch(subjectsProvider);

    return Scaffold(
      body: RefreshIndicator(
        color: Theme.of(context).colorScheme.primary,
        backgroundColor: Theme.of(context).colorScheme.surfaceContainer,
        onRefresh: _onRefresh,
        child: CustomScrollView(
          controller: _scrollController,
          slivers: [
            SliverAppBar(
              title: Text(AppStrings.scheduleTitle,
                  style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurface,
                      fontWeight: FontWeight.bold)),
              floating: true,
              pinned: true,
              backgroundColor: Theme.of(context).colorScheme.surface,
              surfaceTintColor: Colors.transparent,
              iconTheme:
                  IconThemeData(color: Theme.of(context).colorScheme.onSurface),
              actions: [
                IconButton(
                  tooltip: 'Share or scan timetable QR',
                  icon: const Icon(Icons.qr_code_rounded),
                  onPressed: () async {
                    final count = await Navigator.of(context).push<int>(
                        MaterialPageRoute(
                            builder: (_) => const TimetableQrScreen()));
                    if (count != null && context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                          content:
                              Text('Added $count classes to your timetable.')));
                    }
                  },
                ),
                Showcase(
                  key: _importScheduleKey,
                  description: 'Tap here to import your timetable from a photo',
                  child: IconButton(
                    icon: Icon(Icons.document_scanner_outlined,
                        color: Theme.of(context).colorScheme.onSurface),
                    tooltip: 'Import from Photo',
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => const OcrImportScreen(),
                      ),
                    ),
                  ),
                ),
                if (subjectsAsync.valueOrNull?.isNotEmpty == true)
                  IconButton(
                    icon: Icon(Icons.add,
                        color: Theme.of(context).colorScheme.onSurface),
                    tooltip: 'Add Class',
                    onPressed: () => showScheduleFormSheet(context,
                        dayOfWeek: DayOfWeek.values[_currentDayIndex].value),
                  ),
              ],
            ),
            subjectsAsync.when(
              data: (subjects) {
                if (subjects.isEmpty) {
                  return SliverFillRemaining(
                    hasScrollBody: false,
                    child: Center(
                      child: Padding(
                        padding: const EdgeInsets.all(AppSpacing.xl),
                        child: Container(
                          padding: const EdgeInsets.all(32),
                          decoration: BoxDecoration(
                            color:
                                Theme.of(context).colorScheme.surfaceContainer,
                            borderRadius: BorderRadius.circular(24),
                            border: Border.all(
                              color:
                                  Theme.of(context).colorScheme.outlineVariant,
                            ),
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                padding: const EdgeInsets.all(20),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF7E73FF)
                                      .withValues(alpha: 0.2),
                                  shape: BoxShape.circle,
                                ),
                                child: const Icon(
                                  Icons.menu_book_rounded,
                                  size: 48,
                                  color: Color(0xFF7E73FF),
                                ),
                              ),
                              const SizedBox(height: AppSpacing.lg),
                              Text(
                                'No subjects available',
                                textAlign: TextAlign.center,
                                style: Theme.of(context)
                                    .textTheme
                                    .titleLarge
                                    ?.copyWith(
                                      color: Theme.of(context)
                                          .colorScheme
                                          .onSurface,
                                      fontWeight: FontWeight.bold,
                                    ),
                              ),
                              const SizedBox(height: AppSpacing.sm),
                              Text(
                                'Please create a subject first to build your schedule.',
                                textAlign: TextAlign.center,
                                style: Theme.of(context)
                                    .textTheme
                                    .bodyMedium
                                    ?.copyWith(
                                      color: Theme.of(context)
                                          .colorScheme
                                          .onSurface
                                          .withValues(alpha: 0.6),
                                    ),
                              ),
                              const SizedBox(height: AppSpacing.xl),
                              FilledButton.icon(
                                onPressed: () => context.go(AppRoutes.subjects),
                                style: FilledButton.styleFrom(
                                  backgroundColor:
                                      Theme.of(context).colorScheme.primary,
                                  foregroundColor:
                                      Theme.of(context).colorScheme.onPrimary,
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 24, vertical: 12),
                                  shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(12)),
                                ),
                                icon: const Icon(Icons.add_rounded),
                                label: const Text('Go to Subjects'),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                }

                return SliverList(
                  delegate: SliverChildListDelegate([
                    DaySelectorPills(
                      days: DayOfWeek.values,
                      selectedDayIndex: _currentDayIndex,
                      onDaySelected: _changeDay,
                    ),
                    SwipeSteps(
                        onStep: (delta) => _changeDay(_currentDayIndex + delta),
                        child: Row(children: [
                          IconButton(
                              tooltip: 'Previous day',
                              onPressed: _currentDayIndex == 0
                                  ? null
                                  : () => _changeDay(_currentDayIndex - 1),
                              icon: const Icon(Icons.chevron_left_rounded)),
                          Expanded(
                              child: Column(children: [
                            Text(DayOfWeek.values[_currentDayIndex].label,
                                semanticsLabel:
                                    DayOfWeek.values[_currentDayIndex].label,
                                style: Theme.of(context).textTheme.titleMedium),
                            Text('Swipe to change day',
                                style: Theme.of(context).textTheme.bodySmall),
                          ])),
                          IconButton(
                              tooltip: 'Next day',
                              onPressed: _currentDayIndex == 6
                                  ? null
                                  : () => _changeDay(_currentDayIndex + 1),
                              icon: const Icon(Icons.chevron_right_rounded)),
                        ])),
                    const SizedBox(height: AppSpacing.md),
                    TweenAnimationBuilder<double>(
                        key: ValueKey(_currentDayIndex),
                        tween: Tween(begin: 0.0, end: 1.0),
                        duration: MediaQuery.disableAnimationsOf(context)
                            ? Duration.zero
                            : const Duration(milliseconds: 235),
                        curve: Curves.easeOutCubic,
                        builder: (context, t, child) => FractionalTranslation(
                            translation: Offset(_direction * .12 * (1 - t), 0),
                            child: Opacity(opacity: t, child: child)),
                        child: _DayScheduleView(
                            dayOfWeek:
                                DayOfWeek.values[_currentDayIndex].value)),
                    const SizedBox(height: 16),
                    const BannerAdWidget(),
                    const SizedBox(height: 24),
                  ]),
                );
              },
              loading: () => const SliverFillRemaining(
                child: Center(child: CircularProgressIndicator()),
              ),
              error: (err, stack) => SliverFillRemaining(
                child: Center(child: Text('Error: $err')),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DayScheduleView extends ConsumerWidget {
  final int dayOfWeek;

  const _DayScheduleView({required this.dayOfWeek});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // We use allSchedules to avoid loading states when changing days
    final schedulesAsync = ref.watch(allSchedulesProvider);

    if (schedulesAsync.hasValue) {
      final allSchedules = schedulesAsync.requireValue;
      final schedules = allSchedules
          .where((s) => s.dayOfWeek == dayOfWeek)
          .toList()
        ..sort((a, b) => a.startTime.compareTo(b.startTime));

      if (schedules.isEmpty) {
        return Padding(
          padding: const EdgeInsets.all(AppSpacing.xxl),
          child: Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  Icons.event_available_outlined,
                  size: 64,
                  color: Theme.of(context).colorScheme.outlineVariant,
                ),
                const SizedBox(height: AppSpacing.md),
                Text(
                  'No classes scheduled for today.',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        color: Theme.of(context).colorScheme.outline,
                      ),
                ),
              ],
            ),
          ),
        );
      }

      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
        child: Column(
          children: List.generate(schedules.length, (index) {
            final schedule = schedules[index];
            final subjectsAsync = ref.watch(subjectsProvider);

            if (!subjectsAsync.hasValue) return const SizedBox.shrink();
            final subjectList = subjectsAsync.requireValue;

            final subjectIndex =
                subjectList.indexWhere((s) => s.id == schedule.subjectId);
            if (subjectIndex == -1) return const SizedBox.shrink();
            final subject = subjectList[subjectIndex];

            return ScheduleTimelineCard(
              schedule: schedule,
              subject: subject,
              isFirst: index == 0,
              isLast: index == schedules.length - 1,
              onEdit: () => showScheduleFormSheet(context,
                  scheduleId: schedule.id, dayOfWeek: dayOfWeek),
            );
          }),
        ),
      );
    } else if (schedulesAsync.isLoading) {
      return const Padding(
        padding: EdgeInsets.all(AppSpacing.xl),
        child: Center(child: CircularProgressIndicator()),
      );
    } else if (schedulesAsync.hasError) {
      return Padding(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: Center(child: Text('Error: ${schedulesAsync.error}')),
      );
    }

    return const SizedBox.shrink();
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:collection/collection.dart';
import 'package:intl/intl.dart';
import '../../../navigation/app_routes.dart';
import '../../../core/enums/attendance_status.dart';
import '../../../core/extensions/attendance_status_extension.dart';
import '../../calendar/widgets/mark_exam_dialog.dart';
import '../../subjects/providers/subject_providers.dart';
import '../../settings/providers/semester_provider.dart';
import '../../attendance/providers/attendance_providers.dart';
import 'package:attendify/features/planner/widgets/task_card.dart';
import 'package:attendify/features/planner/screens/task_form_screen.dart';
import '../providers/dashboard_provider.dart';
import '../models/dashboard_state.dart';
import '../widgets/lecture_card.dart';
import '../widgets/dashboard_header.dart';
import '../widgets/hero_health_card.dart';
import '../widgets/quick_stats_row.dart';
import '../widgets/next_class_card.dart';
import '../widgets/timeline_connector.dart';
import '../../auth/providers/auth_provider.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:shimmer/shimmer.dart';
import '../../../core/utils/haptics.dart';
import '../../../core/widgets/banner_ad_widget.dart';
import 'package:showcaseview/showcaseview.dart';
import '../../tutorials/providers/tutorial_provider.dart';

import '../../profile/providers/active_profile_provider.dart';
import '../../settings/providers/settings_provider.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:firebase_remote_config/firebase_remote_config.dart';
import '../../../services/update_service.dart';
import '../../../services/preferences_service.dart';
import '../../../core/widgets/update_dialog.dart';
import '../../../core/widgets/whats_new_dialog.dart';
import '../../../core/providers/firebase_provider.dart';

class DashboardScreen extends ConsumerStatefulWidget {
  const DashboardScreen({super.key});

  @override
  ConsumerState<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends ConsumerState<DashboardScreen> {
  Future<void> _markWithUndo(int scheduleId, int subjectId,
      AttendanceStatus status, String name) async {
    final messenger = ScaffoldMessenger.of(context);
    final repo = ref.read(attendanceRepositoryProvider);
    try {
      final change = await ref
          .read(dashboardNotifierProvider.notifier)
          .markAttendance(scheduleId, subjectId, status);
      if (!mounted ||
          change == null ||
          ref.read(semesterStateProvider)?.id != change.semesterId) {
        return;
      }
      messenger.removeCurrentSnackBar();
      messenger.showSnackBar(SnackBar(
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 6),
        content: Text('$name · ${status.displayName}'),
        action: SnackBarAction(
            label: 'Undo',
            onPressed: () async {
              if (!mounted ||
                  ref.read(semesterStateProvider)?.id != change.semesterId) {
                return;
              }
              try {
                final ok = await repo.undoMark(change);
                if (mounted && !ok) {
                  messenger.showSnackBar(const SnackBar(
                      content: Text(
                          'Attendance has changed since then. Latest mark kept.')));
                }
              } catch (_) {
                if (mounted) {
                  messenger.showSnackBar(const SnackBar(
                      content:
                          Text('Could not undo. Please check this class.')));
                }
              }
            }),
      ));
    } catch (_) {
      if (mounted) {
        messenger.showSnackBar(const SnackBar(
            content: Text('Could not save attendance. Please try again.')));
      }
    }
  }

  final GlobalKey _headerKey = GlobalKey();
  final GlobalKey _heroHealthKey = GlobalKey();
  final GlobalKey _quickStatsKey = GlobalKey();
  final GlobalKey _scheduleKey = GlobalKey();
  bool _hasShownProfilePopup = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final hasShown = ref.read(dashboardTutorialNotifierProvider);
      if (!hasShown) {
        ShowcaseView.get().startShowCase([
          _headerKey,
          _heroHealthKey,
          _scheduleKey,
        ]);
        ref.read(dashboardTutorialNotifierProvider.notifier).markShown();
      }
      _checkAppUpdate();
    });
  }

  Future<void> _checkAppUpdate() async {
    try {
      final firebaseApp = await ref.read(firebaseInitProvider.future);
      if (firebaseApp == null) return;

      final packageInfo = await PackageInfo.fromPlatform();
      final currentVersion = packageInfo.version;

      final prefs = PreferencesService.instance;
      final lastSeenVersion =
          prefs.getStringNullable(PreferencesService.keyLastSeenAppVersion);

      final remoteConfig = FirebaseRemoteConfig.instance;
      final updateService = UpdateService(remoteConfig);
      await updateService.initialize();

      if (lastSeenVersion != null && lastSeenVersion != currentVersion) {
        if (mounted) {
          final releaseNotes = remoteConfig.getString('update_release_notes');
          await showDialog(
            context: context,
            builder: (context) => WhatsNewDialog(
              releaseNotes: releaseNotes,
              version: currentVersion,
            ),
          );
        }
      }
      await prefs.setString(
          PreferencesService.keyLastSeenAppVersion, currentVersion);

      final updateInfo = await updateService.checkForUpdate();

      if (updateInfo.isUpdateAvailable && mounted) {
        showDialog(
          context: context,
          barrierDismissible: !updateInfo.isMandatory,
          builder: (context) => UpdateDialog(
            updateInfo: updateInfo,
            updateService: updateService,
          ),
        );
      }
    } catch (e) {
      debugPrint('Error checking for updates: $e');
    }
  }

  void _showCompleteProfileDialog() {
    if (_hasShownProfilePopup) return;
    _hasShownProfilePopup = true;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (context) => AlertDialog(
          title: const Text('Complete Your Profile'),
          content: const Text(
              'Please update your Branch and Semester in your profile to get the best experience.'),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(context);
              },
              child: const Text('Later'),
            ),
            FilledButton(
              onPressed: () {
                Navigator.pop(context);
                context.push(AppRoutes.profile);
              },
              child: const Text('Go to Profile'),
            ),
          ],
        ),
      );
    });
  }

  Future<void> _onRefresh(WidgetRef ref) async {
    Haptics.selection();
    ref.invalidate(dashboardNotifierProvider);
    ref.invalidate(subjectsProvider);
    await Future.delayed(const Duration(milliseconds: 500));
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(activeProfileStreamProvider, (previous, next) {
      final profile = next.valueOrNull;
      if (profile != null) {
        final settings = ref.read(settingsProvider);
        if (settings.isOnboardingComplete &&
            (profile.branch == null ||
                profile.branch!.isEmpty ||
                profile.currentSemester == null ||
                profile.currentSemester!.isEmpty)) {
          _showCompleteProfileDialog();
        }
      }
    });

    final stateStream = ref.watch(dashboardNotifierProvider);
    final user = ref.watch(authStateProvider).valueOrNull;
    final userName = user?.displayName;

    return Scaffold(
      body: stateStream.when(
        skipLoadingOnReload: true,
        data: (state) {
          if (state.isLoading) {
            return _buildSkeleton(context);
          }

          if (state.errorMessage != null) {
            return Center(child: Text('Error: ${state.errorMessage}'));
          }

          final pendingLectures = state.pendingLectures;
          final markedLectures = state.markedLectures;

          final pendingCount = pendingLectures.length;
          final taskCount = state.upcomingTasks.length;
          String subtitle = '';
          if (pendingCount > 0 && taskCount > 0) {
            subtitle =
                'You have $pendingCount classes & $taskCount deadlines today';
          } else if (pendingCount > 0) {
            subtitle = 'You have $pendingCount classes remaining today';
          } else if (taskCount > 0) {
            subtitle = 'You have $taskCount deadlines coming up';
          } else {
            subtitle = 'You are all caught up! 🌟';
          }

          return SafeArea(
            child: RefreshIndicator(
              onRefresh: () => _onRefresh(ref),
              color: Theme.of(context).colorScheme.primary,
              backgroundColor: Theme.of(context).colorScheme.surfaceContainer,
              child: CustomScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                slivers: [
                  SliverToBoxAdapter(
                    child: Showcase(
                      key: _headerKey,
                      description:
                          'Welcome to your Dashboard! Start your day here.',
                      child: DashboardHeader(
                        subtitle: subtitle,
                        userName: userName ?? 'User',
                        photoUrl: user?.photoURL,
                      ).animate().fade(duration: 400.ms).slideY(
                          begin: 0.1,
                          duration: 400.ms,
                          curve: Curves.easeOutQuad),
                    ),
                  ),

                  // Hero Attendance Health Card
                  SliverToBoxAdapter(
                    child: Showcase(
                      key: _heroHealthKey,
                      description:
                          'Track your overall attendance health. Keep it in the green zone!',
                      child: HeroHealthCard(
                          state: state,
                          goal: ref.watch(settingsProvider
                              .select((s) => s.defaultGoalPercentage)),
                          onDetails: () => context.push(AppRoutes.analytics)),
                    ),
                  ),

                  SliverToBoxAdapter(
                      child: Showcase(
                    key: _scheduleKey,
                    description: 'Mark each class or edit the full day.',
                    child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 20, 16, 0),
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(children: [
                                Expanded(
                                    child: Text("Today's classes",
                                        style: Theme.of(context)
                                            .textTheme
                                            .titleLarge)),
                                if (pendingLectures.isNotEmpty ||
                                    markedLectures.isNotEmpty)
                                  IconButton(
                                      icon: const Icon(
                                          Icons.edit_calendar_rounded),
                                      tooltip: 'Mark Full Day',
                                      onPressed: () =>
                                          _showMarkFullDayBottomSheet(
                                              context, ref, DateTime.now())),
                              ]),
                              if (pendingLectures.isNotEmpty ||
                                  markedLectures.isNotEmpty) ...[
                                Text(
                                    '${markedLectures.length} of ${markedLectures.length + pendingCount} marked',
                                    style:
                                        Theme.of(context).textTheme.bodyMedium),
                                const SizedBox(height: 8),
                                ExcludeSemantics(
                                    child: TweenAnimationBuilder<double>(
                                  tween: Tween(
                                      begin: 0,
                                      end: state.todayProgressPercentage),
                                  duration:
                                      MediaQuery.disableAnimationsOf(context)
                                          ? Duration.zero
                                          : const Duration(milliseconds: 320),
                                  builder: (context, v, _) =>
                                      LinearProgressIndicator(
                                          value: v,
                                          minHeight: 6,
                                          borderRadius:
                                              BorderRadius.circular(6)),
                                )),
                                const SizedBox(height: 8),
                              ],
                            ])),
                  )),
                  if (pendingLectures.isNotEmpty)
                    SliverToBoxAdapter(
                        child: PendingClasses(
                            classes: pendingLectures,
                            hasMarked: markedLectures.isNotEmpty,
                            onMore: (item) =>
                                _showAttendanceBottomSheet(context, ref, item),
                            onMark: (item, status) => _markWithUndo(
                                item.schedule.id,
                                item.subject.id,
                                status,
                                item.subject.name))),
                  if (pendingLectures.isEmpty && markedLectures.isEmpty)
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.all(48.0),
                        child: Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.event_busy_rounded,
                                  size: 64,
                                  color: Theme.of(context)
                                      .colorScheme
                                      .surfaceContainerHighest),
                              const SizedBox(height: 16),
                              Text(
                                'No lectures scheduled for today.',
                                style: TextStyle(
                                    fontSize: 16,
                                    color: Theme.of(context)
                                        .colorScheme
                                        .onSurfaceVariant),
                              ),
                              const SizedBox(height: 24),
                              Wrap(
                                spacing: 12,
                                runSpacing: 12,
                                alignment: WrapAlignment.center,
                                children: [
                                  OutlinedButton.icon(
                                    onPressed: () =>
                                        context.go(AppRoutes.schedule),
                                    icon: const Icon(
                                        Icons.edit_calendar_rounded,
                                        size: 18),
                                    label: const Text('Edit Timetable'),
                                    style: OutlinedButton.styleFrom(
                                      foregroundColor:
                                          Theme.of(context).colorScheme.primary,
                                      side: BorderSide(
                                          color: Theme.of(context)
                                              .colorScheme
                                              .primary
                                              .withValues(alpha: 0.5)),
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 16, vertical: 12),
                                      shape: RoundedRectangleBorder(
                                          borderRadius:
                                              BorderRadius.circular(12)),
                                    ),
                                  ),
                                  OutlinedButton.icon(
                                    onPressed: () =>
                                        context.go(AppRoutes.planner),
                                    icon: const Icon(Icons.add_task_rounded,
                                        size: 18),
                                    label: const Text('Go to Planner'),
                                    style: OutlinedButton.styleFrom(
                                      foregroundColor: Theme.of(context)
                                          .colorScheme
                                          .secondary,
                                      side: BorderSide(
                                          color: Theme.of(context)
                                              .colorScheme
                                              .secondary
                                              .withValues(alpha: 0.5)),
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 16, vertical: 12),
                                      shape: RoundedRectangleBorder(
                                          borderRadius:
                                              BorderRadius.circular(12)),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      )
                          .animate()
                          .fade(delay: 300.ms)
                          .scale(begin: const Offset(0.9, 0.9)),
                    )
                  else if (pendingLectures.isEmpty)
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 24.0, vertical: 8.0),
                        child: Container(
                          padding: const EdgeInsets.all(24),
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: [
                                Theme.of(context)
                                    .colorScheme
                                    .surfaceContainerHigh,
                                Theme.of(context).colorScheme.surfaceContainer,
                              ],
                            ),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: Theme.of(context)
                                  .colorScheme
                                  .primary
                                  .withValues(alpha: 0.2),
                              width: 1,
                            ),
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 80,
                                height: 80,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  gradient: RadialGradient(
                                    colors: [
                                      Theme.of(context)
                                          .colorScheme
                                          .primary
                                          .withValues(alpha: 0.2),
                                      Colors.transparent,
                                    ],
                                  ),
                                ),
                                child: Center(
                                  child: Container(
                                    width: 48,
                                    height: 48,
                                    decoration: BoxDecoration(
                                      color:
                                          Theme.of(context).colorScheme.primary,
                                      shape: BoxShape.circle,
                                    ),
                                    child: Icon(Icons.check_rounded,
                                        color: Theme.of(context)
                                            .colorScheme
                                            .onPrimary,
                                        size: 32),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 16),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'All caught up for today!',
                                      style: TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.bold,
                                        color: Theme.of(context)
                                            .colorScheme
                                            .primary,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      'Great job! You have no pending classes.',
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: Theme.of(context)
                                            .colorScheme
                                            .onSurface
                                            .withValues(alpha: 0.6),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const Text('🎉', style: TextStyle(fontSize: 32)),
                            ],
                          ),
                        ),
                      )
                          .animate()
                          .fade(delay: 300.ms)
                          .scale(begin: const Offset(0.9, 0.9)),
                    ),

                  if (state.patternInsight != null)
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 24.0, vertical: 8.0),
                        child: Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: [
                                Theme.of(context)
                                    .colorScheme
                                    .surfaceContainerHigh,
                                Theme.of(context).colorScheme.surfaceContainer,
                              ],
                            ),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: Theme.of(context)
                                  .colorScheme
                                  .primary
                                  .withValues(alpha: 0.25),
                            ),
                          ),
                          child: Row(
                            children: [
                              Icon(Icons.lightbulb_outline_rounded,
                                  color: Theme.of(context).colorScheme.primary,
                                  size: 24),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  state.patternInsight!,
                                  style: TextStyle(
                                    fontSize: 13,
                                    color:
                                        Theme.of(context).colorScheme.onSurface,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ).animate().fade(delay: 150.ms).slideY(begin: 0.1),
                    ),

                  // Quick Stats Row
                  SliverToBoxAdapter(
                    child: Showcase(
                      key: _quickStatsKey,
                      description:
                          'Quick summary of classes attended and bunked.',
                      child: QuickStatsRow(quickStats: state.quickStats)
                          .animate()
                          .fade(delay: 200.ms, duration: 400.ms)
                          .slideY(
                              begin: 0.1,
                              delay: 200.ms,
                              duration: 400.ms,
                              curve: Curves.easeOutQuad),
                    ),
                  ),

                  // Upcoming Deadlines Section
                  if (state.upcomingTasks.isNotEmpty) ...[
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 24, 16, 8),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'Upcoming Deadlines',
                              style: Theme.of(context)
                                  .textTheme
                                  .titleLarge
                                  ?.copyWith(
                                    fontWeight: FontWeight.bold,
                                  ),
                            ),
                            if (state.upcomingTasks.length > 5)
                              TextButton(
                                onPressed: () => context.go(AppRoutes.planner),
                                child: const Text('View All â†’'),
                              ),
                          ],
                        ),
                      ),
                    ),
                    SliverToBoxAdapter(
                      child: Consumer(
                        builder: (context, ref, child) {
                          final subjectsAsync = ref.watch(subjectsProvider);
                          final subjects = subjectsAsync.valueOrNull ?? [];

                          final displayTasks =
                              state.upcomingTasks.take(5).toList();

                          return Column(
                            children: displayTasks.map((task) {
                              final subject = subjects.firstWhereOrNull(
                                  (s) => s.id == task.subjectId);
                              return Padding(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 16.0, vertical: 4.0),
                                child: TaskCard(
                                  task: task,
                                  subject: subject,
                                  onEdit: () {
                                    showTaskFormSheet(context, taskId: task.id);
                                  },
                                ),
                              );
                            }).toList(),
                          );
                        },
                      ),
                    ),
                  ],

                  // Marked Classes
                  if (markedLectures.isNotEmpty) ...[
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 24, 16, 8),
                        child: Text(
                          'Marked Classes',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: Theme.of(context)
                                .colorScheme
                                .onSurface
                                .withValues(alpha: 0.5),
                          ),
                        ),
                      ),
                    ),
                    SliverToBoxAdapter(
                      child: Column(
                        children: markedLectures.mapIndexed((index, lecture) {
                          return TimelineConnector(
                            isLast: index == markedLectures.length - 1,
                            isPast: true,
                            child: LectureCard(
                              key: ValueKey('marked_${lecture.schedule.id}'),
                              model: lecture,
                              onMarkAttendance: (status) {
                                return _markWithUndo(
                                    lecture.schedule.id,
                                    lecture.subject.id,
                                    status,
                                    lecture.subject.name);
                              },
                            ),
                          );
                        }).toList(),
                      ).animate().fade(delay: 500.ms).slideY(begin: 0.1),
                    ),
                  ],
                  const SliverToBoxAdapter(child: SizedBox(height: 16)),
                  const SliverToBoxAdapter(
                    child: BannerAdWidget(),
                  ),
                  const SliverToBoxAdapter(child: SizedBox(height: 32)),
                ],
              ),
            ),
          );
        },
        loading: () => _buildSkeleton(context),
        error: (err, stack) =>
            Scaffold(body: Center(child: Text('Error: $err'))),
      ),
    );
  }

  void _showAttendanceBottomSheet(
      BuildContext context, WidgetRef ref, LectureCardModel lecture) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useRootNavigator: true,
      backgroundColor: Colors.transparent,
      builder: (context) {
        return Container(
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          ),
          padding: const EdgeInsets.fromLTRB(24, 12, 24, 32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 32,
                height: 4,
                decoration: BoxDecoration(
                  color: Theme.of(context)
                      .colorScheme
                      .onSurfaceVariant
                      .withValues(alpha: 0.4),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 24),
              Text(
                'Mark Attendance',
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
              ),
              const SizedBox(height: 8),
              Text(
                lecture.subject.name,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
              ),
              const SizedBox(height: 32),
              Wrap(
                spacing: 16,
                runSpacing: 16,
                alignment: WrapAlignment.center,
                children: AttendanceStatus.values
                    .where((s) => s != AttendanceStatus.pending)
                    .map((status) {
                  return _buildQuickMarkButton(
                    context,
                    status.displayName,
                    status.icon,
                    status.color,
                    () {
                      _markWithUndo(lecture.schedule.id, lecture.subject.id,
                          status, lecture.subject.name);
                      Navigator.pop(context);
                    },
                  );
                }).toList(),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildQuickMarkButton(BuildContext context, String label,
      IconData icon, Color color, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        width: 100,
        padding: const EdgeInsets.symmetric(vertical: 16),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: color.withValues(alpha: 0.3)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: color, size: 32),
            const SizedBox(height: 8),
            Text(
              label,
              style: Theme.of(context).textTheme.labelLarge?.copyWith(
                    color: color,
                    fontWeight: FontWeight.bold,
                  ),
            ),
          ],
        ),
      ),
    );
  }

  void _showMarkFullDayBottomSheet(
      BuildContext context, WidgetRef ref, DateTime date) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useRootNavigator: true,
      backgroundColor: Colors.transparent,
      builder: (context) {
        return Container(
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          ),
          padding: const EdgeInsets.fromLTRB(24, 12, 24, 32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 32,
                height: 4,
                decoration: BoxDecoration(
                  color: Theme.of(context)
                      .colorScheme
                      .onSurfaceVariant
                      .withValues(alpha: 0.4),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 24),
              Text(
                'Mark Entire Day',
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
              ),
              const SizedBox(height: 8),
              Text(
                DateFormat('EEEE, MMMM d, yyyy').format(date),
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
              ),
              const SizedBox(height: 32),
              Wrap(
                spacing: 16,
                runSpacing: 16,
                alignment: WrapAlignment.center,
                children: [
                  _buildQuickMarkButton(
                    context,
                    'GT',
                    Icons.stars_rounded,
                    Colors.purple,
                    () async {
                      final semester = ref.read(semesterStateProvider);
                      if (semester != null) {
                        await ref
                            .read(attendanceRepositoryProvider)
                            .markFullDayStatus(
                                date, semester.id, AttendanceStatus.gt);
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).hideCurrentSnackBar();
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Marked entire day as GT'),
                              behavior: SnackBarBehavior.floating,
                            ),
                          );
                        }
                      }
                      if (context.mounted) Navigator.pop(context);
                    },
                  ),
                  _buildQuickMarkButton(
                    context,
                    'MEDICAL',
                    Icons.local_hospital_rounded,
                    Colors.orange,
                    () async {
                      final semester = ref.read(semesterStateProvider);
                      if (semester != null) {
                        await ref
                            .read(attendanceRepositoryProvider)
                            .markFullDayStatus(
                                date, semester.id, AttendanceStatus.medical);
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).hideCurrentSnackBar();
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Marked entire day as Medical'),
                              behavior: SnackBarBehavior.floating,
                            ),
                          );
                        }
                      }
                      if (context.mounted) Navigator.pop(context);
                    },
                  ),
                  _buildQuickMarkButton(
                    context,
                    'HOLIDAY',
                    Icons.beach_access_rounded,
                    Theme.of(context).colorScheme.primary,
                    () async {
                      final semester = ref.read(semesterStateProvider);
                      if (semester != null) {
                        await ref
                            .read(attendanceRepositoryProvider)
                            .markFullDayStatus(
                                date, semester.id, AttendanceStatus.holiday);
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).hideCurrentSnackBar();
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Marked entire day as Holiday'),
                              behavior: SnackBarBehavior.floating,
                            ),
                          );
                        }
                      }
                      if (context.mounted) Navigator.pop(context);
                    },
                  ),
                  _buildQuickMarkButton(
                    context,
                    'EXAM',
                    Icons.assignment_rounded,
                    Colors.amber.shade800,
                    () async {
                      final semester = ref.read(semesterStateProvider);
                      if (semester != null) {
                        final selectedExam = await MarkExamDialog.show(
                          context,
                          date: date,
                        );
                        if (selectedExam != null && context.mounted) {
                          await ref
                              .read(attendanceRepositoryProvider)
                              .markFullDayStatus(
                                date,
                                semester.id,
                                AttendanceStatus.exam,
                                examType: selectedExam,
                              );
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).hideCurrentSnackBar();
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  'Marked entire day as Exam (${selectedExam.displayName})',
                                ),
                                behavior: SnackBarBehavior.floating,
                              ),
                            );
                          }
                        }
                      }
                      if (context.mounted) Navigator.pop(context);
                    },
                  ),
                  _buildQuickMarkButton(
                    context,
                    'CLEAR ALL',
                    Icons.clear_all_rounded,
                    Colors.redAccent,
                    () async {
                      if (context.mounted) Navigator.pop(context);
                      final confirm = await showDialog<bool>(
                        context: context,
                        builder: (context) => AlertDialog(
                          backgroundColor: Theme.of(context)
                              .colorScheme
                              .surfaceContainerHigh,
                          title: Text('Clear Today\'s Attendance?',
                              style: TextStyle(
                                  color:
                                      Theme.of(context).colorScheme.onSurface)),
                          content: Text(
                            'This will erase all attendance entries marked for this day.',
                            style: TextStyle(
                                color: Theme.of(context)
                                    .colorScheme
                                    .onSurface
                                    .withValues(alpha: 0.7)),
                          ),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.pop(context, false),
                              child: Text('Cancel',
                                  style: TextStyle(
                                      color: Theme.of(context)
                                          .colorScheme
                                          .onSurfaceVariant)),
                            ),
                            TextButton(
                              onPressed: () => Navigator.pop(context, true),
                              child: Text('Clear',
                                  style: TextStyle(
                                      color:
                                          Theme.of(context).colorScheme.error)),
                            ),
                          ],
                        ),
                      );
                      if (confirm == true) {
                        final semester = ref.read(semesterStateProvider);
                        if (semester != null) {
                          await ref
                              .read(attendanceRepositoryProvider)
                              .deleteAttendancesByDate(date, semester.id);
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).hideCurrentSnackBar();
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('Cleared today\'s attendance'),
                                behavior: SnackBarBehavior.floating,
                              ),
                            );
                          }
                        }
                      }
                    },
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildSkeleton(BuildContext context) {
    return CustomScrollView(
      slivers: [
        SliverAppBar.large(
          title: Shimmer.fromColors(
            baseColor: Theme.of(context).colorScheme.surfaceContainerHighest,
            highlightColor: Theme.of(context).colorScheme.surface,
            child: Container(
              height: 32,
              width: 150,
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(8),
              ),
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.all(16.0),
            child: Shimmer.fromColors(
              baseColor: Theme.of(context).colorScheme.surfaceContainerHighest,
              highlightColor: Theme.of(context).colorScheme.surface,
              child: Column(
                children: [
                  Container(
                    height: 160,
                    decoration: BoxDecoration(
                      color:
                          Theme.of(context).colorScheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(20),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: Container(
                          height: 80,
                          decoration: BoxDecoration(
                            color: Theme.of(context)
                                .colorScheme
                                .surfaceContainerHighest,
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Container(
                          height: 80,
                          decoration: BoxDecoration(
                            color: Theme.of(context)
                                .colorScheme
                                .surfaceContainerHighest,
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Container(
                          height: 80,
                          decoration: BoxDecoration(
                            color: Theme.of(context)
                                .colorScheme
                                .surfaceContainerHighest,
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),
                  Container(
                    height: 120,
                    decoration: BoxDecoration(
                      color:
                          Theme.of(context).colorScheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(20),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Container(
                    height: 80,
                    decoration: BoxDecoration(
                      color:
                          Theme.of(context).colorScheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

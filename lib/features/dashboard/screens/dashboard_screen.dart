import '../../../core/widgets/app_dialog.dart';
import '../widgets/dashboard_prompts.dart';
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
import '../../backup/providers/backup_provider.dart';
import '../../backup/utils/backup_reminder.dart';
import '../../backup/widgets/backup_reminder_banner.dart';
import '../../college/utils/sati_email_parser.dart';
import '../../settings/utils/semester_auto_advance.dart';
import '../../settings/widgets/semester_auto_advance_dialog.dart';
import '../../../engines/attendance_engine.dart';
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
  Future<void> _markWithUndo(
    int scheduleId,
    int subjectId,
    AttendanceStatus status,
    String name,
  ) async {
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
      messenger.showSnackBar(
        SnackBar(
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
                  messenger.showSnackBar(
                    const SnackBar(
                      content: Text(
                        'Attendance has changed since then. Latest mark kept.',
                      ),
                    ),
                  );
                }
              } catch (_) {
                if (mounted) {
                  messenger.showSnackBar(
                    const SnackBar(
                      content: Text('Could not undo. Please check this class.'),
                    ),
                  );
                }
              }
            },
          ),
        ),
      );
    } catch (_) {
      if (mounted) {
        messenger.showSnackBar(
          const SnackBar(
            content: Text('Could not save attendance. Please try again.'),
          ),
        );
      }
    }
  }

  final GlobalKey _headerKey = GlobalKey();
  final GlobalKey _heroHealthKey = GlobalKey();
  final GlobalKey _quickStatsKey = GlobalKey();
  final GlobalKey _scheduleKey = GlobalKey();
  bool _hasShownProfilePopup = false;
  bool _hasCheckedAdvance = false;
  bool _backupBannerDismissed = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _recordFirstSeenIfNeeded();
      final hasShown = ref.read(dashboardTutorialNotifierProvider);
      if (!hasShown) {
        startTutorial([_headerKey, _heroHealthKey, _scheduleKey], () {
          ref.read(dashboardTutorialNotifierProvider.notifier).markShown();
        });
      }
      _checkAppUpdate();
      _checkSemesterAutoAdvance();
    });
  }

  Future<void> _recordFirstSeenIfNeeded() async {
    try {
      final prefs = PreferencesService.instance;
      if (!prefs.containsKey(PreferencesService.keyFirstSeenAt)) {
        await prefs.setString(
          PreferencesService.keyFirstSeenAt,
          DateTime.now().toIso8601String(),
        );
      }
    } catch (_) {}
  }

  void _checkSemesterAutoAdvance() {
    if (_hasCheckedAdvance) return;
    _hasCheckedAdvance = true;
    try {
      final semester = ref.read(semesterStateProvider);
      if (semester == null) return;
      final currentNum = SemesterAutoAdvance.parseSemesterNumber(semester.name);
      final email = ref.read(authStateProvider).valueOrNull?.email;
      final batchYear = SatiEmailParser.parse(email).batchYear;
      final expected = SemesterAutoAdvance.computeExpectedSemester(
        batchYear: batchYear,
        currentSemesterNumber: currentNum,
        semesterStartDate: semester.startDate,
      );
      final prefs = PreferencesService.instance;
      final snoozeStr = prefs.getStringNullable(
        PreferencesService.keySemesterAdvanceSnoozeUntil,
      );
      final snoozeUntil = snoozeStr != null
          ? DateTime.tryParse(snoozeStr)
          : null;
      if (!SemesterAutoAdvance.shouldPrompt(
        currentSemester: currentNum,
        expectedSemester: expected,
        snoozeUntil: snoozeUntil,
      )) {
        return;
      }
      DashboardPrompts.enqueue(context, DashboardPrompt.profile, () async {
        if (!mounted || expected == null) return;
        final shouldSwitch = await showSemesterAutoAdvanceDialog(
          context,
          targetSemester: expected,
        );
        if (!mounted) return;
        if (shouldSwitch) {
          await ref
              .read(semesterStateProvider.notifier)
              .createNextSemester(
                name: SatiEmailParser.semesterLabel(expected),
                startDate: DateTime.now(),
              );
          await prefs.remove(PreferencesService.keySemesterAdvanceSnoozeUntil);
        } else {
          await prefs.setString(
            PreferencesService.keySemesterAdvanceSnoozeUntil,
            SemesterAutoAdvance.nextSnoozeUntil().toIso8601String(),
          );
        }
      });
    } catch (_) {}
  }

  bool _isBackupReminderVisible() {
    if (_backupBannerDismissed) return false;
    try {
      final prefs = PreferencesService.instance;
      final lastBackup = ref.read(settingsProvider).lastBackupDate;
      final firstSeenStr = prefs.getStringNullable(
        PreferencesService.keyFirstSeenAt,
      );
      final snoozeStr = prefs.getStringNullable(
        PreferencesService.keyBackupReminderSnoozeUntil,
      );
      return BackupReminderPolicy.isDue(
        lastBackupDate: lastBackup,
        firstSeenAt: firstSeenStr != null
            ? DateTime.tryParse(firstSeenStr)
            : null,
        snoozeUntil: snoozeStr != null ? DateTime.tryParse(snoozeStr) : null,
      );
    } catch (_) {
      return false;
    }
  }

  Future<void> _checkAppUpdate() async {
    try {
      final firebaseApp = await ref.read(firebaseInitProvider.future);
      if (!mounted || firebaseApp == null) return;

      final packageInfo = await PackageInfo.fromPlatform();
      if (!mounted) return;
      final currentVersion = packageInfo.version;

      final prefs = PreferencesService.instance;
      final lastSeenVersion = prefs.getStringNullable(
        PreferencesService.keyLastSeenAppVersion,
      );

      final remoteConfig = FirebaseRemoteConfig.instance;
      final updateService = UpdateService(remoteConfig);
      await updateService.initialize();
      if (!mounted) return;
      final updateInfo = await updateService.checkForUpdate();

      if (!mounted) return;
      if (lastSeenVersion != null && lastSeenVersion != currentVersion) {
        final releaseNotes = remoteConfig.getString('update_release_notes');
        DashboardPrompts.enqueue(context, DashboardPrompt.whatsNew, () async {
          if (!mounted) return;
          await showDialog<void>(
            context: context,
            builder: (_) => WhatsNewDialog(
              releaseNotes: releaseNotes,
              version: currentVersion,
            ),
          );
          if (mounted) {
            await prefs.setString(
              PreferencesService.keyLastSeenAppVersion,
              currentVersion,
            );
          }
        });
      } else if (lastSeenVersion == null) {
        await prefs.setString(
          PreferencesService.keyLastSeenAppVersion,
          currentVersion,
        );
      }
      if (!mounted) return;

      if (updateInfo.isUpdateAvailable) {
        DashboardPrompts.enqueue(
          context,
          updateInfo.isMandatory
              ? DashboardPrompt.mandatoryUpdate
              : DashboardPrompt.update,
          () async {
            if (!mounted) return;
            await showDialog<void>(
              context: context,
              barrierDismissible: !updateInfo.isMandatory,
              builder: (_) => UpdateDialog(
                updateInfo: updateInfo,
                updateService: updateService,
                createAutoBackup: () => ref
                    .read(backupControllerProvider.notifier)
                    .createAutoBackup(),
              ),
            );
          },
        );
      }
    } catch (e) {
      debugPrint('Error checking for updates: $e');
    }
  }

  void _showCompleteProfileDialog() {
    if (_hasShownProfilePopup) return;
    DashboardPrompts.enqueue(context, DashboardPrompt.profile, () async {
      if (!mounted || _hasShownProfilePopup) return;
      final current = ref.read(activeProfileStreamProvider).valueOrNull;
      if (current == null ||
          !ref.read(settingsProvider).isOnboardingComplete ||
          ((current.branch?.trim().isNotEmpty ?? false) &&
              (current.currentSemester?.trim().isNotEmpty ?? false))) {
        return;
      }
      _hasShownProfilePopup = true;
      final edit = await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (context) {
          final t = Theme.of(context);
          final c = t.colorScheme;
          return AlertDialog(
            scrollable: true,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(24),
            ),
            titlePadding: const EdgeInsets.fromLTRB(22, 22, 22, 10),
            contentPadding: const EdgeInsets.fromLTRB(22, 4, 22, 16),
            actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            title: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: c.primaryContainer,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(
                    Icons.person_outline_rounded,
                    color: c.onPrimaryContainer,
                    size: 24,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Complete your profile',
                    style: t.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
            content: Text(
              'Add your branch and active semester so Attendify can keep your timetable and stats accurate.',
              style: t.textTheme.bodyMedium?.copyWith(
                color: c.onSurfaceVariant,
                height: 1.45,
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Later'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Go to profile'),
              ),
            ],
          );
        },
      );
      if (edit == true && mounted) await context.push(AppRoutes.profile);
    });
  }

  Future<void> _onRefresh(WidgetRef ref) async {
    Haptics.selection();
    ref.invalidate(subjectsProvider);
    try {
      ref.invalidate(dashboardNotifierProvider);
      await ref.read(dashboardNotifierProvider.future);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not refresh dashboard. Try again.'),
          ),
        );
      }
    }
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
    final profile = ref.watch(activeProfileStreamProvider).valueOrNull;
    final name = profile?.name.trim() ?? '';
    final userName = name.isEmpty || name == 'Default Profile'
        ? user?.displayName
        : name;
    final semester = ref.watch(semesterStateProvider);

    return Scaffold(
      body: stateStream.when(
        skipLoadingOnReload: false,
        data: (state) {
          if (state.isLoading) {
            return _buildSkeleton(context);
          }

          if (state.errorMessage != null) {
            return Center(child: Text('Error: ${state.errorMessage}'));
          }

          final pendingLectures = state.pendingLectures;
          final markedLectures = state.markedLectures;

          final total = pendingLectures.length + markedLectures.length;
          final outside =
              semester != null &&
              !AttendanceEngine.isWithinSemester(DateTime.now(), semester);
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
                          'Check your SATI Zone badge, cloud sync status, and scheduled reminders here.',
                      child: DashboardHeader(
                        userName: userName ?? '',
                        photoUrl: user?.photoURL,
                      ),
                    ),
                  ),
                  if (_isBackupReminderVisible())
                    SliverToBoxAdapter(
                      child: BackupReminderBanner(
                        onExport: () => context.push(AppRoutes.settings),
                        onDismiss: () async {
                          setState(() => _backupBannerDismissed = true);
                          try {
                            await PreferencesService.instance.setString(
                              PreferencesService.keyBackupReminderSnoozeUntil,
                              BackupReminderPolicy.nextSnoozeUntil()
                                  .toIso8601String(),
                            );
                          } catch (_) {}
                        },
                      ),
                    ),
                  // Hero Attendance Health Card
                  SliverToBoxAdapter(
                    child: Showcase(
                      key: _heroHealthKey,
                      description:
                          'Track overall attendance (including your Medical/GT rules) and safe bunks.',
                      child: HeroHealthCard(
                        state: state,
                        goal: ref.watch(
                          settingsProvider.select(
                            (s) => s.defaultGoalPercentage,
                          ),
                        ),
                        onDetails: () => context.push(AppRoutes.analytics),
                      ),
                    ),
                  ),

                  SliverToBoxAdapter(
                    child: Showcase(
                      key: _scheduleKey,
                      description: 'Mark each class or edit the full day.',
                      child: TodayHeading(
                        marked: markedLectures.length,
                        total: total,
                        edit: () => _showMarkFullDayBottomSheet(
                          context,
                          ref,
                          DateTime.now(),
                        ),
                      ),
                    ),
                  ),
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
                          item.subject.name,
                        ),
                      ),
                    ),
                  if (pendingLectures.isEmpty)
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                        child: Material(
                          color: Theme.of(context).cardTheme.color,
                          borderRadius: BorderRadius.circular(20),
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              children: [
                                Icon(
                                  total > 0
                                      ? Icons.check_circle_outline_rounded
                                      : Icons.event_available_outlined,
                                  color: Theme.of(context).colorScheme.primary,
                                  size: 30,
                                ),
                                const SizedBox(height: 10),
                                Text(
                                  total > 0
                                      ? 'All classes marked'
                                      : semester == null
                                      ? 'Set up your semester'
                                      : outside
                                      ? 'Today is outside your semester'
                                      : 'No classes scheduled today',
                                  style: Theme.of(
                                    context,
                                  ).textTheme.titleMedium,
                                  textAlign: TextAlign.center,
                                ),
                                TextButton(
                                  onPressed: () {
                                    if (total > 0) {
                                      context.go(AppRoutes.planner);
                                    } else if (outside || semester == null) {
                                      context.push(AppRoutes.settings);
                                    } else {
                                      context.go(AppRoutes.schedule);
                                    }
                                  },
                                  child: Text(
                                    total > 0
                                        ? 'Open planner'
                                        : outside || semester == null
                                        ? 'Open settings'
                                        : 'View timetable',
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  SliverToBoxAdapter(
                    child: Showcase(
                      key: _quickStatsKey,
                      description:
                          'Compare attended classes across current periods.',
                      child: QuickStatsRow(
                        quickStats: state.quickStats,
                        goal: ref.watch(
                          settingsProvider.select(
                            (s) => s.defaultGoalPercentage,
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (state.patternInsight != null)
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
                        child: Text(
                          state.patternInsight!,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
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
                            Expanded(
                              child: Text(
                                'Upcoming deadlines',
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                            ),
                            TextButton(
                              onPressed: () => context.go(AppRoutes.planner),
                              child: const Text('View all'),
                            ),
                          ],
                        ),
                      ),
                    ),
                    SliverToBoxAdapter(
                      child: Column(
                        children: state.upcomingTasks.map((task) {
                          final subject = state.subjectsById[task.subjectId];
                          return Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16.0,
                              vertical: 4.0,
                            ),
                            child: TaskCard(
                              task: task,
                              subject: subject,
                              onEdit: () {
                                showTaskFormSheet(context, taskId: task.id);
                              },
                            ),
                          );
                        }).toList(),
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
                            color: Theme.of(
                              context,
                            ).colorScheme.onSurface.withValues(alpha: 0.5),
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
                                  lecture.subject.name,
                                );
                              },
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                  ],
                  const SliverToBoxAdapter(child: SizedBox(height: 16)),
                  const SliverToBoxAdapter(child: BannerAdWidget()),
                  const SliverToBoxAdapter(child: SizedBox(height: 32)),
                ],
              ),
            ),
          );
        },
        loading: () => _buildSkeleton(context),
        error: (err, stack) => Center(
          child: FilledButton.icon(
            onPressed: () => ref.invalidate(dashboardNotifierProvider),
            icon: const Icon(Icons.refresh),
            label: const Text('Dashboard unavailable · Retry'),
          ),
        ),
      ),
    );
  }

  Future<AttendanceStatus?> _pickStatus(
    BuildContext context, {
    required String title,
    required String subtitle,
    required Iterable<AttendanceStatus> options,
    bool fullDay = false,
  }) {
    final theme = Theme.of(context);
    return showModalBottomSheet<AttendanceStatus>(
      context: context,
      isScrollControlled: true,
      useRootNavigator: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (sheet) => SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(title, style: theme.textTheme.titleLarge),
              const SizedBox(height: 6),
              Text(
                subtitle,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 16),
              for (final status in options)
                ListTile(
                  leading: Icon(status.icon, color: status.color),
                  title: Text(status.displayName),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  onTap: () => Navigator.pop(sheet, status),
                ),
              if (fullDay) ...[
                const Divider(),
                ListTile(
                  leading: const Icon(Icons.delete_outline_rounded),
                  textColor: theme.colorScheme.error,
                  iconColor: theme.colorScheme.error,
                  title: const Text('Clear all marks'),
                  onTap: () => Navigator.pop(sheet, AttendanceStatus.pending),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showAttendanceBottomSheet(
    BuildContext context,
    WidgetRef ref,
    LectureCardModel lecture,
  ) async {
    final semester = ref.read(semesterStateProvider)?.id;
    final date = DateTime.now();
    final status = await _pickStatus(
      context,
      title: 'Mark attendance',
      subtitle: lecture.subject.name,
      options: AttendanceStatus.values.where(
        (s) => s != AttendanceStatus.pending,
      ),
    );
    if (!mounted ||
        status == null ||
        semester != ref.read(semesterStateProvider)?.id ||
        !DateUtils.isSameDay(date, DateTime.now())) {
      return;
    }
    await _markWithUndo(
      lecture.schedule.id,
      lecture.subject.id,
      status,
      lecture.subject.name,
    );
  }

  bool _changingDay = false;
  Future<void> _showMarkFullDayBottomSheet(
    BuildContext context,
    WidgetRef ref,
    DateTime date,
  ) async {
    final semester = ref.read(semesterStateProvider);
    if (semester == null || _changingDay) return;
    _changingDay = true;
    try {
      final label = DateFormat('EEEE, d MMM yyyy').format(date);
      final status = await _pickStatus(
        context,
        title: 'Mark entire day',
        subtitle:
            '$label\nApplies to all scheduled classes, including existing marks.',
        fullDay: true,
        options: const [
          AttendanceStatus.gt,
          AttendanceStatus.medical,
          AttendanceStatus.holiday,
          AttendanceStatus.exam,
        ],
      );
      if (!context.mounted || status == null) return;
      final clear = status == AttendanceStatus.pending;
      if (clear) {
        final confirm = await showDialog<bool>(
          context: context,
          builder: (dialog) => AlertDialog(
            title: appDialogTitle(
              dialog,
              icon: Icons.cleaning_services_outlined,
              title: 'Clear all marks?',
              destructive: true,
            ),
            content: Text(
              'This removes all attendance records for $label. This cannot be undone.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialog, false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: Theme.of(dialog).colorScheme.error,
                  foregroundColor: Theme.of(dialog).colorScheme.onError,
                ),
                onPressed: () => Navigator.pop(dialog, true),
                child: const Text('Clear all'),
              ),
            ],
          ),
        );
        if (!context.mounted || confirm != true) return;
      }
      final exam = status == AttendanceStatus.exam
          ? await MarkExamDialog.show(context, date: date)
          : null;
      if (!context.mounted ||
          (status == AttendanceStatus.exam && exam == null) ||
          semester.id != ref.read(semesterStateProvider)?.id) {
        return;
      }
      final repo = ref.read(attendanceRepositoryProvider);
      final change = clear
          ? null
          : await repo.markFullDayStatus(
              date,
              semester.id,
              status,
              examType: exam,
            );
      if (clear) {
        await repo.deleteAttendancesByDate(date, semester.id);
      }
      if (!context.mounted) return;
      final result = clear
          ? 'Cleared attendance for $label'
          : 'Marked $label as ${exam?.displayName ?? status.displayName}';
      final messenger = ScaffoldMessenger.of(context);
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(result),
            duration: const Duration(seconds: 6),
            action: change == null
                ? null
                : SnackBarAction(
                    label: 'Undo',
                    onPressed: () async {
                      if (ref.read(semesterStateProvider)?.id != semester.id) {
                        return;
                      }
                      final ok = await repo.undoFullDay(change);
                      if (!ok && context.mounted) {
                        messenger.showSnackBar(
                          const SnackBar(
                            content: Text(
                              'Attendance has changed since then. '
                              'Latest marks kept.',
                            ),
                          ),
                        );
                      }
                    },
                  ),
          ),
        );
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not update the day. Please try again.'),
          ),
        );
      }
    } finally {
      _changingDay = false;
    }
  }

  Widget _buildSkeleton(BuildContext context) => SafeArea(
    child: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        for (final h in [196.0, 186.0, 160.0])
          Container(
            height: h,
            margin: const EdgeInsets.only(bottom: 16),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surfaceContainer,
              borderRadius: BorderRadius.circular(24),
            ),
          ),
      ],
    ),
  );
}

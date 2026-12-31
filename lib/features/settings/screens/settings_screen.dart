import 'dart:async' show unawaited;
import 'package:local_auth/local_auth.dart';
import 'package:attendify/core/constants/app_colors.dart';
import 'package:attendify/core/theme/app_color_scheme.dart';
import 'package:attendify/core/models/app_settings.dart';
import 'package:attendify/services/notification_service.dart';
import 'package:flutter/material.dart';
import '../../../core/widgets/app_dialog.dart';
import '../../../core/widgets/scene_card.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import '../../../core/constants/app_durations.dart';
import '../../../core/constants/app_radius.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/enums/gt_mode.dart';
import '../../../navigation/app_routes.dart';
import '../providers/settings_provider.dart';
import '../../sync/services/firebase_sync_service.dart';
import '../../backup/screens/backup_restore_screen.dart';
import '../../backup/providers/backup_provider.dart';
import '../providers/semester_provider.dart';
import '../../../database/collections/semester_collection.dart';
import '../../../database/repositories/semester_repository.dart';
import '../../../services/preferences_service.dart';
import '../../college/providers/college_auth_provider.dart';
import '../../../database/collections/subject_collection.dart';
import '../../../services/widget_service.dart';
import '../../subjects/providers/subject_providers.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:firebase_remote_config/firebase_remote_config.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:showcaseview/showcaseview.dart';
import '../../../core/providers/firebase_provider.dart';
import '../../../core/widgets/update_dialog.dart';
import '../../../services/update_service.dart';
import '../../tutorials/providers/tutorial_provider.dart';

final supportLinkLauncherProvider = Provider<Future<bool> Function(Uri)>(
  (ref) =>
      (uri) => launchUrl(uri, mode: LaunchMode.externalApplication),
);

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  String _appVersion = '...';
  final GlobalKey _searchKey = GlobalKey();
  double? _goalDraft;
  bool _isSyncing = false;
  bool _isRestoring = false;
  bool _isCheckingUpdate = false;

  Future<void> _checkForUpdates() async {
    if (_isCheckingUpdate) return;
    setState(() => _isCheckingUpdate = true);
    try {
      final firebaseApp = await ref
          .read(firebaseInitProvider.future)
          .timeout(const Duration(seconds: 10));
      if (!mounted) return;
      if (firebaseApp == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            behavior: SnackBarBehavior.floating,
            content: Text('Updates are unavailable in offline mode.'),
          ),
        );
        return;
      }
      final updateService = UpdateService(FirebaseRemoteConfig.instance);
      await updateService.initialize().timeout(const Duration(seconds: 10));
      final info = await updateService.checkForUpdate().timeout(
        const Duration(seconds: 10),
      );
      if (!mounted) return;
      if (info.isUpdateAvailable) {
        await showDialog<void>(
          context: context,
          barrierDismissible: !info.isMandatory,
          builder: (_) => UpdateDialog(
            updateInfo: info,
            updateService: updateService,
            createAutoBackup: () =>
                ref.read(backupControllerProvider.notifier).createAutoBackup(),
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            content: Text("You're on the latest version ($_appVersion)."),
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            behavior: SnackBarBehavior.floating,
            content: Text(
              'Could not check for updates. Check your connection.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isCheckingUpdate = false);
    }
  }

  @override
  void initState() {
    super.initState();
    _loadVersion();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final hasShown = ref.read(settingsTutorialNotifierProvider);
      if (!hasShown) {
        startTutorial([_searchKey], () {
          ref.read(settingsTutorialNotifierProvider.notifier).markShown();
        });
      }
    });
  }

  /// Runs a settings write and surfaces failures instead of letting the
  /// discarded future fail silently (switch would appear to flip, then
  /// revert on next launch with no explanation).
  void _guarded(Future<void> Function() action) {
    unawaited(() async {
      try {
        await action();
      } catch (_) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Could not save that setting. Try again.'),
            ),
          );
        }
      }
    }());
  }

  Future<void> _loadVersion() async {
    final info = await PackageInfo.fromPlatform();
    if (mounted) {
      setState(
        () => _appVersion = 'v${info.version} (Build ${info.buildNumber})',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider);
    final notifier = ref.read(settingsProvider.notifier);
    final semester = ref.watch(semesterStateProvider);
    final semesterNotifier = ref.read(semesterStateProvider.notifier);
    final isCollegeUser = ref.watch(isCollegeUserProvider);

    final sections = <String, Widget>{
      'appearance theme light dark system amoled display app lock pin biometric privacy security':
          _buildAppearanceSection(context, settings, notifier),
      if (isCollegeUser) 'college zone': _buildCollegeSection(context),
      'academic profile semester name start end date manage switch add':
          _buildAcademicProfileSection(
            context,
            ref,
            semester,
            semesterNotifier,
          ),
      'attendance rules default goal percentage target medical ml gt duty leave subject inclusion overall':
          _buildAttendanceRulesSection(context, ref, settings, notifier),
      'notifications alerts lecture class daily missed reminders time':
          _buildNotificationsSection(context, settings, notifier),
      'storage backup restore data cloud sync export import':
          _buildStorageBackupSection(context, ref, settings, notifier),
      'about version buy me a coffee support lalit jindal feedback community developer tour replay help update privacy terms':
          _buildAboutSection(context),
    };
    final matches = sections.entries
        .where((e) => _query.split(RegExp(r'\s+')).every(e.key.contains))
        .toList();
    final t = Theme.of(context);
    final ended = SemesterState.isSemesterEnded(semester);
    return Scaffold(
      appBar: AppBar(title: const Text(AppStrings.settingsTitle)),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: ListView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 48),
            children: [
              Showcase(
                key: _searchKey,
                description:
                    'Search for a setting or tap your semester to manage semesters.',
                child: TextField(
                  controller: _search,
                  onChanged: (text) =>
                      setState(() => _query = text.trim().toLowerCase()),
                  decoration: InputDecoration(
                    hintText: 'Search settings',
                    prefixIcon: const Icon(Icons.search_rounded),
                    suffixIcon: _search.text.isEmpty
                        ? null
                        : IconButton(
                            tooltip: 'Clear search',
                            icon: const Icon(Icons.close),
                            onPressed: () {
                              _search.clear();
                              setState(() => _query = '');
                              FocusScope.of(context).unfocus();
                            },
                          ),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              if (_query.isEmpty) ...[
                Material(
                  clipBehavior: Clip.antiAlias,
                  borderRadius: BorderRadius.circular(24),
                  child: SceneCard(
                    scene: CardScene.orbit,
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          AppColors.heroGradientStart,
                          AppColors.heroGradientEnd,
                        ],
                      ),
                    ),
                    child: InkWell(
                      onTap: () => _showSemesterManagementDialog(context, ref),
                      child: Padding(
                        padding: const EdgeInsets.all(18),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    ended
                                        ? 'SEMESTER ENDED'
                                        : 'ACADEMIC PROFILE',
                                    style: const TextStyle(
                                      color: AppColors.heroText,
                                      fontSize: 11,
                                      letterSpacing: 1.4,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  const SizedBox(height: 5),
                                  Text(
                                    semester?.name ?? 'Set up semester',
                                    style: t.textTheme.headlineSmall?.copyWith(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  const SizedBox(height: 10),
                                  Text(
                                    'Goal ${NumberFormat("0.##").format(settings.defaultGoalPercentage)}%   ·   Alerts ${settings.notificationsEnabled ? "on" : "off"}',
                                    style: const TextStyle(
                                      color: AppColors.heroTextSoft,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  if (ended)
                                    const Text(
                                      'Tap to switch or add a semester',
                                      style: TextStyle(color: Colors.white),
                                    ),
                                ],
                              ),
                            ),
                            const Icon(
                              Icons.swap_horiz_rounded,
                              color: Colors.white,
                              size: 30,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 22),
              ],
              if (matches.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(20),
                  child: Text(
                    'No matching settings. Try “theme”, “goal” or “backup”.',
                  ),
                ),
              for (final section in matches) ...[
                KeyedSubtree(key: ValueKey(section.key), child: section.value),
                const SizedBox(height: 22),
              ],
            ],
          ),
        ),
      ),
    );
  }

  final _search = TextEditingController();
  String _query = '';
  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Widget _themeTile(
    BuildContext context,
    ThemeMode mode,
    bool active,
    VoidCallback select,
  ) {
    final c = Theme.of(context).colorScheme;
    final label = switch (mode) {
      ThemeMode.light => 'Light',
      ThemeMode.system => 'System',
      ThemeMode.dark => 'Dark',
    };
    return Semantics(
      selected: active,
      button: true,
      child: InkWell(
        onTap: select,
        borderRadius: BorderRadius.circular(18),
        child: AnimatedContainer(
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : AppDurations.normal,
          padding: const EdgeInsets.all(7),
          decoration: BoxDecoration(
            color: active ? c.primary.withValues(alpha: .10) : c.surface,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: active ? c.primary : c.outlineVariant,
              width: 1.5,
            ),
          ),
          child: Column(
            children: [
              Container(
                height: 58,
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Row(
                  children: [
                    for (final dark
                        in mode == ThemeMode.system
                            ? [false, true]
                            : [mode == ThemeMode.dark])
                      Expanded(
                        child: ColoredBox(
                          color: dark
                              ? AppColors.panelDark
                              : AppColors.panelLight,
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                dark
                                    ? Icons.dark_mode_rounded
                                    : Icons.wb_sunny_rounded,
                                size: 20,
                                color: dark
                                    ? AppColors.accentPeriwinkle
                                    : AppColors.accentDeepBlue,
                              ),
                              const SizedBox(height: 7),
                              Container(
                                height: 4,
                                width: 26,
                                color: dark ? Colors.white38 : Colors.black26,
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 7),
              Text(
                label,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.labelLarge?.copyWith(
                  color: active ? c.primary : c.onSurface,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSectionHeader(BuildContext context, String title) {
    return Padding(
      padding: const EdgeInsets.only(left: 8, bottom: 12),
      child: Text(
        title.toUpperCase(),
        style: TextStyle(
          color: Theme.of(context).colorScheme.primary,
          fontWeight: FontWeight.bold,
          letterSpacing: 1.2,
          fontSize: 12,
        ),
      ),
    );
  }

  Widget _buildSettingCard({required List<Widget> children}) {
    return Material(
      color: Theme.of(context).colorScheme.surfaceContainerLow,
      borderRadius: BorderRadius.circular(24),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: ListTileTheme(
          data: ListTileTheme.of(context).copyWith(
            titleTextStyle: Theme.of(
              context,
            ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
            subtitleTextStyle: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
          child: Column(children: children),
        ),
      ),
    );
  }

  Widget _buildIcon(IconData icon, Color color) {
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.2),
        borderRadius: BorderRadius.circular(AppRadius.sm),
      ),
      child: Icon(icon, color: color, size: 20),
    );
  }

  Widget _buildAppearanceSection(
    BuildContext context,
    AppSettings settings,
    Settings notifier,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildSectionHeader(context, 'Appearance'),
        _buildSettingCard(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 16, 12, 14),
              child: Row(
                children: [
                  for (final mode in [
                    ThemeMode.light,
                    ThemeMode.system,
                    ThemeMode.dark,
                  ])
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 3),
                        child: _themeTile(
                          context,
                          mode,
                          settings.themeMode == mode,
                          () => _guarded(() => notifier.updateThemeMode(mode)),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            Divider(
              color: Theme.of(context).colorScheme.outlineVariant,
              height: 1,
            ),
            ListTile(
              leading: _buildIcon(
                Icons.dark_mode_rounded,
                AppColors.accentBlue,
              ),
              title: const Text('AMOLED Dark Mode'),
              subtitle: const Text('Use true black backgrounds'),
              trailing: Switch(
                value: settings.isAmoled,
                activeTrackColor: Theme.of(context).colorScheme.primary,
                activeThumbColor: Theme.of(context).colorScheme.onPrimary,
                inactiveTrackColor: Theme.of(
                  context,
                ).colorScheme.onSurface.withValues(alpha: 0.1),
                inactiveThumbColor: Theme.of(
                  context,
                ).colorScheme.onSurface.withValues(alpha: 0.4),
                trackOutlineColor: WidgetStateProperty.all(Colors.transparent),
                onChanged: settings.themeMode != ThemeMode.light
                    ? (val) => _guarded(() => notifier.updateIsAmoled(val))
                    : null,
              ),
            ),
            Divider(
              color: Theme.of(context).colorScheme.outlineVariant,
              height: 1,
            ),
            ListTile(
              leading: _buildIcon(
                Icons.lock_rounded,
                Theme.of(context).colorScheme.primary,
              ),
              title: const Text('App Lock'),
              subtitle: const Text('Require biometric or device PIN on launch'),
              trailing: Switch(
                value: settings.isAppLockEnabled,
                activeTrackColor: Theme.of(context).colorScheme.primary,
                activeThumbColor: Theme.of(context).colorScheme.onPrimary,
                inactiveTrackColor: Theme.of(
                  context,
                ).colorScheme.onSurface.withValues(alpha: 0.1),
                inactiveThumbColor: Theme.of(
                  context,
                ).colorScheme.onSurface.withValues(alpha: 0.4),
                trackOutlineColor: WidgetStateProperty.all(Colors.transparent),
                onChanged: (val) async {
                  if (val) {
                    try {
                      final ok = await LocalAuthentication().authenticate(
                        localizedReason:
                            'Verify your screen lock before enabling App Lock',
                        persistAcrossBackgrounding: true,
                        biometricOnly: false,
                      );
                      if (!ok || !context.mounted) return;
                    } catch (_) {
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text(
                              'Set up device authentication before enabling App Lock.',
                            ),
                          ),
                        );
                      }
                      return;
                    }
                  }
                  await notifier.updateIsAppLockEnabled(val);
                },
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildCollegeSection(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildSectionHeader(context, 'College Zone'),
        _buildSettingCard(
          children: [
            ListTile(
              leading: _buildIcon(
                Icons.school_rounded,
                Theme.of(context).colorScheme.primary,
              ),
              title: const Text('Change Semester & Branch'),
              subtitle: const Text('Update your SATI Engineering details'),
              trailing: Icon(
                Icons.chevron_right_rounded,
                color: Theme.of(
                  context,
                ).colorScheme.onSurface.withValues(alpha: 0.3),
              ),
              onTap: () {
                context.push(AppRoutes.collegeZone);
              },
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildAcademicProfileSection(
    BuildContext context,
    WidgetRef ref,
    Semester? semester,
    SemesterState semesterNotifier,
  ) {
    final dateFormat = DateFormat('MMM d, yyyy');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildSectionHeader(context, 'Academic Profile'),
        _buildSettingCard(
          children: [
            if (semester != null) ...[
              ListTile(
                leading: _buildIcon(
                  Icons.edit_note_rounded,
                  Theme.of(context).colorScheme.primary,
                ),
                title: const Text('Semester Name'),
                subtitle: Text(semester.name),
                trailing: Icon(
                  Icons.edit_rounded,
                  color: Theme.of(
                    context,
                  ).colorScheme.onSurface.withValues(alpha: 0.3),
                  size: 20,
                ),
                onTap: () {
                  _showEditSemesterNameDialog(
                    context,
                    semester.name,
                    semesterNotifier,
                  );
                },
              ),
              Divider(
                color: Theme.of(context).colorScheme.outlineVariant,
                height: 1,
              ),
              ListTile(
                leading: _buildIcon(
                  Icons.date_range_rounded,
                  AppColors.accentTeal,
                ),
                title: const Text('Semester Start Date'),
                subtitle: Text(dateFormat.format(semester.startDate)),
                trailing: Icon(
                  Icons.chevron_right_rounded,
                  color: Theme.of(
                    context,
                  ).colorScheme.onSurface.withValues(alpha: 0.3),
                ),
                onTap: () async {
                  final date = await showDatePicker(
                    context: context,
                    initialDate: semester.startDate,
                    firstDate: DateTime(1900),
                    lastDate: DateTime(2200, 12, 31),
                    builder: (context, child) => Theme(
                      data: Theme.of(context).copyWith(
                        colorScheme: Theme.of(context).colorScheme.copyWith(
                          primary: Theme.of(context).colorScheme.primary,
                          surface: Theme.of(
                            context,
                          ).colorScheme.surfaceContainerHigh,
                        ),
                      ),
                      child: child!,
                    ),
                  );
                  if (date != null) {
                    if (semester.endDate != null &&
                        date.isAfter(semester.endDate!)) {
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text(
                              'Start date must be before end date.',
                            ),
                          ),
                        );
                      }
                      return;
                    }
                    _guarded(
                      () => semesterNotifier.updateSemesterDates(
                        date,
                        semester.endDate,
                      ),
                    );
                  }
                },
              ),
              Divider(
                color: Theme.of(context).colorScheme.outlineVariant,
                height: 1,
              ),
              ListTile(
                leading: _buildIcon(
                  Icons.event_available_rounded,
                  AppColors.accentRed,
                ),
                title: const Text('Semester End Date'),
                subtitle: Text(
                  (semester.endDate != null)
                      ? dateFormat.format(semester.endDate!)
                      : 'Not set',
                ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (semester.endDate != null)
                      IconButton(
                        icon: const Icon(Icons.close_rounded, size: 18),
                        tooltip: 'Clear end date',
                        onPressed: () {
                          _guarded(
                            () => semesterNotifier.updateSemesterDates(
                              semester.startDate,
                              null,
                            ),
                          );
                        },
                      ),
                    Icon(
                      Icons.chevron_right_rounded,
                      color: Theme.of(
                        context,
                      ).colorScheme.onSurface.withValues(alpha: 0.3),
                    ),
                  ],
                ),
                onTap: () async {
                  final date = await showDatePicker(
                    context: context,
                    initialDate: semester.endDate ?? semester.startDate,
                    firstDate: DateTime(1900),
                    lastDate: DateTime(2200, 12, 31),
                    builder: (context, child) => Theme(
                      data: Theme.of(context).copyWith(
                        colorScheme: Theme.of(context).colorScheme.copyWith(
                          primary: Theme.of(context).colorScheme.primary,
                          surface: Theme.of(
                            context,
                          ).colorScheme.surfaceContainerHigh,
                        ),
                      ),
                      child: child!,
                    ),
                  );
                  if (date != null) {
                    if (date.isBefore(semester.startDate)) {
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('End date must be after start date.'),
                          ),
                        );
                      }
                      return;
                    }
                    await semesterNotifier.updateSemesterDates(
                      semester.startDate,
                      date,
                    );
                  }
                },
              ),
              Divider(
                color: Theme.of(context).colorScheme.outlineVariant,
                height: 1,
              ),
            ],
            ListTile(
              leading: _buildIcon(
                Icons.layers_rounded,
                AppColorScheme.taskMedium,
              ),
              title: const Text('Manage Semesters'),
              subtitle: Text(
                semester != null
                    ? 'Current: ${semester.name}'
                    : 'No active semester',
              ),
              trailing: Icon(
                Icons.chevron_right_rounded,
                color: Theme.of(
                  context,
                ).colorScheme.onSurface.withValues(alpha: 0.3),
              ),
              onTap: () {
                _showSemesterManagementDialog(context, ref);
              },
            ),
          ],
        ),
      ],
    );
  }

  void _showSemesterManagementDialog(BuildContext context, WidgetRef ref) {
    showDialog(
      context: context,
      builder: (context) {
        return _SemesterManagementDialog(ref: ref);
      },
    );
  }

  void _showIncludedSubjectsDialog(BuildContext context, WidgetRef ref) {
    showDialog(
      context: context,
      builder: (context) {
        return _IncludedSubjectsDialog(ref: ref);
      },
    );
  }

  Widget _buildAttendanceRulesSection(
    BuildContext context,
    WidgetRef ref,
    AppSettings settings,
    Settings notifier,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildSectionHeader(context, 'Attendance Rules'),
        _buildSettingCard(
          children: [
            ListTile(
              leading: _buildIcon(
                Icons.track_changes_rounded,
                AppColors.accentOrange,
              ),
              title: const Text('Goal Percentage'),
              subtitle: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${(_goalDraft ?? settings.defaultGoalPercentage).toInt()}%',
                  ),
                  Slider(
                    value: (_goalDraft ?? settings.defaultGoalPercentage)
                        .clamp(10.0, 100.0)
                        .toDouble(),
                    min: 10.0,
                    max: 100.0,
                    divisions: 90,
                    thumbColor: Theme.of(context).colorScheme.onPrimary,
                    activeColor: Theme.of(context).colorScheme.primary,
                    inactiveColor: Theme.of(
                      context,
                    ).colorScheme.onSurface.withValues(alpha: 0.1),
                    onChanged: (val) => setState(() => _goalDraft = val),
                    onChangeEnd: (val) {
                      setState(() => _goalDraft = null);
                      _guarded(() => notifier.updateDefaultGoal(val));
                    },
                  ),
                ],
              ),
            ),
            Divider(
              color: Theme.of(context).colorScheme.outlineVariant,
              height: 1,
            ),
            ListTile(
              leading: _buildIcon(
                Icons.local_hospital_rounded,
                AppColors.accentPink,
              ),
              title: const Text('Medical Leave (ML)'),
              subtitle: Text(
                settings.medicalCountsAsPresent
                    ? 'Counts as Present'
                    : 'Excluded from calculation',
              ),
              trailing: Switch(
                value: settings.medicalCountsAsPresent,
                onChanged: (value) =>
                    _guarded(() => notifier.updateMedicalPolicy(value)),
              ),
            ),
            Divider(
              color: Theme.of(context).colorScheme.outlineVariant,
              height: 1,
            ),
            ListTile(
              leading: _buildIcon(
                Icons.work_history_rounded,
                AppColors.accentIndigo,
              ),
              title: const Text('Duty Leave (GT)'),
              subtitle: Text(settings.gtMode.description),
              trailing: DropdownButton<GtMode>(
                value: settings.gtMode,
                underline: const SizedBox.shrink(),
                items: [
                  for (final mode in GtMode.values)
                    DropdownMenuItem(
                      value: mode,
                      child: Text(switch (mode) {
                        GtMode.exclude => 'Exclude',
                        GtMode.countAsPresent => 'Present',
                        GtMode.countAsAbsent => 'Absent',
                      }),
                    ),
                ],
                onChanged: (mode) {
                  if (mode != null) _guarded(() => notifier.updateGtMode(mode));
                },
              ),
            ),
            Divider(
              color: Theme.of(context).colorScheme.outlineVariant,
              height: 1,
            ),
            ListTile(
              leading: _buildIcon(
                Icons.checklist_rtl_rounded,
                AppColors.accentMint,
              ),
              title: const Text('Included in Overall %'),
              subtitle: const Text(
                'Select which subjects affect overall attendance',
              ),
              trailing: Icon(
                Icons.chevron_right_rounded,
                color: Theme.of(
                  context,
                ).colorScheme.onSurface.withValues(alpha: 0.3),
              ),
              onTap: () {
                _showIncludedSubjectsDialog(context, ref);
              },
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildNotificationsSection(
    BuildContext context,
    AppSettings settings,
    Settings notifier,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildSectionHeader(context, 'Notifications'),
        _buildSettingCard(
          children: [
            ListTile(
              leading: _buildIcon(
                Icons.notifications_active_rounded,
                AppColors.accentBlue,
              ),
              title: const Text('Enable Notifications'),
              subtitle: const Text('Master switch for all alerts'),
              trailing: Switch(
                value: settings.notificationsEnabled,
                activeTrackColor: Theme.of(context).colorScheme.primary,
                activeThumbColor: Theme.of(context).colorScheme.onPrimary,
                inactiveTrackColor: Theme.of(
                  context,
                ).colorScheme.onSurface.withValues(alpha: 0.1),
                inactiveThumbColor: Theme.of(
                  context,
                ).colorScheme.onSurface.withValues(alpha: 0.4),
                trackOutlineColor: WidgetStateProperty.all(Colors.transparent),
                onChanged: (val) async {
                  if (val) {
                    final granted = await NotificationService.instance
                        .requestPermissions();
                    if (!context.mounted) return;
                    if (granted != true) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text(
                            'Notification permissions denied. Please enable them in OS settings.',
                          ),
                        ),
                      );
                      return;
                    }
                  }
                  await notifier.updateNotificationsEnabled(val);
                },
              ),
            ),
            Divider(
              color: Theme.of(context).colorScheme.outlineVariant,
              height: 1,
            ),
            ListTile(
              leading: _buildIcon(Icons.school_rounded, AppColors.accentOrange),
              title: const Text('Lecture Reminder'),
              subtitle: const Text('Alert before class starts'),
              enabled: settings.notificationsEnabled,
              trailing: DropdownButton<int>(
                value: settings.lectureReminderMinutes,
                dropdownColor: Theme.of(
                  context,
                ).colorScheme.surfaceContainerHigh,
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurface,
                ),
                underline: const SizedBox(),
                icon: Icon(
                  Icons.expand_more_rounded,
                  color: Theme.of(
                    context,
                  ).colorScheme.onSurface.withValues(alpha: 0.5),
                ),
                items: {5, 10, 15, 30, settings.lectureReminderMinutes}.map((
                  mins,
                ) {
                  return DropdownMenuItem(
                    value: mins,
                    child: Text('$mins mins'),
                  );
                }).toList(),
                onChanged: settings.notificationsEnabled
                    ? (val) {
                        if (val != null) {
                          _guarded(
                            () => notifier.updateLectureReminderMinutes(val),
                          );
                        }
                      }
                    : null,
              ),
            ),
            Divider(
              color: Theme.of(context).colorScheme.outlineVariant,
              height: 1,
            ),
            ListTile(
              leading: _buildIcon(
                Icons.alarm_rounded,
                AppColors.accentDeepTeal,
              ),
              title: const Text('Daily Missed Reminders'),
              subtitle: const Text('Alert if attendance is pending'),
              trailing: Switch(
                value: settings.dailyReminderEnabled,
                activeTrackColor: Theme.of(context).colorScheme.primary,
                activeThumbColor: Theme.of(context).colorScheme.onPrimary,
                inactiveTrackColor: Theme.of(
                  context,
                ).colorScheme.onSurface.withValues(alpha: 0.1),
                inactiveThumbColor: Theme.of(
                  context,
                ).colorScheme.onSurface.withValues(alpha: 0.4),
                trackOutlineColor: WidgetStateProperty.all(Colors.transparent),
                onChanged: settings.notificationsEnabled
                    ? (val) => _guarded(
                        () => notifier.updateDailyReminderEnabled(val),
                      )
                    : null,
              ),
            ),
            Divider(
              color: Theme.of(context).colorScheme.outlineVariant,
              height: 1,
            ),
            ListTile(
              leading: _buildIcon(
                Icons.monitor_heart_rounded,
                AppColors.accentTeal,
              ),
              title: const Text('Notification Manager'),
              subtitle: const Text(
                'Manage notification preferences and filters',
              ),
              trailing: Icon(
                Icons.chevron_right_rounded,
                color: Theme.of(
                  context,
                ).colorScheme.onSurface.withValues(alpha: 0.3),
              ),
              onTap: () {
                // Manager screen nav
                context.push(AppRoutes.notificationManager);
              },
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildStorageBackupSection(
    BuildContext context,
    WidgetRef ref,
    AppSettings settings,
    Settings notifier,
  ) {
    final scheme = Theme.of(context).colorScheme;
    final theme = Theme.of(context);
    final syncTime = PreferencesService.instance.getStringNullable('sync_time');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildSectionHeader(context, 'Storage & Backup'),
        _buildSettingCard(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildIcon(
                        Icons.cloud_done_rounded,
                        AppColors.accentTeal,
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Cloud Sync',
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              syncTime == null
                                  ? 'No confirmed sync on this device. Restore an existing backup before syncing.'
                                  : 'Last confirmed sync: $syncTime',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton.tonalIcon(
                          onPressed: _isSyncing || _isRestoring
                              ? null
                              : () async {
                                  setState(() => _isSyncing = true);
                                  try {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(
                                        content: Text(
                                          'Syncing data to cloud...',
                                        ),
                                      ),
                                    );
                                    final service = ref.read(
                                      firebaseSyncServiceProvider,
                                    );
                                    var result = await service.backupData();
                                    final revision =
                                        service.conflictingRevision;
                                    if (context.mounted &&
                                        revision != null &&
                                        result.startsWith(
                                          'Cloud data differs',
                                        )) {
                                      final replace = await showDialog<bool>(
                                        context: context,
                                        builder: (ctx) => AlertDialog(
                                          title: appDialogTitle(
                                            ctx,
                                            icon: Icons.cloud_sync_outlined,
                                            title: 'Cloud copy differs',
                                            destructive: true,
                                          ),
                                          content: const Text(
                                            'Replacing the cloud copy removes changes from other devices. Cancel to keep both copies and review your local export first.',
                                          ),
                                          actions: [
                                            TextButton(
                                              onPressed: () =>
                                                  Navigator.pop(ctx, false),
                                              child: const Text('Cancel'),
                                            ),
                                            TextButton(
                                              onPressed: () =>
                                                  Navigator.pop(ctx, true),
                                              child: const Text(
                                                'Replace cloud copy',
                                              ),
                                            ),
                                          ],
                                        ),
                                      );
                                      if (replace == true && context.mounted) {
                                        result = await service.backupData(
                                          confirmedRevision: revision,
                                        );
                                      }
                                    }
                                    if (context.mounted) {
                                      ScaffoldMessenger.of(
                                        context,
                                      ).showSnackBar(
                                        SnackBar(content: Text(result)),
                                      );
                                    }
                                  } finally {
                                    if (mounted) {
                                      setState(() => _isSyncing = false);
                                    }
                                  }
                                },
                          style: FilledButton.styleFrom(
                            minimumSize: const Size(0, 44),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(AppRadius.md),
                            ),
                          ),
                          icon: _isSyncing
                              ? const SizedBox.square(
                                  dimension: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(
                                  Icons.cloud_upload_rounded,
                                  size: 18,
                                ),
                          label: const Text(
                            'Sync Now',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _isSyncing || _isRestoring
                              ? null
                              : () async {
                                  final confirmed = await showDialog<bool>(
                                    context: context,
                                    builder: (ctx) => AlertDialog(
                                      title: appDialogTitle(
                                        ctx,
                                        icon: Icons.restore_rounded,
                                        title: 'Replace local data?',
                                        destructive: true,
                                      ),
                                      content: const Text(
                                        'This replaces all local profiles and attendance with the cloud copy, which may be older. Export a backup first.',
                                      ),
                                      actions: [
                                        TextButton(
                                          onPressed: () =>
                                              Navigator.pop(ctx, false),
                                          child: const Text('Cancel'),
                                        ),
                                        TextButton(
                                          onPressed: () =>
                                              Navigator.pop(ctx, true),
                                          child: const Text('Replace'),
                                        ),
                                      ],
                                    ),
                                  );
                                  if (confirmed != true || !context.mounted) {
                                    return;
                                  }
                                  setState(() => _isRestoring = true);
                                  try {
                                    final result = await ref
                                        .read(firebaseSyncServiceProvider)
                                        .restoreData();
                                    if (context.mounted) {
                                      ScaffoldMessenger.of(
                                        context,
                                      ).showSnackBar(
                                        SnackBar(content: Text(result)),
                                      );
                                    }
                                  } finally {
                                    if (mounted) {
                                      setState(() => _isRestoring = false);
                                    }
                                  }
                                },
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size(0, 44),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                            side: BorderSide(color: scheme.outlineVariant),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(AppRadius.md),
                            ),
                          ),
                          icon: _isRestoring
                              ? const SizedBox.square(
                                  dimension: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(
                                  Icons.cloud_download_rounded,
                                  size: 18,
                                ),
                          label: const Text(
                            'Restore',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            Divider(
              color: Theme.of(context).colorScheme.outlineVariant,
              height: 1,
            ),
            ListTile(
              leading: _buildIcon(Icons.backup_rounded, AppColors.accentOrange),
              title: const Text('Local Backup & Restore'),
              subtitle: const Text('Export or import data locally (.atfy)'),
              trailing: Icon(
                Icons.chevron_right_rounded,
                color: Theme.of(
                  context,
                ).colorScheme.onSurface.withValues(alpha: 0.3),
              ),
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => const BackupRestoreScreen(),
                  ),
                );
              },
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildAboutSection(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildSectionHeader(context, 'About'),
        _buildSettingCard(
          children: [
            ListTile(
              leading: _buildIcon(Icons.coffee_rounded, AppColors.accentAmber),
              title: const Text('Buy Me a Coffee'),
              subtitle: const Text('Support Lalit Jindal'),
              trailing: const Icon(Icons.open_in_new_rounded),
              onTap: () async {
                final url = Uri.parse('https://buymeacoffee.com/lalitjindal');
                try {
                  if (await ref.read(supportLinkLauncherProvider)(url)) {
                    return;
                  }
                } catch (_) {
                  /* Offer the URL if no browser is available. */
                }
                if (context.mounted) {
                  unawaited(
                    showDialog<void>(
                      context: context,
                      builder: (c) => AlertDialog(
                        title: appDialogTitle(
                          c,
                          icon: Icons.open_in_new_rounded,
                          title: 'Open in your browser',
                        ),
                        content: SelectableText(url.toString()),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(c),
                            child: const Text('Close'),
                          ),
                        ],
                      ),
                    ),
                  );
                }
              },
            ),
            const Divider(height: 1),
            ListTile(
              leading: _buildIcon(
                Icons.info_outline_rounded,
                AppColors.accentBlue,
              ),
              title: const Text('App Version'),
              subtitle: Text(_appVersion),
            ),
            Divider(
              color: Theme.of(context).colorScheme.outlineVariant,
              height: 1,
            ),
            ListTile(
              enabled: !_isCheckingUpdate,
              leading: _buildIcon(
                Icons.system_update_rounded,
                AppColors.presentDark,
              ),
              title: const Text('Check for updates'),
              subtitle: Text(
                _isCheckingUpdate
                    ? 'Checking latest release…'
                    : 'See if a newer version is available',
              ),
              trailing: _isCheckingUpdate
                  ? const SizedBox.square(
                      dimension: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Icon(
                      Icons.chevron_right_rounded,
                      color: Theme.of(
                        context,
                      ).colorScheme.onSurface.withValues(alpha: 0.3),
                    ),
              onTap: _isCheckingUpdate ? null : _checkForUpdates,
            ),
            Divider(
              color: Theme.of(context).colorScheme.outlineVariant,
              height: 1,
            ),
            ListTile(
              leading: _buildIcon(Icons.groups_rounded, AppColors.accentGreen),
              title: const Text('Join the community'),
              subtitle: const Text('For feedback and review'),
              trailing: Icon(
                Icons.open_in_new_rounded,
                color: Theme.of(
                  context,
                ).colorScheme.onSurface.withValues(alpha: 0.3),
              ),
              onTap: () async {
                final url = Uri.parse(
                  'https://chat.whatsapp.com/JuejidlVtPpFTv4E1P4SF7',
                );
                if (await canLaunchUrl(url)) {
                  await launchUrl(url, mode: LaunchMode.externalApplication);
                } else {
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Could not open link')),
                    );
                  }
                }
              },
            ),
            Divider(
              color: Theme.of(context).colorScheme.outlineVariant,
              height: 1,
            ),
            ListTile(
              leading: _buildIcon(
                Icons.feedback_outlined,
                AppColors.accentOrange,
              ),
              title: const Text('Feedback'),
              subtitle: const Text('Send us your thoughts'),
              trailing: Icon(
                Icons.chevron_right_rounded,
                color: Theme.of(
                  context,
                ).colorScheme.onSurface.withValues(alpha: 0.3),
              ),
              onTap: () => context.push(AppRoutes.feedback),
            ),
            Divider(
              color: Theme.of(context).colorScheme.outlineVariant,
              height: 1,
            ),
            ListTile(
              leading: _buildIcon(
                Icons.support_agent_rounded,
                AppColors.accentTeal,
              ),
              title: const Text('My Requests & Support'),
              subtitle: const Text('View and chat on your tickets'),
              trailing: Icon(
                Icons.chevron_right_rounded,
                color: Theme.of(
                  context,
                ).colorScheme.onSurface.withValues(alpha: 0.3),
              ),
              onTap: () => context.push(AppRoutes.userSupport),
            ),
            Divider(
              color: Theme.of(context).colorScheme.outlineVariant,
              height: 1,
            ),
            ListTile(
              leading: _buildIcon(
                Icons.auto_awesome_rounded,
                Theme.of(context).colorScheme.primary,
              ),
              title: const Text('Replay Feature Tour'),
              subtitle: const Text('Show guided tips across all tabs again'),
              trailing: Icon(
                Icons.chevron_right_rounded,
                color: Theme.of(
                  context,
                ).colorScheme.onSurface.withValues(alpha: 0.3),
              ),
              onTap: () async {
                await resetAllTutorials(ref);
                if (!context.mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text(
                      'Feature tour reset! Visit any tab to replay tips.',
                    ),
                  ),
                );
              },
            ),
            Divider(
              color: Theme.of(context).colorScheme.outlineVariant,
              height: 1,
            ),
            ListTile(
              leading: _buildIcon(
                Icons.privacy_tip_outlined,
                AppColorScheme.seedColor,
              ),
              title: const Text('Privacy Policy'),
              subtitle: const Text('How we handle your data'),
              trailing: Icon(
                Icons.open_in_new_rounded,
                color: Theme.of(
                  context,
                ).colorScheme.onSurface.withValues(alpha: 0.3),
              ),
              onTap: () async {
                final url = Uri.parse(
                  'https://attendify-official.vercel.app/privacy',
                );
                try {
                  if (await canLaunchUrl(url)) {
                    await launchUrl(url, mode: LaunchMode.externalApplication);
                    return;
                  }
                } catch (_) {}
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Could not open privacy policy'),
                    ),
                  );
                }
              },
            ),
            Divider(
              color: Theme.of(context).colorScheme.outlineVariant,
              height: 1,
            ),
            ListTile(
              leading: _buildIcon(Icons.favorite_rounded, AppColors.accentRose),
              title: const Text('Developed by'),
              subtitle: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ShaderMask(
                    shaderCallback: (bounds) => LinearGradient(
                      colors: Theme.of(context).brightness == Brightness.dark
                          ? const [
                              AppColors.accentPeriwinkle,
                              AppColors.accentPeriwinkleSoft,
                            ]
                          : const [AppColors.accentNavy, AppColors.accentRoyal],
                    ).createShader(bounds),
                    child: const Text(
                      'Lalit Jindal',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 15,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      InkWell(
                        onTap: () => launchUrl(
                          Uri.parse(
                            'https://www.linkedin.com/in/lalitjindal-ai/',
                          ),
                          mode: LaunchMode.externalApplication,
                        ),
                        child: const FaIcon(
                          FontAwesomeIcons.linkedin,
                          size: 22,
                          color: AppColors.brandLinkedIn,
                        ),
                      ),
                      const SizedBox(width: 16),
                      InkWell(
                        onTap: () => launchUrl(
                          Uri.parse('https://github.com/Lalitjindal-code'),
                          mode: LaunchMode.externalApplication,
                        ),
                        child: const FaIcon(
                          FontAwesomeIcons.github,
                          size: 22,
                          color: Colors.grey,
                        ),
                      ),
                      const SizedBox(width: 16),
                      InkWell(
                        onTap: () => launchUrl(
                          Uri.parse('https://www.instagram.com/lalitjindal__/'),
                          mode: LaunchMode.externalApplication,
                        ),
                        child: const FaIcon(
                          FontAwesomeIcons.instagram,
                          size: 22,
                          color: AppColors.brandInstagram,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }

  void _showEditSemesterNameDialog(
    BuildContext context,
    String currentName,
    SemesterState semesterNotifier,
  ) async {
    final newName = await showDialog<String>(
      context: context,
      builder: (_) => _SemesterNameDialog(
        title: 'Edit Semester Name',
        initialName: currentName,
        confirmLabel: 'Save',
        requireNonEmpty: true,
      ),
    );
    if (newName != null && newName.isNotEmpty) {
      _guarded(() => semesterNotifier.updateSemesterName(newName));
    }
  }
}

class _SemesterNameDialog extends StatefulWidget {
  final String title;
  final String initialName;
  final String confirmLabel;
  final String? hintText;
  final String? fallbackName;
  final bool requireNonEmpty;

  const _SemesterNameDialog({
    required this.title,
    required this.initialName,
    required this.confirmLabel,
    this.hintText,
    this.fallbackName,
    this.requireNonEmpty = false,
  });

  @override
  State<_SemesterNameDialog> createState() => _SemesterNameDialogState();
}

class _SemesterNameDialogState extends State<_SemesterNameDialog> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initialName,
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final trimmed = _controller.text.trim();
    if (trimmed.isEmpty) {
      if (widget.fallbackName != null) {
        Navigator.pop(context, widget.fallbackName);
      }
      return;
    }
    Navigator.pop(context, trimmed);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return AlertDialog(
      title: appDialogTitle(
        context,
        icon: Icons.edit_calendar_rounded,
        title: widget.title,
      ),
      content: TextField(
        controller: _controller,
        autofocus: true,
        textCapitalization: TextCapitalization.words,
        textInputAction: TextInputAction.done,
        onSubmitted: (_) => _submit(),
        style: TextStyle(color: scheme.onSurface),
        decoration: InputDecoration(
          labelText: 'Semester Name',
          hintText: widget.hintText,
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(onPressed: _submit, child: Text(widget.confirmLabel)),
      ],
    );
  }
}

class _SemesterManagementDialog extends StatefulWidget {
  final WidgetRef ref;
  const _SemesterManagementDialog({required this.ref});

  @override
  State<_SemesterManagementDialog> createState() =>
      _SemesterManagementDialogState();
}

class _SemesterManagementDialogState extends State<_SemesterManagementDialog> {
  List<Semester> _semesters = [];
  bool _isLoading = true;
  bool _switching = false;

  int _activeSemesterId = 1;

  @override
  void initState() {
    super.initState();
    _activeSemesterId = PreferencesService.instance.getInt(
      PreferencesService.keyActiveSemesterId,
      defaultValue: 1,
    );
    _loadSemesters();
  }

  Future<void> _loadSemesters() async {
    final repo = widget.ref.read(semesterRepositoryProvider);
    final activeProfileId = PreferencesService.instance.getInt(
      PreferencesService.keyActiveProfileId,
      defaultValue: 1,
    );
    final sems = await repo.getSemestersByProfile(activeProfileId);
    if (!mounted) return;
    setState(() {
      _semesters = sems;
      _isLoading = false;
    });
  }

  String _formatDateRange(Semester sem) {
    final start = DateFormat('MMM d, yyyy').format(sem.startDate);
    if (sem.endDate == null) return 'Started $start';
    final end = DateFormat('MMM d, yyyy').format(sem.endDate!);
    return '$start – $end';
  }

  Future<void> _switchSemester(int id) async {
    if (_switching || id == _activeSemesterId) return;
    setState(() {
      _switching = true;
      _activeSemesterId = id;
    });
    await widget.ref.read(semesterStateProvider.notifier).setActiveSemester(id);
    if (!mounted) return;
    Navigator.pop(context);
  }

  Future<void> _addSemester() async {
    if (_switching) return;
    final currentSem = widget.ref.read(semesterStateProvider);
    final suggestedName = SemesterState.suggestNextSemesterName(
      _semesters,
      currentName: currentSem?.name,
    );
    final chosenName = await showDialog<String>(
      context: context,
      builder: (_) => _SemesterNameDialog(
        title: 'New Semester',
        initialName: suggestedName,
        confirmLabel: 'Create',
        hintText: 'e.g., 4th Semester',
        fallbackName: suggestedName,
      ),
    );
    if (chosenName == null || !mounted) return;

    setState(() => _switching = true);
    final repo = widget.ref.read(semesterRepositoryProvider);
    final activeProfileId = PreferencesService.instance.getInt(
      PreferencesService.keyActiveProfileId,
      defaultValue: 1,
    );
    final now = DateTime.now();
    final newSemId = await repo.upsertSemester(
      Semester()
        ..profileId = activeProfileId
        ..name = chosenName
        ..startDate = DateTime(now.year, now.month, now.day),
    );

    // Set active via notifier to update global app state, profile & widget
    await widget.ref
        .read(semesterStateProvider.notifier)
        .setActiveSemester(newSemId);
    if (!mounted) return;
    Navigator.pop(context);
  }

  Future<void> _deleteSemester(Semester sem, bool isCurrent) async {
    if (_switching) return;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: appDialogTitle(
          c,
          icon: Icons.delete_outline_rounded,
          title: 'Delete ${sem.name}?',
          destructive: true,
        ),
        content: const Text(
          'This will delete all subjects, schedules, tasks, and attendance records associated with this semester. This cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(c).colorScheme.error,
              foregroundColor: Theme.of(c).colorScheme.onError,
            ),
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirm != true || !mounted) return;
    setState(() => _switching = true);

    try {
      final repo = widget.ref.read(semesterRepositoryProvider);
      await repo.deleteSemester(sem.id);
      final activeProfileId = PreferencesService.instance.getInt(
        PreferencesService.keyActiveProfileId,
        defaultValue: 1,
      );
      if (isCurrent) {
        final rem = await repo.getSemestersByProfile(activeProfileId);
        if (rem.isNotEmpty) {
          await widget.ref
              .read(semesterStateProvider.notifier)
              .setActiveSemester(rem.first.id);
        } else {
          // No semester remains: stop running on the deleted one.
          await widget.ref
              .read(semesterStateProvider.notifier)
              .clearActiveSemester();
        }
      } else {
        final currentId = PreferencesService.instance.getInt(
          PreferencesService.keyActiveSemesterId,
          defaultValue: 1,
        );
        await widget.ref
            .read(semesterStateProvider.notifier)
            .setActiveSemester(currentId);
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not delete the semester. Try again.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _switching = false);
    }
    if (!mounted) return;
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    if (_isLoading) {
      return const AlertDialog(
        content: SizedBox(
          height: 110,
          child: Center(child: CircularProgressIndicator()),
        ),
      );
    }

    return AlertDialog(
      titlePadding: const EdgeInsets.fromLTRB(22, 20, 22, 8),
      contentPadding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'Manage Semesters',
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            '${_semesters.length} ${_semesters.length == 1 ? 'semester' : 'semesters'} · Isolated to this profile',
            style: theme.textTheme.bodySmall?.copyWith(
              color: colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: double.maxFinite,
        child: _semesters.isEmpty
            ? Padding(
                padding: const EdgeInsets.symmetric(vertical: 20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.school_outlined,
                      size: 40,
                      color: colorScheme.onSurfaceVariant,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'No semesters yet',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 12),
                    FilledButton.icon(
                      onPressed: _addSemester,
                      icon: const Icon(Icons.add_rounded),
                      label: const Text('Add New Semester'),
                    ),
                  ],
                ),
              )
            : Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Flexible(
                    child: ListView.separated(
                      shrinkWrap: true,
                      itemCount: _semesters.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 8),
                      itemBuilder: (context, index) {
                        final sem = _semesters[index];
                        final isCurrent = sem.id == _activeSemesterId;
                        final isEnded = SemesterState.isSemesterEnded(sem);

                        return Material(
                          color: isCurrent
                              ? colorScheme.primaryContainer.withValues(
                                  alpha: 0.45,
                                )
                              : colorScheme.surfaceContainerHigh,
                          borderRadius: BorderRadius.circular(16),
                          clipBehavior: Clip.antiAlias,
                          child: InkWell(
                            onTap: _switching
                                ? null
                                : () => _switchSemester(sem.id),
                            borderRadius: BorderRadius.circular(16),
                            child: Container(
                              padding: const EdgeInsets.fromLTRB(12, 12, 8, 12),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(
                                  color: isCurrent
                                      ? colorScheme.primary
                                      : colorScheme.outlineVariant.withValues(
                                          alpha: 0.45,
                                        ),
                                  width: isCurrent ? 1.5 : 1,
                                ),
                              ),
                              child: Row(
                                children: [
                                  Container(
                                    width: 34,
                                    height: 34,
                                    decoration: BoxDecoration(
                                      color: isCurrent
                                          ? colorScheme.primary
                                          : colorScheme.surfaceContainerHighest,
                                      shape: BoxShape.circle,
                                    ),
                                    child: Icon(
                                      isCurrent
                                          ? Icons.check_rounded
                                          : Icons.school_outlined,
                                      size: 18,
                                      color: isCurrent
                                          ? colorScheme.onPrimary
                                          : colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Wrap(
                                          spacing: 6,
                                          runSpacing: 4,
                                          crossAxisAlignment:
                                              WrapCrossAlignment.center,
                                          children: [
                                            Text(
                                              sem.name,
                                              style: theme.textTheme.titleSmall
                                                  ?.copyWith(
                                                    fontWeight: FontWeight.w800,
                                                    color: isCurrent
                                                        ? colorScheme.onSurface
                                                        : colorScheme.onSurface
                                                              .withValues(
                                                                alpha: 0.85,
                                                              ),
                                                  ),
                                            ),
                                            if (isCurrent)
                                              Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                      horizontal: 7,
                                                      vertical: 2,
                                                    ),
                                                decoration: BoxDecoration(
                                                  color: colorScheme.primary,
                                                  borderRadius:
                                                      BorderRadius.circular(
                                                        AppRadius.circular,
                                                      ),
                                                ),
                                                child: Text(
                                                  'ACTIVE',
                                                  style: theme
                                                      .textTheme
                                                      .labelSmall
                                                      ?.copyWith(
                                                        color: colorScheme
                                                            .onPrimary,
                                                        fontSize: 11,
                                                        fontWeight:
                                                            FontWeight.w800,
                                                        letterSpacing: 0.5,
                                                      ),
                                                ),
                                              )
                                            else if (isEnded)
                                              Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                      horizontal: 7,
                                                      vertical: 2,
                                                    ),
                                                decoration: BoxDecoration(
                                                  color: colorScheme
                                                      .surfaceContainerHighest,
                                                  borderRadius:
                                                      BorderRadius.circular(
                                                        AppRadius.circular,
                                                      ),
                                                ),
                                                child: Text(
                                                  'ENDED',
                                                  style: theme
                                                      .textTheme
                                                      .labelSmall
                                                      ?.copyWith(
                                                        color: colorScheme
                                                            .onSurfaceVariant,
                                                        fontSize: 11,
                                                        fontWeight:
                                                            FontWeight.w700,
                                                        letterSpacing: 0.5,
                                                      ),
                                                ),
                                              ),
                                          ],
                                        ),
                                        const SizedBox(height: 3),
                                        Text(
                                          _formatDateRange(sem),
                                          style: theme.textTheme.bodySmall
                                              ?.copyWith(
                                                color: colorScheme
                                                    .onSurfaceVariant,
                                              ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  if (_semesters.length > 1)
                                    IconButton(
                                      tooltip: 'Delete ${sem.name}',
                                      visualDensity: VisualDensity.compact,
                                      icon: Icon(
                                        Icons.delete_outline_rounded,
                                        color: colorScheme.error,
                                        size: 20,
                                      ),
                                      onPressed: _switching
                                          ? null
                                          : () =>
                                                _deleteSemester(sem, isCurrent),
                                    ),
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: _switching ? null : _addSemester,
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: const Text(
                      'Add New Semester',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
      ),
      actions: [
        if (_switching)
          const Padding(
            padding: EdgeInsets.only(right: 8),
            child: SizedBox.square(
              dimension: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          ),
        TextButton(
          onPressed: _switching ? null : () => Navigator.pop(context),
          child: const Text('Close'),
        ),
      ],
    );
  }
}

class _IncludedSubjectsDialog extends ConsumerStatefulWidget {
  final WidgetRef ref;
  const _IncludedSubjectsDialog({required this.ref});

  @override
  ConsumerState<_IncludedSubjectsDialog> createState() =>
      _IncludedSubjectsDialogState();
}

class _IncludedSubjectsDialogState
    extends ConsumerState<_IncludedSubjectsDialog> {
  List<Subject> _subjects = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadSubjects();
  }

  Future<void> _loadSubjects() async {
    final semester = widget.ref.read(semesterStateProvider);
    if (semester == null) {
      setState(() => _isLoading = false);
      return;
    }

    final repo = widget.ref.read(subjectRepositoryProvider);
    final subjects = await repo.watchAll(semester.id).first;

    if (mounted) {
      setState(() {
        _subjects = subjects;
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: appDialogTitle(
        context,
        icon: Icons.pie_chart_outline_rounded,
        title: 'Overall % inclusion',
      ),
      content: SizedBox(
        width: double.maxFinite,
        child: _isLoading
            ? const Center(child: CircularProgressIndicator())
            : _subjects.isEmpty
            ? const Text('No subjects found.')
            : ListView.builder(
                shrinkWrap: true,
                itemCount: _subjects.length,
                itemBuilder: (context, index) {
                  final subject = _subjects[index];
                  return SwitchListTile(
                    title: Text(subject.name),
                    value: subject.isIncludedInOverall,
                    activeThumbColor: Theme.of(context).colorScheme.primary,
                    onChanged: (val) async {
                      final messenger = ScaffoldMessenger.of(context);
                      final previous = subject.isIncludedInOverall;
                      subject.isIncludedInOverall = val;
                      setState(() {});
                      try {
                        await widget.ref
                            .read(subjectRepositoryProvider)
                            .update(subject);
                        // Subject streams drive dashboard/analytics
                        // rebuilds; no dummy settings write is needed.
                        await WidgetService.instance.updateWidget();
                      } catch (_) {
                        subject.isIncludedInOverall = previous;
                        if (mounted) {
                          setState(() {});
                          messenger.showSnackBar(
                            const SnackBar(
                              content: Text(
                                'Could not update subject inclusion.',
                              ),
                            ),
                          );
                        }
                      }
                    },
                  );
                },
              ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Done'),
        ),
      ],
    );
  }
}

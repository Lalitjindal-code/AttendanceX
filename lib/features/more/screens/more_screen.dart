import 'package:flutter/material.dart';
import 'package:attendify/core/constants/app_colors.dart';
import '../../../core/constants/app_durations.dart';
import '../../../core/constants/app_radius.dart';
import '../../../core/widgets/app_dialog.dart';
import '../../../core/widgets/scene_card.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/constants/app_icons.dart';
import '../../../navigation/app_routes.dart';
import '../../profile/providers/active_profile_provider.dart';
import '../../settings/providers/settings_provider.dart';
import 'package:intl/intl.dart';
import '../../auth/providers/auth_provider.dart';
import '../../../core/widgets/banner_ad_widget.dart';
import '../../../core/ads/interstitial_ad_manager.dart';
import '../../../core/ads/rewarded_ad_manager.dart';
import '../../../core/ads/app_open_ad_manager.dart';
import '../../../core/ads/providers/ad_free_provider.dart';
import '../../../core/ads/ad_eligibility_service.dart';
import 'package:showcaseview/showcaseview.dart';
import '../../tutorials/providers/tutorial_provider.dart';
import '../../backup/providers/backup_provider.dart';

class MoreScreen extends ConsumerStatefulWidget {
  const MoreScreen({super.key});

  @override
  ConsumerState<MoreScreen> createState() => _MoreScreenState();
}

class _MoreScreenState extends ConsumerState<MoreScreen> {
  final GlobalKey _simulatorKey = GlobalKey();
  final GlobalKey _collegeZoneKey = GlobalKey();
  final GlobalKey _settingsKey = GlobalKey();
  @override
  void initState() {
    super.initState();
    // Preload ads if not already loaded
    InterstitialAdManager.instance.loadAd();
    RewardedAdManager.instance.loadAd();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final hasShown = ref.read(moreTutorialNotifierProvider);
      if (!hasShown) {
        startTutorial([_simulatorKey, _collegeZoneKey, _settingsKey], () {
          ref.read(moreTutorialNotifierProvider.notifier).markShown();
        });
      }
    });
  }

  void _navigateWithInterstitial(String route, String feature) {
    InterstitialAdManager.instance.showAdIfAvailable(
      feature: feature,
      onNavigation: () {
        if (mounted) context.push(route);
      },
    );
  }

  void _showRewardedAd() {
    // Show a snackbar if ad is not ready
    if (!RewardedAdManager.instance.isLoaded) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Ad is still loading, please try again in a few seconds.',
          ),
        ),
      );
      RewardedAdManager.instance.loadAd(); // Force preload attempt
      return;
    }

    RewardedAdManager.instance.showAdIfAvailable(
      onRewardEarned: () async {
        await AdEligibilityService.grantReward();
        if (!mounted) return;
        ref.read(adFreeProvider.notifier).refresh();
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Thank you! Ads have been removed for 24 hours.'),
            ),
          );
        }
      },
      onCompletion: () {
        // Handle dismissal
      },
    );
  }

  bool loggingOut = false;
  Future<void> logout() async {
    if (loggingOut) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: appDialogTitle(
          d,
          icon: Icons.logout_rounded,
          title: 'Log out of Attendify?',
          destructive: true,
        ),
        content: const Text(
          'An automatic backup will be attempted before sign-out.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(d, true),
            child: const Text('Log out'),
          ),
        ],
      ),
    );
    if (!mounted || ok != true) return;
    setState(() => loggingOut = true);
    final ads = AppOpenAdManager.instance;
    final paused = ads.isPaused;
    ads.isPaused = true;
    try {
      await ref.read(backupControllerProvider.notifier).createAutoBackup();
      if (!mounted) return;
      await ref.read(authProvider).signOut();
      if (mounted) context.go(AppRoutes.login);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not finish signing out. Try again.'),
          ),
        );
      }
    } finally {
      ads.isPaused = paused;
      if (mounted) setState(() => loggingOut = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(authStateProvider).valueOrNull;
    final profile = ref.watch(activeProfileStreamProvider).valueOrNull;
    final local = profile?.name.trim() ?? '';
    final name = local.isNotEmpty && local != 'Default Profile'
        ? local
        : user?.displayName ?? 'Student';
    return Scaffold(
      appBar: AppBar(
        title: const Text('More'),
        actions: [
          IconButton(
            tooltip: 'Notifications',
            onPressed: () => context.push(AppRoutes.notifications),
            icon: const Icon(Icons.notifications_none_rounded),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: MoreMenu(
        name: name,
        photo: user?.photoURL,
        info: [
          profile?.branch,
          profile?.currentSemester,
        ].whereType<String>().where((s) => s.trim().isNotEmpty).join('  ·  '),
        simulatorKey: _simulatorKey,
        collegeZoneKey: _collegeZoneKey,
        settingsKey: _settingsKey,
        backup: ref.watch(settingsProvider.select((s) => s.lastBackupDate)),
        admin: ref.watch(adminAccessProvider).valueOrNull == true,
        onReward: ref.watch(adFreeProvider) ? null : _showRewardedAd,
        onLogout: user == null ? null : logout,
        loggingOut: loggingOut,
        open: (route) {
          if (route == AppRoutes.analytics) {
            _navigateWithInterstitial(route, 'analytics');
          } else if (route == AppRoutes.bunkSimulator) {
            _navigateWithInterstitial(route, 'bunk_simulator');
          } else {
            context.push(route);
          }
        },
      ),
    );
  }
}

class MoreMenu extends StatelessWidget {
  const MoreMenu({
    super.key,
    required this.name,
    required this.info,
    required this.open,
    this.photo,
    this.backup,
    this.simulatorKey,
    this.collegeZoneKey,
    this.settingsKey,
    this.admin = false,
    this.onLogout,
    this.onReward,
    this.loggingOut = false,
    this.banner = true,
  });
  final String name, info;
  final String? photo;
  final DateTime? backup;
  final ValueChanged<String> open;
  final GlobalKey? simulatorKey, collegeZoneKey, settingsKey;
  final bool admin, loggingOut, banner;
  final VoidCallback? onLogout, onReward;
  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context), c = t.colorScheme;
    final clean = name.trim().isEmpty ? 'Student' : name.trim();
    final url = photo?.trim() ?? '';
    Widget hint(GlobalKey? key, String text, Widget child) => key == null
        ? child
        : Showcase(key: key, description: text, child: child);
    Widget tile(
      IconData icon,
      String label,
      String path, {
      String? subtitle,
      VoidCallback? action,
    }) => ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
      leading: Icon(icon, color: c.primary),
      title: Text(
        label,
        style: t.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
      ),
      subtitle: subtitle == null
          ? null
          : Text(
              subtitle,
              style: t.textTheme.bodySmall?.copyWith(color: c.onSurfaceVariant),
            ),
      trailing: Icon(
        Icons.chevron_right_rounded,
        color: c.onSurfaceVariant,
        size: 21,
      ),
      onTap: action ?? () => open(path),
    );
    Widget group(String title, List<Widget> children) => Padding(
      padding: const EdgeInsets.only(top: 21),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: t.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 10),
          Material(
            borderRadius: BorderRadius.circular(AppRadius.card),
            clipBehavior: Clip.antiAlias,
            color: t.cardTheme.color,
            child: Column(
              children: [
                for (int i = 0; i < children.length; i++) ...[
                  if (i > 0)
                    Divider(
                      indent: 54,
                      endIndent: 14,
                      height: 1,
                      color: c.outlineVariant.withValues(alpha: .55),
                    ),
                  children[i],
                ],
              ],
            ),
          ),
        ],
      ),
    );
    Widget shortcut(IconData icon, String title, String path, Color accent) =>
        Material(
          color: t.cardTheme.color ?? c.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.card),
            side: BorderSide(color: c.outlineVariant.withValues(alpha: .55)),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => open(path),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Icon(icon, size: 27, color: accent),
                      Icon(
                        Icons.north_east_rounded,
                        size: 16,
                        color: c.onSurfaceVariant,
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Text(
                    title,
                    style: t.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Material(
            clipBehavior: Clip.antiAlias,
            borderRadius: BorderRadius.circular(24),
            child: SceneCard(
              scene: CardScene.alpine,
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    AppColors.heroGradientStart,
                    AppColors.heroGradientEnd,
                  ],
                ),
              ),
              child: InkWell(
                onTap: () => open(AppRoutes.profile),
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Row(
                    children: [
                      CircleAvatar(
                        radius: 27,
                        foregroundImage: url.isEmpty ? null : NetworkImage(url),
                        onForegroundImageError: url.isEmpty ? null : (_, __) {},
                        backgroundColor: const Color(0xffd8e4ff),
                        child: Text(
                          clean.characters.first.toUpperCase(),
                          style: const TextStyle(
                            fontSize: 23,
                            fontWeight: FontWeight.w800,
                            color: AppColors.heroGradientStart,
                          ),
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              clean,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: t.textTheme.titleLarge?.copyWith(
                                color: Colors.white,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            if (info.isNotEmpty)
                              Text(
                                info,
                                style: t.textTheme.bodySmall?.copyWith(
                                  color: const Color(0xffdae5ff),
                                ),
                              ),
                            const SizedBox(height: 6),
                            Text(
                              'View profile',
                              style: t.textTheme.labelLarge?.copyWith(
                                color: const Color(0xffdce7ff),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Icon(
                        Icons.chevron_right_rounded,
                        color: Colors.white,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 14),
          TweenAnimationBuilder<double>(
            duration: MediaQuery.disableAnimationsOf(context)
                ? Duration.zero
                : AppDurations.medium,
            tween: Tween(begin: 0, end: 1),
            curve: Curves.easeOutCubic,
            builder: (_, v, child) => Transform.translate(
              offset: Offset(0, 10 * (1 - v)),
              child: child,
            ),
            child: Row(
              children: [
                Expanded(
                  child: shortcut(
                    AppIcons.calendar,
                    'Calendar',
                    AppRoutes.calendar,
                    c.primary,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: shortcut(
                    AppIcons.analytics,
                    'Analytics',
                    AppRoutes.analytics,
                    c.primary,
                  ),
                ),
              ],
            ),
          ),
          group('Attendance tools', [
            hint(
              simulatorKey,
              'Check how planned absences affect your attendance.',
              tile(
                Icons.insights_rounded,
                'Bunk simulator',
                AppRoutes.bunkSimulator,
                subtitle: 'Predict attendance and plan leave',
              ),
            ),
            hint(
              collegeZoneKey,
              'Browse or request ready-made college timetables.',
              tile(
                Icons.document_scanner_outlined,
                'College Zone',
                AppRoutes.collegeZone,
                subtitle: 'Browse or request a timetable',
              ),
            ),
          ]),
          group('Preferences', [
            hint(
              settingsKey,
              'Manage your account, appearance and backups.',
              tile(
                AppIcons.settings,
                'Settings',
                AppRoutes.settings,
                subtitle: backup == null
                    ? 'Appearance, backup and more'
                    : 'Last backup · ${DateFormat('d MMM yyyy').format(backup!.toLocal())}',
              ),
            ),
            tile(
              Icons.notifications_active_outlined,
              'Notification settings',
              AppRoutes.notificationManager,
            ),
          ]),
          group('Help & feedback', [
            tile(Icons.forum_outlined, 'Support', AppRoutes.userSupport),
            tile(
              Icons.rate_review_outlined,
              'Send feedback',
              AppRoutes.feedback,
            ),
          ]),
          if (admin)
            group('Administration', [
              tile(
                Icons.people_outline,
                'Registered users',
                AppRoutes.adminUsers,
              ),
              tile(
                Icons.chat_outlined,
                'Support chats & requests',
                AppRoutes.adminRequests,
              ),
              tile(
                Icons.feedback_outlined,
                'User feedback',
                AppRoutes.adminFeedbacks,
              ),
              tile(
                Icons.campaign_outlined,
                'Notification center',
                AppRoutes.adminReminders,
              ),
            ]),
          if (onReward != null)
            group('Ad-free access', [
              tile(
                Icons.play_circle_outline,
                'Remove ads for 24 hours',
                '',
                subtitle: 'Watch a short video ad',
                action: onReward,
              ),
            ]),
          if (onLogout != null)
            Padding(
              padding: const EdgeInsets.only(top: 22),
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: c.error,
                  minimumSize: const Size.fromHeight(48),
                  side: BorderSide(color: c.error.withValues(alpha: .35)),
                ),
                onPressed: loggingOut ? null : onLogout,
                icon: const Icon(Icons.logout_rounded, size: 18),
                label: Text(loggingOut ? 'Signing out…' : 'Log out'),
              ),
            ),
          if (banner) const BannerAdWidget(),
        ],
      ),
    );
  }
}

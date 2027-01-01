import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/widgets/app_dialog.dart';
import '../../../core/widgets/account_widgets.dart';
import '../../../navigation/app_routes.dart';
import '../../auth/providers/auth_provider.dart';
import '../../auth/services/account_deletion_service.dart';
import '../../../services/preferences_service.dart';
import '../../college/data/college_data.dart';
import '../../college/utils/sati_email_parser.dart';
import '../../college/widgets/sati_zone_badge.dart';
import '../providers/active_profile_provider.dart';
import '../../settings/providers/settings_provider.dart';
import '../../settings/providers/semester_provider.dart';
import '../../backup/providers/backup_provider.dart';

class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});
  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  bool busy = false;

  Future<bool> confirm(String title, String detail) async =>
      await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: appDialogTitle(
            c,
            icon: Icons.logout_rounded,
            title: title,
            destructive: true,
          ),
          content: Text(detail),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('Sign out'),
            ),
          ],
        ),
      ) ??
      false;

  Future<void> logout() async {
    if (busy ||
        !await confirm(
          'Sign out of Attendify?',
          'Attendify will try to save a local backup first.',
        ) ||
        !mounted) {
      return;
    }
    setState(() => busy = true);
    try {
      final ok = await ref
          .read(backupControllerProvider.notifier)
          .createAutoBackup();
      if (!mounted) {
        return;
      }
      if (!ok &&
          !await confirm(
            'Backup failed',
            'Sign out without a new local backup?',
          )) {
        return;
      }
      if (mounted) {
        await ref.read(authProvider).signOut();
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Sign-out failed. Try again.')),
        );
      }
    } finally {
      if (mounted) {
        setState(() => busy = false);
      }
    }
  }

  Future<void> deleteAccount() async {
    if (busy) return;
    final auth = ref.read(authProvider);
    String? password;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (c) {
        var typed = '';
        return StatefulBuilder(
          builder: (c, setDialogState) => AlertDialog(
            title: appDialogTitle(
              c,
              icon: Icons.delete_forever_rounded,
              title: 'Delete account permanently?',
              destructive: true,
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'This deletes your cloud backup, feedback, timetable '
                  'requests and account, and removes Attendify data from '
                  'this device. Exported backup files you saved elsewhere '
                  'are not deleted. This cannot be undone.',
                ),
                const SizedBox(height: 12),
                if (auth.usesPasswordProvider)
                  TextField(
                    obscureText: true,
                    decoration: const InputDecoration(
                      labelText: 'Confirm your password',
                    ),
                    onChanged: (value) {
                      password = value;
                      setDialogState(() {});
                    },
                  )
                else
                  TextField(
                    decoration: const InputDecoration(
                      labelText: 'Type DELETE to confirm',
                    ),
                    onChanged: (value) => setDialogState(() => typed = value),
                  ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(c, false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed:
                    (auth.usesPasswordProvider
                        ? (password?.isNotEmpty ?? false)
                        : typed == 'DELETE')
                    ? () => Navigator.pop(c, true)
                    : null,
                child: const Text('Delete account'),
              ),
            ],
          ),
        );
      },
    );
    if (confirmed != true || !mounted) return;
    setState(() => busy = true);
    try {
      final reauthed = await auth.reauthenticate(password: password);
      if (!reauthed) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Confirmation cancelled. Account not deleted.'),
            ),
          );
        }
        return;
      }
      final result = await AccountDeletionService(
        tokenProvider: auth.freshIdToken,
      ).deleteAccount();
      if (!mounted) return;
      switch (result.outcome) {
        case AccountDeletionOutcome.deleted:
          // Wipe this account's local store during the session switch.
          final raw = PreferencesService.instance.prefs;
          final storeName = raw.getString('session_store');
          if (storeName != null) {
            await raw.setString('pending_local_wipe', storeName);
          }
          await auth.signOut();
        case AccountDeletionOutcome.reauthRequired:
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Please confirm again to delete your account.'),
            ),
          );
        case AccountDeletionOutcome.forbidden:
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('This account cannot be deleted from the app.'),
            ),
          );
        case AccountDeletionOutcome.failed:
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Deletion failed. Nothing was removed; try again.'),
            ),
          );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Deletion failed. Nothing was removed; try again.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _selectBranch(String? currentBranch) async {
    if (busy) return;
    final customBranches = ref
        .read(settingsProvider.notifier)
        .getCustomBranches();
    final selected = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (_) => _BranchPickerSheet(
        selectedBranch: currentBranch,
        customBranches: customBranches,
      ),
    );
    if (selected == null || !mounted || selected == currentBranch) return;
    setState(() => busy = true);
    try {
      final isCustom = !CollegeData.branches.any(
        (b) => b.toLowerCase() == selected.toLowerCase(),
      );
      if (isCustom) {
        await ref.read(settingsProvider.notifier).addCustomBranch(selected);
      }
      await ref.read(settingsProvider.notifier).updateProfile(branch: selected);
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Branch updated to $selected')));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not update branch. Try again.')),
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authStateProvider);
    final user = auth.valueOrNull;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Profile'),
        actions: [
          IconButton(
            tooltip: 'Settings',
            onPressed: busy ? null : () => context.push(AppRoutes.settings),
            icon: const Icon(Icons.settings_outlined),
          ),
        ],
      ),
      body: auth.hasError
          ? Center(
              child: TextButton(
                onPressed: () => ref.invalidate(authStateProvider),
                child: const Text('Retry account'),
              ),
            )
          : user == null
          ? Center(
              child: auth.isLoading
                  ? const CircularProgressIndicator()
                  : FilledButton(
                      onPressed: () => context.go(AppRoutes.login),
                      child: const Text('Sign in'),
                    ),
            )
          : ref
                .watch(activeProfileStreamProvider)
                .when(
                  loading: () =>
                      const Center(child: CircularProgressIndicator()),
                  error: (_, __) => Center(
                    child: TextButton(
                      onPressed: () =>
                          ref.invalidate(activeProfileStreamProvider),
                      child: const Text('Retry profile'),
                    ),
                  ),
                  data: (profile) {
                    final name = profile.name.trim().isEmpty
                        ? user.displayName ?? 'Student'
                        : profile.name.trim();
                    final semester = ref.watch(semesterStateProvider);
                    final photo = user.photoURL;
                    final fallback = Center(
                      child: Text(
                        name.isEmpty
                            ? '?'
                            : name.characters.first.toUpperCase(),
                        style: const TextStyle(
                          color: AppColors.heroGradientStart,
                          fontSize: 26,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    );
                    return ListView(
                      padding: const EdgeInsets.fromLTRB(16, 6, 16, 40),
                      children: [
                        AccountBanner(
                          scene: CardScene.orbit,
                          label: 'Student profile',
                          title: name,
                          detail: user.email ?? 'Signed in',
                          leading: CircleAvatar(
                            radius: 29,
                            backgroundColor: const Color(0xffd8e4ff),
                            child: photo == null
                                ? fallback
                                : ClipOval(
                                    child: Image.network(
                                      photo,
                                      width: 58,
                                      height: 58,
                                      cacheWidth: 174,
                                      fit: BoxFit.cover,
                                      errorBuilder: (_, __, ___) => fallback,
                                    ),
                                  ),
                          ),
                          action: IconButton(
                            tooltip: 'Edit profile',
                            onPressed: busy
                                ? null
                                : () => showDialog<void>(
                                    context: context,
                                    barrierDismissible: false,
                                    builder: (_) =>
                                        _EditProfile(name, profile.branch),
                                  ),
                            icon: const Icon(
                              Icons.edit_outlined,
                              color: Colors.white,
                            ),
                          ),
                        ),
                        if (profile.isCollegeEmail ||
                            SatiEmailParser.isCollegeEmail(user.email)) ...[
                          const SizedBox(height: 10),
                          const Align(
                            alignment: Alignment.centerLeft,
                            child: SatiZoneBadge(),
                          ),
                        ],
                        AccountSection('Academics', [
                          ListTile(
                            leading: const Icon(Icons.school_outlined),
                            title: const Text('Branch'),
                            subtitle: Text(
                              profile.branch?.isNotEmpty == true
                                  ? profile.branch!
                                  : 'Not set',
                            ),
                            trailing: const Icon(Icons.chevron_right),
                            onTap: busy
                                ? null
                                : () => _selectBranch(profile.branch),
                          ),
                          ListTile(
                            leading: const Icon(Icons.calendar_month_outlined),
                            title: const Text('Semester'),
                            subtitle: Text(
                              semester?.name ?? 'Set up a semester',
                            ),
                            trailing: const Icon(Icons.chevron_right),
                            onTap: () => context.push(AppRoutes.settings),
                          ),
                          ListTile(
                            leading: const Icon(Icons.track_changes),
                            title: const Text('Attendance goal'),
                            subtitle: Text(
                              '${NumberFormat("0.##").format(profile.defaultGoalPercentage)}% overall',
                            ),
                            trailing: const Icon(Icons.chevron_right),
                            onTap: () => context.push(AppRoutes.settings),
                          ),
                        ]),
                        AccountSection('Account', [
                          ListTile(
                            leading: Icon(
                              user.emailVerified
                                  ? Icons.verified_outlined
                                  : Icons.mail_outline,
                              color: user.emailVerified
                                  ? (Theme.of(context).brightness ==
                                            Brightness.dark
                                        ? AppColors.presentDark
                                        : AppColors.present)
                                  : null,
                            ),
                            title: const Text('Email status'),
                            subtitle: Text(
                              user.email == null
                                  ? 'No email linked'
                                  : user.emailVerified
                                  ? 'Verified'
                                  : 'Not verified',
                            ),
                            trailing: user.emailVerified
                                ? Icon(
                                    Icons.check_circle_rounded,
                                    size: 18,
                                    color:
                                        Theme.of(context).brightness ==
                                            Brightness.dark
                                        ? AppColors.presentDark
                                        : AppColors.present,
                                  )
                                : null,
                          ),
                          ListTile(
                            leading: const Icon(
                              Icons.notifications_none_rounded,
                            ),
                            title: const Text('Notification preferences'),
                            onTap: () =>
                                context.push(AppRoutes.notificationManager),
                            trailing: const Icon(Icons.chevron_right),
                          ),
                        ]),
                        const SizedBox(height: 22),
                        OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: Theme.of(
                              context,
                            ).colorScheme.error,
                            minimumSize: const Size.fromHeight(48),
                            side: BorderSide(
                              color: Theme.of(
                                context,
                              ).colorScheme.error.withValues(alpha: .35),
                            ),
                          ),
                          onPressed: busy ? null : logout,
                          icon: const Icon(Icons.logout_rounded, size: 18),
                          label: Text(busy ? 'Signing out…' : 'Sign out'),
                        ),
                        const SizedBox(height: 12),
                        TextButton.icon(
                          style: TextButton.styleFrom(
                            foregroundColor: Theme.of(
                              context,
                            ).colorScheme.error,
                            minimumSize: const Size.fromHeight(48),
                          ),
                          onPressed: busy ? null : deleteAccount,
                          icon: const Icon(
                            Icons.delete_forever_rounded,
                            size: 18,
                          ),
                          label: const Text('Delete account'),
                        ),
                      ],
                    );
                  },
                ),
    );
  }
}

class _EditProfile extends ConsumerStatefulWidget {
  const _EditProfile(this.name, this.branch);
  final String name;
  final String? branch;
  @override
  ConsumerState<_EditProfile> createState() => _EditProfileState();
}

class _EditProfileState extends ConsumerState<_EditProfile> {
  late final name = TextEditingController(text: widget.name);
  late String? branch = widget.branch;
  String? error;
  bool busy = false;
  @override
  void dispose() {
    name.dispose();
    super.dispose();
  }

  Future<void> save() async {
    if (busy) {
      return;
    }
    if (name.text.trim().isEmpty) {
      setState(() => error = 'Enter your name.');
      return;
    }
    setState(() => busy = true);
    try {
      await ref
          .read(settingsProvider.notifier)
          .updateProfile(name: name.text.trim(), branch: branch);
      if (mounted) {
        Navigator.pop(context);
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          busy = false;
          error = 'Could not save. Try again.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final c = t.colorScheme;
    return AlertDialog(
      scrollable: true,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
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
              Icons.edit_outlined,
              color: c.onPrimaryContainer,
              size: 22,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              'Edit profile',
              style: t.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            enabled: !busy,
            controller: name,
            textCapitalization: TextCapitalization.words,
            decoration: InputDecoration(
              labelText: 'Full name',
              errorText: error,
            ),
          ),
          const SizedBox(height: 16),
          InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: busy
                ? null
                : () async {
                    final picked = await showModalBottomSheet<String>(
                      context: context,
                      isScrollControlled: true,
                      showDragHandle: true,
                      useSafeArea: true,
                      builder: (_) =>
                          _BranchPickerSheet(selectedBranch: branch),
                    );
                    if (picked != null && mounted) {
                      setState(() => branch = picked);
                    }
                  },
            child: InputDecorator(
              decoration: const InputDecoration(
                labelText: 'Branch',
                prefixIcon: Icon(Icons.school_outlined),
                suffixIcon: Icon(Icons.search_rounded),
              ),
              child: Text(
                branch?.isNotEmpty == true ? branch! : 'Select branch',
                overflow: TextOverflow.ellipsis,
                style: branch?.isNotEmpty == true
                    ? null
                    : TextStyle(color: c.onSurfaceVariant),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            'Manage your active semester in Settings.',
            style: t.textTheme.bodySmall?.copyWith(color: c.onSurfaceVariant),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: busy ? null : () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: busy ? null : save,
          child: Text(busy ? 'Saving…' : 'Save'),
        ),
      ],
    );
  }
}

class _BranchPickerSheet extends StatefulWidget {
  const _BranchPickerSheet({
    this.selectedBranch,
    this.customBranches = const [],
  });
  final String? selectedBranch;
  final List<String> customBranches;

  @override
  State<_BranchPickerSheet> createState() => _BranchPickerSheetState();
}

class _BranchPickerSheetState extends State<_BranchPickerSheet> {
  final _searchController = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final allBranches = <String>{
      ...CollegeData.branches,
      ...widget.customBranches,
      if (widget.selectedBranch != null &&
          widget.selectedBranch!.trim().isNotEmpty)
        widget.selectedBranch!.trim(),
    }.toList();

    final normalized = _query.trim().toLowerCase();
    final filtered = normalized.isEmpty
        ? allBranches
        : allBranches
              .where((b) => b.toLowerCase().contains(normalized))
              .toList();

    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final viewInsets = MediaQuery.viewInsetsOf(context);

    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + viewInsets.bottom),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.72,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Select Branch', style: theme.textTheme.titleLarge),
            const SizedBox(height: 12),
            TextField(
              controller: _searchController,
              autofocus: false,
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: 'Search engineering branch…',
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: _query.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Clear search',
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () {
                          _searchController.clear();
                          setState(() => _query = '');
                        },
                      ),
              ),
              onChanged: (value) => setState(() => _query = value),
            ),
            const SizedBox(height: 12),
            Flexible(
              child: filtered.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.symmetric(vertical: 28),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'No matching branches found.',
                            textAlign: TextAlign.center,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                          if (_query.trim().isNotEmpty) ...[
                            const SizedBox(height: 12),
                            FilledButton.tonalIcon(
                              onPressed: () =>
                                  Navigator.pop(context, _query.trim()),
                              icon: const Icon(Icons.add_rounded),
                              label: Text('Create "${_query.trim()}"'),
                            ),
                          ],
                        ],
                      ),
                    )
                  : ListView.separated(
                      shrinkWrap: true,
                      itemCount: filtered.length,
                      separatorBuilder: (_, __) => const Divider(height: 1),
                      itemBuilder: (context, index) {
                        final branch = filtered[index];
                        final selected = branch == widget.selectedBranch;
                        return ListTile(
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          leading: Icon(
                            selected
                                ? Icons.check_circle_rounded
                                : Icons.school_outlined,
                            color: selected
                                ? colors.primary
                                : colors.onSurfaceVariant,
                          ),
                          title: Text(
                            branch,
                            style: theme.textTheme.bodyLarge?.copyWith(
                              fontWeight: selected
                                  ? FontWeight.w700
                                  : FontWeight.normal,
                              color: selected ? colors.primary : null,
                            ),
                          ),
                          onTap: () => Navigator.pop(context, branch),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

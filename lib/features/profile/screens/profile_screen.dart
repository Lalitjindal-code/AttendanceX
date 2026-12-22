import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import '../../../core/widgets/account_widgets.dart';
import '../../../navigation/app_routes.dart';
import '../../auth/providers/auth_provider.dart';
import '../../college/data/college_data.dart';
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
          builder: (c) =>
              AlertDialog(title: Text(title), content: Text(detail), actions: [
                TextButton(
                    onPressed: () => Navigator.pop(c),
                    child: const Text('Cancel')),
                FilledButton(
                    onPressed: () => Navigator.pop(c, true),
                    child: const Text('Sign out'))
              ])) ??
      false;

  Future<void> logout() async {
    if (busy ||
        !await confirm('Sign out of Attendify?',
            'Attendify will try to save a local backup first.') ||
        !mounted) {
      return;
    }
    setState(() => busy = true);
    try {
      final ok =
          await ref.read(backupControllerProvider.notifier).createAutoBackup();
      if (!mounted) {
        return;
      }
      if (!ok &&
          !await confirm(
              'Backup failed', 'Sign out without a new local backup?')) {
        return;
      }
      if (mounted) {
        await ref.read(authProvider).signOut();
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Sign-out failed. Try again.')));
      }
    } finally {
      if (mounted) {
        setState(() => busy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authStateProvider);
    final user = auth.valueOrNull;
    return Scaffold(
        appBar: AppBar(title: const Text('Profile'), actions: [
          IconButton(
              tooltip: 'Settings',
              onPressed: busy ? null : () => context.push(AppRoutes.settings),
              icon: const Icon(Icons.settings_outlined))
        ]),
        body: auth.hasError
            ? Center(
                child: TextButton(
                    onPressed: () => ref.invalidate(authStateProvider),
                    child: const Text('Retry account')))
            : user == null
                ? Center(
                    child: auth.isLoading
                        ? const CircularProgressIndicator()
                        : FilledButton(
                            onPressed: () => context.go(AppRoutes.login),
                            child: const Text('Sign in')))
                : ref.watch(activeProfileStreamProvider).when(
                    loading: () =>
                        const Center(child: CircularProgressIndicator()),
                    error: (_, __) => Center(
                        child: TextButton(
                            onPressed: () =>
                                ref.invalidate(activeProfileStreamProvider),
                            child: const Text('Retry profile'))),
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
                                  color: Color(0xff162858),
                                  fontSize: 26,
                                  fontWeight: FontWeight.bold)));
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
                                    backgroundColor: const Color(0xff85f4dc),
                                    child: photo == null
                                        ? fallback
                                        : ClipOval(
                                            child: Image.network(photo,
                                                width: 58,
                                                height: 58,
                                                cacheWidth: 174,
                                                fit: BoxFit.cover,
                                                errorBuilder: (_, __, ___) =>
                                                    fallback))),
                                action: IconButton(
                                    tooltip: 'Edit profile',
                                    onPressed: busy
                                        ? null
                                        : () => showDialog<void>(
                                            context: context,
                                            barrierDismissible: false,
                                            builder: (_) => _EditProfile(
                                                name, profile.branch)),
                                    icon: const Icon(Icons.edit_outlined,
                                        color: Colors.white))),
                            AccountSection('Academics', [
                              ListTile(
                                  leading: const Icon(Icons.school_outlined),
                                  title: const Text('Branch'),
                                  subtitle: Text(
                                      profile.branch?.isNotEmpty == true
                                          ? profile.branch!
                                          : 'Not set')),
                              ListTile(
                                  leading:
                                      const Icon(Icons.calendar_month_outlined),
                                  title: const Text('Semester'),
                                  subtitle: Text(
                                      semester?.name ?? 'Set up a semester'),
                                  trailing: const Icon(Icons.chevron_right),
                                  onTap: () =>
                                      context.push(AppRoutes.settings)),
                              ListTile(
                                  leading: const Icon(Icons.track_changes),
                                  title: const Text('Attendance goal'),
                                  subtitle: Text(
                                      '${NumberFormat("0.##").format(profile.defaultGoalPercentage)}% overall'),
                                  trailing: const Icon(Icons.chevron_right),
                                  onTap: () => context.push(AppRoutes.settings))
                            ]),
                            AccountSection('Account', [
                              ListTile(
                                  leading: Icon(user.emailVerified
                                      ? Icons.verified_outlined
                                      : Icons.mail_outline),
                                  title: const Text('Email status'),
                                  subtitle: Text(user.email == null
                                      ? 'No email linked'
                                      : user.emailVerified
                                          ? 'Verified'
                                          : 'Not verified')),
                              ListTile(
                                  leading: const Icon(
                                      Icons.notifications_none_rounded),
                                  title: const Text('Notification preferences'),
                                  onTap: () => context
                                      .push(AppRoutes.notificationManager),
                                  trailing: const Icon(Icons.chevron_right)),
                              ExpansionTile(
                                  leading: const Icon(Icons.fingerprint),
                                  title: Text('Account ID',
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleSmall),
                                  children: [
                                    Padding(
                                        padding: const EdgeInsets.all(16),
                                        child: SelectableText(user.uid))
                                  ])
                            ]),
                            const SizedBox(height: 22),
                            OutlinedButton.icon(
                                onPressed: busy ? null : logout,
                                icon: const Icon(Icons.logout),
                                label: Text(busy ? 'Signing out…' : 'Sign out',
                                    style:
                                        const TextStyle(fontFamily: 'Inter')))
                          ]);
                    }));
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
  Widget build(BuildContext context) => AlertDialog(
          scrollable: true,
          title: const Text('Edit profile'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(
                enabled: !busy,
                controller: name,
                textCapitalization: TextCapitalization.words,
                decoration:
                    InputDecoration(labelText: 'Full name', errorText: error)),
            const SizedBox(height: 16),
            DropdownButtonFormField<String>(
              isExpanded: true,
              initialValue: branch,
              decoration: const InputDecoration(labelText: 'Branch'),
              items: [
                for (final b in {
                  ...CollegeData.branches,
                  if (branch != null) branch!
                })
                  DropdownMenuItem(
                      value: b, child: Text(b, overflow: TextOverflow.ellipsis))
              ],
              onChanged: busy ? null : (b) => setState(() => branch = b),
            ),
            const SizedBox(height: 12),
            const Text('Manage your active semester in Settings.')
          ]),
          actions: [
            TextButton(
                onPressed: busy ? null : () => Navigator.pop(context),
                child: const Text('Cancel')),
            FilledButton(
                onPressed: busy ? null : save,
                child: Text(busy ? 'Saving…' : 'Save'))
          ]);
}

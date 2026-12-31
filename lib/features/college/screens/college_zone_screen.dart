import 'dart:async' show unawaited;
import '../../../core/widgets/app_dialog.dart';
import '../../../core/widgets/account_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/constants/app_spacing.dart';
import '../data/college_data.dart';
import '../../../scripts/import_aids_1st_sem.dart';
import '../../../scripts/aiads_3rd_sem_script.dart';
import '../../../scripts/cse_blockchain_1st_sem_script.dart';
import '../../settings/providers/semester_provider.dart';
import '../../../navigation/app_routes.dart';

class CollegeZoneScreen extends ConsumerStatefulWidget {
  const CollegeZoneScreen({super.key});

  @override
  ConsumerState<CollegeZoneScreen> createState() => _CollegeZoneScreenState();
}

class _CollegeZoneScreenState extends ConsumerState<CollegeZoneScreen> {
  int? _selectedSemester;

  bool _isAvailable(int? sem, String branch) {
    if (sem == 1 && branch == 'AIADS') return true;
    if (sem == 3 && branch == 'AIADS') return true;
    if (sem == 1 && branch == 'BCT (Blockchain Technology)') return true;
    return false;
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _selectedSemester == null,
      onPopInvokedWithResult: (popped, _) {
        if (!popped && _selectedSemester != null) {
          setState(() => _selectedSemester = null);
        }
      },
      child: Scaffold(
        appBar: AppBar(
          backgroundColor: Theme.of(context).colorScheme.surface,
          surfaceTintColor: Colors.transparent,
          iconTheme: IconThemeData(
            color: Theme.of(context).colorScheme.onSurface,
          ),
          title: Text(
            _selectedSemester == null ? 'Select Semester' : 'Select Branch',
            style: TextStyle(
              color: Theme.of(context).colorScheme.onSurface,
              fontWeight: FontWeight.bold,
            ),
          ),
          leading: _selectedSemester != null
              ? IconButton(
                  tooltip: 'Back',
                  icon: Icon(
                    Icons.arrow_back,
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                  onPressed: () => setState(() => _selectedSemester = null),
                )
              : IconButton(
                  tooltip: 'Close',
                  icon: Icon(
                    Icons.close,
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                  onPressed: () => context.pop(),
                ),
        ),
        body: AnimatedSwitcher(
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 220),
          child: KeyedSubtree(
            key: ValueKey(_selectedSemester),
            child: _selectedSemester == null
                ? _buildSemesterList()
                : _buildBranchList(),
          ),
        ),
      ),
    );
  }

  Widget _buildSemesterList() {
    final t = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const AccountBanner(
          scene: CardScene.campus,
          label: 'College zone',
          title: 'Choose a semester',
          detail: 'Find a timetable for your branch or request one.',
          leading: Icon(Icons.school_outlined, color: Colors.white),
        ),
        const SizedBox(height: 16),
        LayoutBuilder(
          builder: (context, box) {
            final columns = box.maxWidth > 600
                ? 3
                : box.maxWidth < 300 ||
                      MediaQuery.textScalerOf(context).scale(14) > 20
                ? 1
                : 2;
            return Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                for (final sem in CollegeData.semesters)
                  SizedBox(
                    width: (box.maxWidth - 12 * (columns - 1)) / columns,
                    child: Material(
                      color: t.brightness == Brightness.light
                          ? t.colorScheme.surface
                          : t.colorScheme.surfaceContainerLow,
                      borderRadius: BorderRadius.circular(20),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: () => setState(() => _selectedSemester = sem),
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                sem.toString().padLeft(2, '0'),
                                style: t.textTheme.headlineSmall?.copyWith(
                                  color: t.colorScheme.primary,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      'Semester $sem',
                                      style: t.textTheme.titleSmall,
                                    ),
                                  ),
                                  const Icon(Icons.chevron_right, size: 18),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }

  Widget _buildBranchList() {
    return ListView.builder(
      padding: const EdgeInsets.all(AppSpacing.md),
      itemCount: CollegeData.branches.length + 1,
      itemBuilder: (context, index) {
        if (index == 0) {
          return Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: AccountBanner(
              scene: CardScene.campus,
              label: 'Semester $_selectedSemester',
              title: 'Choose your branch',
              detail: 'Available timetables can replace the active schedule.',
            ),
          );
        }
        final branch = CollegeData.branches[index - 1];
        final available = _isAvailable(_selectedSemester, branch);
        final t = Theme.of(context);
        final c = t.colorScheme;

        return Card(
          elevation: 0,
          color: t.brightness == Brightness.light
              ? c.surface
              : c.surfaceContainerLow,
          margin: const EdgeInsets.only(bottom: AppSpacing.sm),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(color: c.outlineVariant.withValues(alpha: .55)),
          ),
          clipBehavior: Clip.antiAlias,
          child: ListTile(
            contentPadding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.lg,
              vertical: AppSpacing.xs,
            ),
            title: Text(
              branch,
              style: t.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            subtitle: Text(
              available ? 'Timetable ready to import' : 'Request a timetable',
              style: t.textTheme.bodySmall?.copyWith(color: c.onSurfaceVariant),
            ),
            trailing: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: available
                    ? c.primaryContainer
                    : c.surfaceContainerHighest.withValues(alpha: .65),
                borderRadius: BorderRadius.circular(999),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    available
                        ? Icons.download_rounded
                        : Icons.add_photo_alternate_outlined,
                    size: 15,
                    color: available
                        ? c.onPrimaryContainer
                        : c.onSurfaceVariant,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    available ? 'Ready' : 'Request',
                    style: t.textTheme.labelSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: available
                          ? c.onPrimaryContainer
                          : c.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            onTap: () async {
              if (available) {
                final active = ref.read(semesterStateProvider);
                final approved = await showDialog<bool>(
                  context: context,
                  builder: (c) => AlertDialog(
                    scrollable: true,
                    title: appDialogTitle(
                      c,
                      icon: Icons.download_rounded,
                      title: 'Import timetable?',
                    ),
                    content: Text(
                      'Semester $_selectedSemester · $branch\n\nThis replaces all weekly classes in ${active?.name ?? "your active semester"} and updates its name and start date. Create a backup first if you need the old schedule.',
                    ),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(c, false),
                        child: const Text('Cancel'),
                      ),
                      FilledButton(
                        onPressed: () => Navigator.pop(c, true),
                        child: const Text('Import'),
                      ),
                    ],
                  ),
                );
                if (approved != true ||
                    !context.mounted ||
                    ref.read(semesterStateProvider)?.id != active?.id) {
                  return;
                }
                try {
                  unawaited(
                    showDialog<void>(
                      context: context,
                      barrierDismissible: false,
                      builder: (context) => const PopScope(
                        canPop: false,
                        child: Center(child: CircularProgressIndicator()),
                      ),
                    ),
                  );

                  final semOrdinal = switch (_selectedSemester) {
                    1 => '1st',
                    2 => '2nd',
                    3 => '3rd',
                    _ => '${_selectedSemester}th',
                  };
                  // Run the timetable script first: if it fails, the
                  // semester keeps its old name/start date instead of
                  // being renamed over the old schedule.
                  if (_selectedSemester == 1 && branch == 'AIADS') {
                    await ImportAids1stSem.run();
                  } else if (_selectedSemester == 3 && branch == 'AIADS') {
                    await ImportTimetableAiads3rdSem.run();
                  } else if (_selectedSemester == 1 &&
                      branch == 'BCT (Blockchain Technology)') {
                    await ImportTimetableCseBlockchain1stSem.run();
                  }

                  await ref
                      .read(semesterStateProvider.notifier)
                      .updateSemester(
                        'B.Tech $branch $semOrdinal Sem',
                        _selectedSemester == 3
                            ? DateTime(2026, 7, 13)
                            : DateTime(2026, 8, 17),
                      );

                  if (context.mounted) {
                    Navigator.of(context, rootNavigator: true).pop();
                    context.go(AppRoutes.dashboard); // or show success toast
                  }
                } catch (_) {
                  if (context.mounted) {
                    Navigator.of(context, rootNavigator: true).pop();
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text(
                          'Import failed. Check your active semester and schedule.',
                        ),
                      ),
                    );
                  }
                }
              } else {
                _showComingSoonDialog(branch);
              }
            },
          ),
        );
      },
    );
  }

  void _showComingSoonDialog(String branch) {
    final t = Theme.of(context);
    final c = t.colorScheme;
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: appDialogTitle(
          context,
          icon: Icons.add_photo_alternate_outlined,
          title: 'Request timetable',
        ),
        content: Text(
          'Timetable for Semester $_selectedSemester · $branch is not uploaded yet. Check back later!',
          style: t.textTheme.bodyMedium?.copyWith(color: c.onSurfaceVariant),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              Navigator.pop(context); // Close dialog
              context.push(
                AppRoutes.requestTimetable,
                extra: {
                  'branch': branch,
                  'semester': _selectedSemester.toString(),
                },
              );
            },
            child: const Text('Upload Timetable'),
          ),
        ],
      ),
    );
  }
}

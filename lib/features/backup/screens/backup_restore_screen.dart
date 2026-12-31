import '../../../core/widgets/app_dialog.dart';
import '../../../core/widgets/account_widgets.dart';
import 'dart:io';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:file_picker/file_picker.dart';
import 'package:intl/intl.dart';
import '../providers/backup_provider.dart';
import '../../settings/providers/settings_provider.dart';

class BackupRestoreScreen extends ConsumerStatefulWidget {
  const BackupRestoreScreen({super.key});

  @override
  ConsumerState<BackupRestoreScreen> createState() =>
      _BackupRestoreScreenState();
}

class _BackupRestoreScreenState extends ConsumerState<BackupRestoreScreen> {
  final _dateFormat = DateFormat('MMM d, yyyy - hh:mm a');

  Future<void> _handleCreateBackup() async {
    try {
      String? outputFile;

      final controller = ref.read(backupControllerProvider.notifier);
      final backupBytes = await controller.generateBackupBytes();

      if (!kIsWeb && (Platform.isAndroid || Platform.isIOS)) {
        // file_picker saveFile requires bytes parameter on mobile.
        // On modern Android, this directly writes the bytes via SAF.
        outputFile = await FilePicker.platform.saveFile(
          dialogTitle: 'Save Backup File',
          fileName:
              'Attendify_Backup_${DateFormat('yyyy-MM-dd_HH-mm').format(DateTime.now())}.atfy',
          bytes: backupBytes,
        );
      } else {
        outputFile = await FilePicker.platform.saveFile(
          dialogTitle: 'Save Backup File',
          fileName:
              'Attendify_Backup_${DateFormat('yyyy-MM-dd_HH-mm').format(DateTime.now())}.atfy',
          type: FileType.any,
        );
      }

      if (outputFile == null) return;

      if (kIsWeb || (!Platform.isAndroid && !Platform.isIOS)) {
        final file = File(outputFile);
        await file.writeAsBytes(backupBytes, flush: true);
      }

      if (!mounted) return;
      await ref
          .read(settingsProvider.notifier)
          .updateLastBackupDate(DateTime.now());

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Backup created successfully!')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Failed to create backup: $e')));
      }
    }
  }

  Future<void> _handleCreateJsonBackup() async {
    try {
      String? outputFile;

      final controller = ref.read(backupControllerProvider.notifier);
      final jsonBytes = await controller.generateJsonBackupBytes();

      if (!kIsWeb && (Platform.isAndroid || Platform.isIOS)) {
        outputFile = await FilePicker.platform.saveFile(
          dialogTitle: 'Save JSON Backup',
          fileName:
              'Attendify_Backup_${DateFormat('yyyy-MM-dd_HH-mm').format(DateTime.now())}.json',
          bytes: jsonBytes,
        );
      } else {
        outputFile = await FilePicker.platform.saveFile(
          dialogTitle: 'Save JSON Backup',
          fileName:
              'Attendify_Backup_${DateFormat('yyyy-MM-dd_HH-mm').format(DateTime.now())}.json',
          type: FileType.any,
        );
      }

      if (outputFile == null) return;

      // For desktop/web, write to the output file directly if bytes aren't auto-saved
      if (kIsWeb || (!Platform.isAndroid && !Platform.isIOS)) {
        final file = File(outputFile);
        await file.writeAsBytes(jsonBytes, flush: true);
      }
      if (!mounted) return;
      await ref
          .read(settingsProvider.notifier)
          .updateLastBackupDate(DateTime.now());

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('JSON Backup created successfully!')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to create JSON backup: $e')),
        );
      }
    }
  }

  Future<void> _handleRestoreBackup() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.any, // Android sometimes ignores custom extensions
        allowMultiple: false,
      );

      if (!mounted || result == null || result.files.isEmpty) return;

      final path = result.files.single.path;
      if (path == null) throw Exception('Unable to access file path.');

      if (!path.endsWith('.atfy') && !path.endsWith('.json')) {
        throw Exception(
          'Please select a valid Attendify backup file (.atfy or .json)',
        );
      }

      final controller = ref.read(backupControllerProvider.notifier);

      // Get preview
      final preview = await controller.getPreview(path);

      if (!mounted) return;

      final confirm = await showDialog<bool>(
        context: context,
        builder: (context) {
          final theme = Theme.of(context);
          return AlertDialog(
            scrollable: true,
            title: appDialogTitle(
              context,
              icon: Icons.restore_rounded,
              title: 'Restore this backup?',
              destructive: true,
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Date: ${_dateFormat.format(preview.createdAt)}',
                  style: theme.textTheme.bodyMedium,
                ),
                Text(
                  'App Version: ${preview.appVersion}',
                  style: theme.textTheme.bodyMedium,
                ),
                Text(
                  'Platform: ${preview.platform}',
                  style: theme.textTheme.bodyMedium,
                ),
                const SizedBox(height: 16),
                Text(
                  'Current data will be replaced. Rollback backup auto-created.',
                  style: TextStyle(
                    color: theme.colorScheme.error,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: theme.colorScheme.error,
                  foregroundColor: theme.colorScheme.onError,
                ),
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Restore'),
              ),
            ],
          );
        },
      );

      if (confirm == true && mounted) {
        await controller.restoreBackup(path);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Restore completed successfully!')),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Restore failed: $e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final backupProgress = ref.watch(backupControllerProvider);
    final settings = ref.watch(settingsProvider);
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Storage & Backup')),
      body: backupProgress != null
          ? _buildProgressState(backupProgress, theme)
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
              children: [
                AccountBanner(
                  scene: CardScene.cloudSync,
                  label: 'Local files',
                  leading: const Icon(
                    Icons.folder_copy_outlined,
                    color: Colors.white,
                  ),
                  title: settings.lastBackupDate == null
                      ? 'No backup recorded'
                      : 'Last backup',
                  detail: settings.lastBackupDate == null
                      ? 'Save a copy before you change devices.'
                      : _dateFormat.format(settings.lastBackupDate!.toLocal()),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.tonalIcon(
                        onPressed: _handleCreateBackup,
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(0, 48),
                        ),
                        icon: const Icon(Icons.backup_outlined, size: 18),
                        label: const Text(
                          'Create backup',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _handleRestoreBackup,
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(0, 48),
                        ),
                        icon: const Icon(Icons.restore_rounded, size: 18),
                        label: const Text(
                          'Restore',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                  ],
                ),
                AccountSection('More options', [
                  ListTile(
                    leading: const Icon(Icons.data_object_rounded),
                    title: const Text('Export JSON'),
                    subtitle: const Text(
                      'Readable file with personal data. Keep it private.',
                    ),
                    onTap: _handleCreateJsonBackup,
                    trailing: const Icon(Icons.chevron_right),
                  ),
                ]),
                const SizedBox(height: 18),
                Text(
                  'Save an Attendify backup (.atfy) or preview a file before replacing your data. Keep a copy outside the app before uninstalling.',
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ),
    );
  }

  Widget _buildProgressState(double progress, ThemeData theme) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 80,
            height: 80,
            child: CircularProgressIndicator(
              value: progress > 0 ? progress : null,
              strokeWidth: 6,
              backgroundColor: theme.colorScheme.surfaceContainerHighest,
            ),
          ),
          const SizedBox(height: 24),
          Text(
            '${(progress * 100).toStringAsFixed(0)}%',
            style: theme.textTheme.headlineMedium?.copyWith(
              fontFeatures: const [FontFeature.tabularFigures()],
              fontWeight: FontWeight.bold,
              color: theme.colorScheme.primary,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Processing data...',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

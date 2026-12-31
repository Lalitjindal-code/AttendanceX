import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../constants/app_radius.dart';
import '../../services/update_service.dart';

class UpdateDialog extends ConsumerStatefulWidget {
  final UpdateInfo updateInfo;
  final UpdateService updateService;

  /// Creates the pre-update auto-backup; injected by the caller so core
  /// never imports the backup feature (CORE-20). Returns success.
  final Future<bool> Function() createAutoBackup;

  const UpdateDialog({
    super.key,
    required this.updateInfo,
    required this.updateService,
    required this.createAutoBackup,
  });

  @override
  ConsumerState<UpdateDialog> createState() => _UpdateDialogState();
}

class _UpdateDialogState extends ConsumerState<UpdateDialog> {
  bool _isDownloading = false;
  bool _installerOpened = false;
  bool _backupReady = false;
  double _progress = 0.0;
  String? _error;

  void _startDownload() async {
    setState(() {
      _isDownloading = true;
      _progress = 0;
      _installerOpened = false;
      _error = null;
    });

    final saved = await widget.createAutoBackup();
    if (!mounted) return;
    _backupReady = saved;
    if (!saved) {
      setState(() {
        _isDownloading = false;
        _error =
            'Automatic backup failed. Check available storage and try again.';
      });
      return;
    }

    final fileName = 'attendify_update_${widget.updateInfo.latestVersion}.apk';

    await widget.updateService.downloadAndInstallUpdate(
      url: widget.updateInfo.apkUrl,
      fileName: fileName,
      expectedSha256: widget.updateInfo.apkSha256,
      onProgress: (progress) {
        if (mounted) {
          setState(() => _progress = progress);
        }
      },
      onComplete: () {
        if (mounted) {
          setState(() {
            _progress = 1.0;
            _installerOpened = true;
            _isDownloading = false;
          });
        }
      },
      onError: (error) {
        if (mounted) {
          setState(() {
            _isDownloading = false;
            _error = error;
          });
        }
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final c = t.colorScheme;
    final info = widget.updateInfo;
    final percent = (_progress * 100).clamp(0, 100).toStringAsFixed(1);

    return PopScope(
      canPop:
          !_isDownloading &&
          (!info.isMandatory || _error != null || _installerOpened),
      child: AlertDialog(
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
                Icons.system_update_rounded,
                color: c.onPrimaryContainer,
                size: 24,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Update available',
                    style: t.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: c.primaryContainer.withValues(alpha: .7),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          'v${info.latestVersion}',
                          style: t.textTheme.labelSmall?.copyWith(
                            color: c.onPrimaryContainer,
                            fontWeight: FontWeight.w700,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                      if (info.isMandatory)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: c.errorContainer,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            'Required',
                            style: t.textTheme.labelSmall?.copyWith(
                              color: c.onErrorContainer,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (info.releaseNotes.isNotEmpty) ...[
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: c.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(AppRadius.button),
                  border: Border.all(
                    color: c.outlineVariant.withValues(alpha: .55),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      "What's new",
                      style: t.textTheme.labelMedium?.copyWith(
                        color: c.primary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      info.releaseNotes,
                      style: t.textTheme.bodySmall?.copyWith(
                        color: c.onSurface,
                        height: 1.45,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
            ],
            if (_error != null) ...[
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: c.errorContainer,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.error_outline_rounded,
                      size: 18,
                      color: c.onErrorContainer,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _error!,
                        style: t.textTheme.bodySmall?.copyWith(
                          color: c.onErrorContainer,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
            ],
            if (_isDownloading) ...[
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: c.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(AppRadius.button),
                  border: Border.all(
                    color: c.outlineVariant.withValues(alpha: .55),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            _progress <= 0
                                ? 'Preparing backup & download…'
                                : 'Downloading update…',
                            style: t.textTheme.labelMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        Text(
                          '$percent%',
                          style: t.textTheme.labelMedium?.copyWith(
                            color: c.primary,
                            fontWeight: FontWeight.w800,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    LinearProgressIndicator(
                      value: _progress > 0 ? _progress : null,
                      minHeight: 7,
                      color: c.primary,
                      backgroundColor: c.surfaceContainerHighest,
                    ),
                  ],
                ),
              ),
            ] else if (_installerOpened) ...[
              Text(
                'Finish installing in Android. If you cancelled, you can tap Update now to retry.',
                style: t.textTheme.bodySmall?.copyWith(
                  color: c.onSurfaceVariant,
                  height: 1.4,
                ),
              ),
            ] else ...[
              Text(
                'An automatic local backup is created before downloading.',
                style: t.textTheme.bodySmall?.copyWith(
                  color: c.onSurfaceVariant,
                  height: 1.4,
                ),
              ),
            ],
          ],
        ),
        actions: [
          if (!_isDownloading &&
              (!info.isMandatory || _error != null || _installerOpened))
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Later'),
            ),
          if (_error != null && !_isDownloading && _backupReady)
            TextButton(
              onPressed: () async {
                final opened = await widget.updateService.openInBrowser(
                  info.apkUrl,
                );
                if (mounted && !opened) {
                  setState(() => _error = 'Could not open the browser.');
                }
              },
              child: const Text('Open in browser'),
            ),
          if (!_isDownloading)
            FilledButton.icon(
              onPressed: _startDownload,
              icon: const Icon(Icons.download_rounded, size: 18),
              label: Text(_installerOpened ? 'Retry' : 'Update now'),
            ),
        ],
      ),
    );
  }
}

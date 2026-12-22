import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../services/update_service.dart';
import '../../features/backup/providers/backup_provider.dart';

class UpdateDialog extends ConsumerStatefulWidget {
  final UpdateInfo updateInfo;
  final UpdateService updateService;

  const UpdateDialog({
    super.key,
    required this.updateInfo,
    required this.updateService,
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

    final saved =
        await ref.read(backupControllerProvider.notifier).createAutoBackup();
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
      onProgress: (progress) {
        if (mounted) {
          setState(() {
            _progress = progress;
          });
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
    return PopScope(
      canPop: !widget.updateInfo.isMandatory && !_isDownloading,
      child: AlertDialog(
        scrollable: true,
        title: Text('Update Available (${widget.updateInfo.latestVersion})'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (widget.updateInfo.releaseNotes.isNotEmpty) ...[
              const Text(
                'What\'s new:',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              Text(widget.updateInfo.releaseNotes),
              const SizedBox(height: 16),
            ],
            if (_error != null) ...[
              Text(
                'Error: $_error',
                style: const TextStyle(color: Colors.red),
              ),
              const SizedBox(height: 16),
            ],
            if (_isDownloading) ...[
              LinearProgressIndicator(value: _progress),
              const SizedBox(height: 8),
              Text('${(_progress * 100).toStringAsFixed(1)}% Downloaded'),
            ] else if (_installerOpened) ...[
              const Text(
                  'Finish the update in Android. If you cancelled, you can retry.')
            ] else ...[
              const Text(
                  'A new version of Attendify is available. Do you want to update now?'),
            ]
          ],
        ),
        actions: [
          if (!widget.updateInfo.isMandatory && !_isDownloading)
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('LATER'),
            ),
          if (_error != null && !_isDownloading && _backupReady)
            TextButton(
                onPressed: () async {
                  final opened = await widget.updateService
                      .openInBrowser(widget.updateInfo.apkUrl);
                  if (mounted && !opened)
                    setState(() => _error = 'Could not open the browser.');
                },
                child: const Text('OPEN IN BROWSER')),
          if (!_isDownloading)
            ElevatedButton(
              onPressed: _startDownload,
              child: const Text('UPDATE NOW'),
            ),
        ],
      ),
    );
  }
}

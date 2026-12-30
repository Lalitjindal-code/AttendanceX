import 'dart:io';
import 'package:dio/dio.dart';
import 'package:firebase_remote_config/firebase_remote_config.dart';
import 'package:flutter/material.dart';
import 'package:open_filex/open_filex.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:url_launcher/url_launcher.dart';

class UpdateInfo {
  final bool isUpdateAvailable;
  final String latestVersion;
  final String apkUrl;
  final String releaseNotes;
  final bool isMandatory;

  UpdateInfo({
    required this.isUpdateAvailable,
    required this.latestVersion,
    required this.apkUrl,
    required this.releaseNotes,
    this.isMandatory = false,
  });
}

class UpdateService {
  final FirebaseRemoteConfig _remoteConfig;

  UpdateService(this._remoteConfig);

  /// Initializes Remote Config and fetches latest values
  Future<void> initialize() async {
    await _remoteConfig.setConfigSettings(RemoteConfigSettings(
      fetchTimeout: const Duration(minutes: 1),
      minimumFetchInterval: const Duration(hours: 1),
    ));
    await _remoteConfig.setDefaults(const {
      'latest_app_version': '1.0.0',
      'latest_apk_url': '',
      'update_release_notes': '',
      'is_update_mandatory': false,
    });

    try {
      await _remoteConfig.fetchAndActivate();
    } catch (e) {
      debugPrint('Failed to fetch remote config for updates: $e');
    }
  }

  /// Checks if an update is available by comparing local and remote versions
  Future<UpdateInfo> checkForUpdate() async {
    final packageInfo = await PackageInfo.fromPlatform();
    final currentVersion = packageInfo.version;

    final remoteVersion = _remoteConfig.getString('latest_app_version');
    final apkUrl = _remoteConfig.getString('latest_apk_url');
    final releaseNotes = _remoteConfig.getString('update_release_notes');
    final isMandatory = _remoteConfig.getBool('is_update_mandatory');

    final isAvailable = Platform.isAndroid &&
        isNewerVersion(remoteVersion, currentVersion) &&
        validUpdateUrl(apkUrl);
    return UpdateInfo(
      isUpdateAvailable: isAvailable,
      latestVersion: remoteVersion,
      apkUrl: apkUrl,
      releaseNotes: releaseNotes,
      isMandatory: isMandatory,
    );
  }

  static bool validUpdateUrl(String url) {
    final uri = Uri.tryParse(url);
    return uri != null &&
        uri.scheme == 'https' &&
        uri.host.isNotEmpty &&
        uri.userInfo.isEmpty;
  }

  static bool isNewerVersion(String remote, String local) {
    final version = RegExp(r'^\d+\.\d+\.\d+(?:\+\d+)?$');
    if (!version.hasMatch(remote) || !version.hasMatch(local)) return false;
    final a = remote.split('+').first.split('.');
    final b = local.split('+').first.split('.');
    for (var i = 0; i < 3; i++) {
      final x = int.tryParse(a[i]), y = int.tryParse(b[i]);
      if (x == null || y == null) return false;
      if (x != y) return x > y;
    }
    return false;
  }

  Future<void> downloadAndInstallUpdate({
    required String url,
    required String fileName,
    required ValueChanged<double> onProgress,
    required VoidCallback onComplete,
    required ValueChanged<String> onError,
  }) async {
    if (!Platform.isAndroid ||
        !validUpdateUrl(url) ||
        !RegExp(r'^attendify_update_[0-9.+]+\.apk$').hasMatch(fileName)) {
      onError('Invalid Android update link.');
      return;
    }
    final dio = Dio(BaseOptions(
        connectTimeout: const Duration(seconds: 15),
        receiveTimeout: const Duration(seconds: 45)));
    try {
      final dir = await getTemporaryDirectory();
      final savePath = '${dir.path}/$fileName';
      await dio.download(url, savePath, onReceiveProgress: (received, total) {
        if (total > 0) onProgress((received / total).clamp(0.0, 1.0));
      });
      final installPermission = await Permission.requestInstallPackages.status;
      if (!installPermission.isGranted) {
        final requested = await Permission.requestInstallPackages.request();
        if (!requested.isGranted) {
          onError(
              'Allow "Install unknown apps" permission for Attendify to install the update, then tap UPDATE NOW again.');
          return;
        }
      }
      final result = await OpenFilex.open(
        savePath,
        type: 'application/vnd.android.package-archive',
      );
      if (result.type == ResultType.permissionDenied) {
        onError(
            'Install permission denied. Allow "Install unknown apps" for Attendify and try again.');
        return;
      }
      if (result.type != ResultType.done) {
        onError(
            'The installer could not open. Try downloading in your browser.');
        return;
      }
      onComplete();
    } catch (_) {
      onError('Update failed. Check your connection and available storage.');
    } finally {
      dio.close(force: true);
    }
  }

  Future<bool> openInBrowser(String url) async {
    if (!validUpdateUrl(url)) return false;
    try {
      return await launchUrl(Uri.parse(url),
          mode: LaunchMode.externalApplication);
    } catch (_) {
      return false;
    }
  }
}

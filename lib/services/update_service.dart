import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:firebase_remote_config/firebase_remote_config.dart';
import 'package:flutter/foundation.dart';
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
  final String apkSha256;

  UpdateInfo({
    required this.isUpdateAvailable,
    required this.latestVersion,
    required this.apkUrl,
    required this.releaseNotes,
    this.isMandatory = false,
    this.apkSha256 = '',
  });
}

class UpdateService {
  final FirebaseRemoteConfig _remoteConfig;

  UpdateService(this._remoteConfig);

  /// Initializes Remote Config and fetches latest values
  Future<void> initialize() async {
    await _remoteConfig.setConfigSettings(
      RemoteConfigSettings(
        fetchTimeout: const Duration(minutes: 1),
        minimumFetchInterval: const Duration(hours: 1),
      ),
    );
    await _remoteConfig.setDefaults(const {
      'active_ad_network': 'unity',
      'latest_app_version': '1.0.0',
      'latest_apk_url': '',
      'update_release_notes': '',
      'is_update_mandatory': false,
      'latest_apk_sha256': '',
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
    final apkSha256 = _remoteConfig.getString('latest_apk_sha256').trim();

    final isAvailable =
        !kIsWeb &&
        Platform.isAndroid &&
        isNewerVersion(remoteVersion, currentVersion) &&
        validUpdateUrl(apkUrl);
    return UpdateInfo(
      isUpdateAvailable: isAvailable,
      latestVersion: remoteVersion,
      apkUrl: apkUrl,
      releaseNotes: releaseNotes,
      isMandatory: isMandatory,
      apkSha256: apkSha256,
    );
  }

  /// Only GitHub release hosts may serve update APKs. A compromised or
  /// mistyped Remote Config value must not point installs elsewhere.
  static const allowedUpdateHosts = {
    'github.com',
    'objects.githubusercontent.com',
    'release-assets.githubusercontent.com',
  };

  static bool validUpdateUrl(String url) {
    final uri = Uri.tryParse(url);
    return uri != null &&
        uri.scheme == 'https' &&
        allowedUpdateHosts.contains(uri.host) &&
        uri.userInfo.isEmpty;
  }

  static bool validSha256(String value) =>
      RegExp(r'^[a-f0-9]{64}$').hasMatch(value.trim().toLowerCase());

  /// Resolve one redirect hop and re-validate the destination. Dio's
  /// automatic redirect following would happily leave the allowlisted
  /// GitHub hosts, so every hop is checked before it is followed.
  static Uri? resolveUpdateRedirect(Uri current, String? location) {
    if (location == null || location.trim().isEmpty) return null;
    final next = current.resolve(location.trim());
    return validUpdateUrl(next.toString()) ? next : null;
  }

  /// GitHub release assets are served as the APK MIME type or generic
  /// octet-stream. Anything else (HTML error pages, JSON) is not an APK.
  /// APKs are ZIP archives: PK\x03\x04 magic. Defence-in-depth when the
  /// Remote Config SHA-256 has not been set yet.
  static bool hasApkMagic(List<int> bytes) =>
      bytes.length >= 4 &&
      bytes[0] == 0x50 &&
      bytes[1] == 0x4B &&
      bytes[2] == 0x03 &&
      bytes[3] == 0x04;

  static bool acceptableApkContentType(String? contentType) {
    if (contentType == null || contentType.trim().isEmpty) return true;
    final type = contentType.split(';').first.trim().toLowerCase();
    return type == 'application/vnd.android.package-archive' ||
        type == 'application/octet-stream' ||
        type == 'binary/octet-stream';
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
    int buildOf(String v) =>
        v.contains('+') ? int.tryParse(v.split('+').last) ?? 0 : 0;
    return buildOf(remote) > buildOf(local);
  }

  Future<void> downloadAndInstallUpdate({
    required String url,
    required String fileName,
    required ValueChanged<double> onProgress,
    required VoidCallback onComplete,
    required ValueChanged<String> onError,
    String expectedSha256 = '',
  }) async {
    if (kIsWeb ||
        !Platform.isAndroid ||
        !validUpdateUrl(url) ||
        !RegExp(r'^attendify_update_[0-9.+]+\.apk$').hasMatch(fileName)) {
      onError('Invalid Android update link.');
      return;
    }
    final dio = Dio(
      BaseOptions(
        connectTimeout: const Duration(seconds: 15),
        receiveTimeout: const Duration(seconds: 45),
      ),
    );
    const maxApkBytes = 250 * 1024 * 1024;
    try {
      final dir = await getTemporaryDirectory();
      final savePath = '${dir.path}/$fileName';
      // Follow redirects manually: each hop must stay on an allowlisted
      // GitHub host, and the final response must look like an APK.
      var current = Uri.parse(url);
      Response<ResponseBody>? response;
      for (var hop = 0; hop <= 5; hop++) {
        response = await dio.getUri<ResponseBody>(
          current,
          options: Options(
            responseType: ResponseType.stream,
            followRedirects: false,
            validateStatus: (status) => status != null && status < 400,
          ),
        );
        final status = response.statusCode ?? 0;
        if (status >= 300 && status < 400) {
          final next = resolveUpdateRedirect(
            current,
            response.headers.value('location'),
          );
          await response.data?.stream.drain<void>();
          if (next == null || hop == 5) {
            onError('Invalid Android update link.');
            return;
          }
          current = next;
          continue;
        }
        break;
      }
      if (response == null ||
          response.statusCode != 200 ||
          response.data == null) {
        onError('Update failed. Check your connection and available storage.');
        return;
      }
      if (!acceptableApkContentType(
        response.headers.value(Headers.contentTypeHeader),
      )) {
        await response.data!.stream.drain<void>();
        onError('The downloaded update was not an installable package.');
        return;
      }
      final total =
          int.tryParse(
            response.headers.value(Headers.contentLengthHeader) ?? '',
          ) ??
          -1;
      if (total > maxApkBytes) {
        await response.data!.stream.drain<void>();
        onError('The downloaded update was too large and was discarded.');
        return;
      }
      final sink = File(savePath).openWrite();
      var received = 0;
      try {
        await for (final chunk in response.data!.stream) {
          received += chunk.length;
          if (received > maxApkBytes) {
            throw StateError('update-too-large');
          }
          sink.add(chunk);
          if (total > 0) onProgress((received / total).clamp(0.0, 1.0));
        }
        await sink.flush();
      } catch (_) {
        await sink.close();
        await File(savePath).delete().catchError((_) => File(savePath));
        rethrow;
      }
      await sink.close();
      Future<void> discard() =>
          File(savePath).delete().catchError((_) => File(savePath));
      if (received == 0) {
        await discard();
        onError('The downloaded update was empty and was discarded.');
        return;
      }
      final head = await File(
        savePath,
      ).openRead(0, 4).fold<List<int>>([], (a, b) => [...a, ...b]);
      if (!hasApkMagic(head)) {
        await discard();
        onError('The downloaded update was not an installable package.');
        return;
      }
      if (expectedSha256.trim().isNotEmpty) {
        if (!validSha256(expectedSha256)) {
          await discard();
          onError('Update verification is misconfigured. Try again later.');
          return;
        }
        final digest = await sha256.bind(File(savePath).openRead()).first;
        if (digest.toString() != expectedSha256.trim().toLowerCase()) {
          await File(savePath).delete().catchError((_) => File(savePath));
          onError(
            'The downloaded update failed verification and was discarded.',
          );
          return;
        }
      }
      final installPermission = await Permission.requestInstallPackages.status;
      if (!installPermission.isGranted) {
        final requested = await Permission.requestInstallPackages.request();
        if (!requested.isGranted) {
          await discard();
          onError(
            'Allow "Install unknown apps" permission for Attendify to install the update, then tap UPDATE NOW again.',
          );
          return;
        }
      }
      final result = await OpenFilex.open(
        savePath,
        type: 'application/vnd.android.package-archive',
      );
      if (result.type == ResultType.permissionDenied) {
        await discard();
        onError(
          'Install permission denied. Allow "Install unknown apps" for Attendify and try again.',
        );
        return;
      }
      if (result.type != ResultType.done) {
        await discard();
        onError(
          'The installer could not open. Try downloading in your browser.',
        );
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
      return await launchUrl(
        Uri.parse(url),
        mode: LaunchMode.externalApplication,
      );
    } catch (_) {
      return false;
    }
  }
}

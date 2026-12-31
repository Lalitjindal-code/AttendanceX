import 'dart:convert';
import 'dart:io';
import 'package:attendify/core/config/app_config.dart';

/// Verify the Android build input without logging Firebase values.
void main() {
  final config =
      jsonDecode(File('android/app/google-services.json').readAsStringSync())
          as Map;
  final clients = (config['client'] as List).where((entry) {
    if (entry is! Map) return false;
    final info = entry['client_info'];
    if (info is! Map) return false;
    final android = info['android_client_info'];
    return android is Map && android['package_name'] == AppConfig.packageName;
  });
  if (clients.length != 1) {
    throw StateError(
      'Expected exactly one Attendify Android Firebase registration',
    );
  }
  final options = File('lib/firebase_options.dart').readAsStringSync();
  final android =
      RegExp(
        r'static const FirebaseOptions android\s*=\s*FirebaseOptions\((.*?)\);',
        dotAll: true,
      ).firstMatch(options)?.group(1) ??
      '';
  final expected = {
    'appId': clients.single['client_info']['mobilesdk_app_id'],
    'projectId': config['project_info']['project_id'],
    'messagingSenderId': config['project_info']['project_number'],
    'storageBucket': config['project_info']['storage_bucket'],
  };
  for (final field in expected.entries) {
    if (field.value == null ||
        !android.contains("${field.key}: '${field.value}'")) {
      throw StateError('Android Firebase ${field.key} mismatch');
    }
  }
  if (!(clients.single['api_key'] as List).any(
    (key) =>
        key['current_key'] != null &&
        android.contains("apiKey: '${key['current_key']}'"),
  )) {
    throw StateError('Android Firebase client key mismatch');
  }
  stdout.writeln('Firebase Android registration matches Attendify.');
}

import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'package:isar_community/isar.dart';

/// Load the native library pinned by pubspec.lock on Windows and Linux.
Future<void> initializeTestIsar() async {
  final config = File('.dart_tool/package_config.json').absolute;
  final packages =
      (jsonDecode(await config.readAsString()) as Map)['packages'] as List;
  final package = packages.singleWhere(
    (p) => p['name'] == 'isar_community_flutter_libs',
  );
  final root = config.uri.resolve(package['rootUri'] as String);
  if (!Platform.isWindows && !Platform.isLinux) {
    return Isar.initializeIsarCore(download: true);
  }
  final binary = Platform.isWindows
      ? 'windows/libisar.dll'
      : 'linux/libisar.so';
  final path = Directory.fromUri(root).uri.resolve(binary).toFilePath();
  await Isar.initializeIsarCore(libraries: {Abi.current(): path});
}

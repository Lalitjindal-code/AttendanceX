import 'dart:io';

/// Isar and Riverpod require incompatible source_gen majors. Keep the Isar
/// builder isolated from the app's dependencies, using only the schema inputs.
/// Constraint: collections/enums must only import each other or packages
/// declared in tool/isar_codegen/pubspec.yaml.
Future<void> main(List<String> args) async {
  final root = File.fromUri(Platform.script).parent.parent;
  Directory.current = root;
  final work = await Directory(
    'build',
  ).create(recursive: true).then((d) => d.createTemp('isar_codegen_'));
  try {
    for (final name in ['pubspec.yaml', 'pubspec.lock']) {
      await File('tool/isar_codegen/$name').copy('${work.path}/$name');
    }
    const collections = 'lib/database/collections';
    for (final path in [collections, 'lib/core/enums']) {
      await Directory('${work.path}/$path').create(recursive: true);
      for (final file in Directory(path).listSync().whereType<File>()) {
        if (file.path.endsWith('.dart') && !file.path.endsWith('.g.dart')) {
          await file.copy('${work.path}/$path/${file.uri.pathSegments.last}');
        }
      }
    }
    Future<void> run(List<String> command, {String? dir}) async {
      final p = await Process.start(
        Platform.resolvedExecutable,
        command,
        workingDirectory: dir ?? work.path,
        mode: ProcessStartMode.inheritStdio,
      );
      if (await p.exitCode != 0) {
        throw StateError('Code generation failed: $command');
      }
    }

    await run([
      'pub',
      'get',
      '--enforce-lockfile',
      if (args.contains('--offline')) '--offline',
    ]);
    await run(['run', 'build_runner', 'build']);
    final outputs = Directory('${work.path}/$collections')
        .listSync()
        .whereType<File>()
        .where((f) => f.path.endsWith('.g.dart'))
        .toList();
    final expected = Directory(collections)
        .listSync()
        .whereType<File>()
        .where((f) => f.path.endsWith('_collection.dart'))
        .length;
    if (outputs.isEmpty || outputs.length != expected) {
      throw StateError('Incomplete schema generation');
    }
    await run([
      'format',
      '--language-version=3.3',
      ...outputs.map((f) => f.absolute.path),
    ], dir: root.path);
    for (final f in outputs) {
      final target = File('$collections/${f.uri.pathSegments.last}');
      if (args.contains('--check')) {
        if (!target.existsSync() ||
            (await target.readAsString()).replaceAll('\r\n', '\n') !=
                (await f.readAsString()).replaceAll('\r\n', '\n')) {
          throw StateError(
            'Regenerate ${target.path} with dart tool/generate_isar.dart',
          );
        }
      } else {
        await f.copy(target.path);
      }
    }
  } finally {
    await work.delete(recursive: true);
  }
}

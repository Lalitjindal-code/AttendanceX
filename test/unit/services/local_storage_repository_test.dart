import 'dart:io';

import 'package:attendify/features/backup/repositories/local_storage_repository.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('writeBackup replaces content and leaves no temp file', () async {
    final dir = await Directory.systemTemp.createTemp('attendify-backup-');
    addTearDown(() => dir.delete(recursive: true));
    final path = '${dir.path}/nested/backup.json';
    final repo = LocalStorageRepository();

    await repo.writeBackup(path, [1, 2, 3]);
    await repo.writeBackup(path, [4, 5]);

    expect(await repo.readBackup(path), [4, 5]);
    expect(await File('$path.tmp').exists(), isFalse);
  });
}

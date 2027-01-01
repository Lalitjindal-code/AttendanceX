import '../../../core/config/app_config.dart';
import '../../../database/attendance_identity.dart';
import '../../auth/providers/auth_provider.dart';
import '../../settings/providers/semester_provider.dart';
import '../../settings/providers/settings_provider.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:io' show Directory, File;
import 'dart:math';
import 'dart:typed_data';
import 'package:path_provider/path_provider.dart';
import 'package:crypto/crypto.dart';
import '../../../database/collections/attendance_history_collection.dart';
import 'dart:io' show Platform;
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:isar_community/isar.dart';
import 'package:attendify/core/providers/firebase_provider.dart';

import 'package:attendify/database/isar_service.dart';
import 'package:attendify/database/collections/subject_collection.dart';
import 'package:attendify/database/collections/attendance_collection.dart';
import 'package:attendify/database/collections/schedule_collection.dart';
import 'package:attendify/database/collections/academic_task_collection.dart';
import 'package:attendify/database/collections/profile_collection.dart';
import 'package:attendify/database/collections/semester_collection.dart';
import 'package:attendify/services/preferences_service.dart';
import 'package:attendify/services/widget_service.dart';

enum SyncState { online, offline, syncing }

final syncStateProvider = StateNotifierProvider<SyncStateNotifier, SyncState>((
  ref,
) {
  return SyncStateNotifier();
});

class SyncStateNotifier extends StateNotifier<SyncState> {
  SyncStateNotifier() : super(SyncState.offline) {
    _init();
  }

  StreamSubscription<List<ConnectivityResult>>? _connectivity;
  @override
  void dispose() {
    _connectivity?.cancel();
    super.dispose();
  }

  void _init() {
    _connectivity = Connectivity().onConnectivityChanged.listen((result) {
      if (result.contains(ConnectivityResult.none)) {
        state = SyncState.offline;
      } else {
        state = SyncState.online;
      }
    });
    // Check initial status
    Connectivity().checkConnectivity().then((result) {
      if (!mounted) return;
      if (result.contains(ConnectivityResult.none)) {
        state = SyncState.offline;
      } else {
        state = SyncState.online;
      }
    });
  }

  void setSyncing(bool isSyncing) {
    if (state == SyncState.offline) return;
    state = isSyncing ? SyncState.syncing : SyncState.online;
  }
}

final firebaseSyncServiceProvider = Provider<FirebaseSyncService>((ref) {
  if (!kIsWeb && Platform.isWindows) {
    return FirebaseSyncService(null, null, IsarService.instance.isar, ref);
  }

  final isInit = ref.watch(firebaseInitProvider).valueOrNull != null;
  final service = FirebaseSyncService(
    isInit ? FirebaseAuth.instance : null,
    isInit ? FirebaseFirestore.instance : null,
    IsarService.instance.isar,
    ref,
  );
  ref.onDispose(service.dispose);
  return service;
});

final firebaseSyncOrchestratorProvider = Provider<void>((ref) {
  final service = ref.watch(firebaseSyncServiceProvider);
  // Rebuild on sign-in/sign-out so a signed-out first build does not
  // permanently prevent sync from starting.
  ref.watch(authStateProvider);
  service.startListeningToLocalChanges();
});

class FirebaseSyncService {
  final FirebaseAuth? _auth;
  final FirebaseFirestore? _firestore;
  final Isar? _isar;

  final Ref _ref;

  FirebaseSyncService(this._auth, this._firestore, this._isar, this._ref);

  final List<StreamSubscription<void>> _subscriptions = [];
  Timer? _timer;
  bool _disposed = false;
  bool _restoring = false;
  bool _pendingDuringRestore = false;
  int _changes = 0;
  Future<void> _tail = Future.value();
  final _prefs = PreferencesService.instance;

  String? get _owner {
    final uid = _auth?.currentUser?.uid;
    return !_disposed &&
            uid != null &&
            _isar?.isOpen == true &&
            _prefs.prefs.getString('session_uid') == uid &&
            _prefs.prefs.getString('session_store') == _isar?.name
        ? uid
        : null;
  }

  void dispose() {
    _disposed = true;
    _timer?.cancel();
    for (final sub in _subscriptions) {
      sub.cancel();
    }
  }

  void startListeningToLocalChanges() {
    final db = _isar;
    if (db == null || _owner == null || _subscriptions.isNotEmpty) return;
    for (final stream in [
      db.profiles.watchLazy(),
      db.semesters.watchLazy(),
      db.subjects.watchLazy(),
      db.schedules.watchLazy(),
      db.attendances.watchLazy(),
      db.attendanceHistorys.watchLazy(),
      db.academicTasks.watchLazy(),
    ]) {
      _subscriptions.add(
        stream.listen((_) {
          _changes++;
          if (_restoring) {
            _pendingDuringRestore = true;
          } else {
            _schedule();
          }
        }),
      );
    }
    _subscriptions.add(
      Connectivity().onConnectivityChanged.listen((result) {
        if (!result.contains(ConnectivityResult.none) &&
            _prefs.getBool('sync_pending', defaultValue: false)) {
          _schedule();
        }
      }),
    );
    if (_prefs.getBool('sync_pending', defaultValue: false)) _schedule();
    unawaited(_ensureUserDirectoryDoc());
  }

  /// Registers a lightweight Firestore `users/{uid}` document on first sign-in
  /// so new accounts appear immediately in the Admin Panel even before they
  /// complete onboarding or create a semester.
  Future<void> _ensureUserDirectoryDoc() async {
    final uid = _owner;
    final firestore = _firestore;
    final user = _auth?.currentUser;
    if (uid == null || firestore == null || user == null) return;
    try {
      final ref = firestore.collection('users').doc(uid);
      final snap = await ref.get(const GetOptions(source: Source.server));
      if (_owner != uid || snap.exists) return;
      final displayName = user.displayName?.trim();
      await ref.set({
        'name': (displayName != null && displayName.isNotEmpty)
            ? displayName
            : 'Student',
        'email': user.email,
        'complete': false,
        'updatedAt': FieldValue.serverTimestamp(),
      });
    } catch (_) {
      // Offline or transient error — backupData() will create/update it later.
    }
  }

  void _schedule() {
    if (_owner == null) return;
    _prefs.setBool('sync_pending', true);
    _timer?.cancel();
    _timer = Timer(const Duration(milliseconds: 300), () {
      backupData();
    });
  }

  void _scheduleRetry(String uid) {
    if (_owner == uid && _prefs.getBool('sync_pending', defaultValue: false)) {
      _timer?.cancel();
      _timer = Timer(const Duration(minutes: 2), () {
        backupData();
      });
    }
  }

  Future<String> _serialize(
    Future<String> Function(
      String uid,
      DocumentReference<Map<String, dynamic>> latest,
    )
    action,
  ) {
    final uid = _owner;
    if (uid == null || _firestore == null) {
      return Future.value(
        'Cloud sync unavailable. Sign in on a supported device.',
      );
    }
    final latest = _firestore
        .collection('users')
        .doc(uid)
        .collection('backups')
        .doc('latest');
    final next = _tail.then((_) async {
      if (_owner != uid) return 'Account changed. Sync cancelled.';
      final status = _ref.read(syncStateProvider.notifier);
      status.setSyncing(true);
      try {
        return await action(uid, latest);
      } on FormatException {
        return 'Backup incomplete or invalid. Check your saved copy.';
      } on FirebaseException catch (e) {
        _scheduleRetry(uid);
        return 'Sync failed (${e.code}). Check your connection and permissions.';
      } catch (e) {
        _scheduleRetry(uid);
        return 'Sync failed (${e.runtimeType}). Check your connection and permissions.';
      } finally {
        if (!_disposed) status.setSyncing(false);
      }
    });
    _tail = next.then<void>((_) {}, onError: (Object _) {});
    return next;
  }

  Map<String, dynamic> _snapshot(Isar db) => {
    'profiles': db.profiles
        .where()
        .findAllSync()
        .map((x) => x.toMap())
        .toList(),
    'semesters': db.semesters
        .where()
        .findAllSync()
        .map((x) => x.toMap())
        .toList(),
    'subjects': db.subjects
        .where()
        .findAllSync()
        .map((x) => x.toMap())
        .toList(),
    'attendances': db.attendances
        .where()
        .findAllSync()
        .map((x) => x.toMap())
        .toList(),
    'schedules': db.schedules
        .where()
        .findAllSync()
        .map((x) => x.toMap())
        .toList(),
    'tasks': db.academicTasks
        .where()
        .findAllSync()
        .map((x) => x.toMap())
        .toList(),
    'history': db.attendanceHistorys
        .where()
        .findAllSync()
        .map((x) => x.toMap())
        .toList(),
    'profile': _prefs.getInt(
      PreferencesService.keyActiveProfileId,
      defaultValue: 1,
    ),
    'semester': _prefs.getInt(
      PreferencesService.keyActiveSemesterId,
      defaultValue: 1,
    ),
  };

  String _revision(Map<String, dynamic>? data) {
    if (data == null) return '';
    final revision = data['revision'];
    if (revision == null) return 'legacy-${data['lastSynced']}';
    if (revision is! String) throw const FormatException('Bad revision');
    return revision;
  }

  String? _conflictingRevision;
  String? get conflictingRevision => _conflictingRevision;
  Future<String> backupData({String? confirmedRevision}) => _serialize((
    uid,
    latest,
  ) async {
    final db = _isar!;
    final version = _changes;
    final data = db.txnSync(() => _snapshot(db));
    final profiles = data['profiles'] as List;
    if (profiles.isEmpty || (data['semesters'] as List).isEmpty) {
      return 'Create a profile and semester before syncing.';
    }
    validateSnapshot(data);
    final profile = profiles.firstWhere(
      (p) => p['id'] == data['profile'],
      orElse: () => profiles.first,
    );
    final bytes = utf8.encode(jsonEncode(data));
    final revision = sha256.convert(bytes).toString();
    final known =
        confirmedRevision ?? _prefs.getStringNullable('sync_revision') ?? '';
    final chunks = latest.collection('chunks');
    const size = 512 * 1024;
    final count = (bytes.length + size - 1) ~/ size;
    if (count > 64) return 'Backup exceeds 32 MiB. Export a local copy.';
    final outcome = await _firestore!.runTransaction<String>((tx) async {
      final remote = (await tx.get(latest)).data();
      if (_owner != uid) throw StateError('Account changed');
      if (_revision(remote) == revision) return 'ok';
      if (_revision(remote) != known) {
        _conflictingRevision = _revision(remote);
        return 'Cloud data differs. Export local changes before restoring the cloud copy.';
      }
      if (bytes.length > 8 * 1024 * 1024) {
        return 'Backup too large for one atomic write. Export a local copy.';
      }
      for (var i = 0; i < count; i++) {
        tx.set(chunks.doc('$revision-$i'), {
          'data': Blob(
            Uint8List.fromList(
              bytes.sublist(i * size, min((i + 1) * size, bytes.length)),
            ),
          ),
        });
      }
      // Keep one previous generation for recovery. Delete only older chunks.
      for (final id in obsoleteChunkIds(remote, revision)) {
        tx.delete(chunks.doc(id));
      }
      tx.set(latest, {
        'previousRevision': remote?['revision'],
        'previousCount': remote?['count'],
        'uid': uid,
        'schema': 2,
        'revision': revision,
        'count': count,
        'lastSynced': FieldValue.serverTimestamp(),
      });
      tx.set(latest.parent.parent!, {
        'name': (profile['name']?.toString().trim().isNotEmpty ?? false)
            ? profile['name'].toString().trim()
            : 'Unknown',
        'email': _auth?.currentUser?.email,
        'branch': profile['branch'],
        'semester': profile['currentSemester'],
        'complete': [
          profile['name'],
          _auth?.currentUser?.email,
          profile['branch'],
          profile['currentSemester'],
        ].every((x) => x != null && x.toString().trim().isNotEmpty),
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
      return 'ok';
    });
    if (_owner != uid) return 'Account changed.';
    if (outcome != 'ok') return outcome;
    _conflictingRevision = null;
    await _prefs.setString('sync_revision', revision);
    if (_owner != uid) return 'Account changed.';
    await _prefs.setString('sync_time', DateTime.now().toIso8601String());
    if (version == _changes && _owner == uid) {
      await _prefs.setBool('sync_pending', false);
    }
    return 'Cloud sync complete!';
  });

  Future<String> restoreData() => _serialize((uid, latest) async {
    final version = _changes;
    final db = _isar!;
    final manifest = (await latest.get(
      const GetOptions(source: Source.server),
    )).data();
    if (manifest == null) return 'No cloud backup found.';
    final revision = _revision(manifest);
    final legacy = manifest['schema'] == null;
    Map<String, dynamic> data;
    if (legacy) {
      data = {...manifest, 'history': []};
    } else {
      final count = manifest['count'];
      if (manifest['schema'] != 2 ||
          manifest['uid'] != uid ||
          count is! int ||
          count < 1 ||
          count > 64 ||
          !RegExp(r'^[a-f0-9]{64}$').hasMatch(revision)) {
        throw const FormatException();
      }
      final bytes = BytesBuilder(copy: false);
      for (var i = 0; i < count; i++) {
        final doc = await latest
            .collection('chunks')
            .doc('$revision-$i')
            .get(const GetOptions(source: Source.server));
        final rawBlob = doc.data()?['data'];
        if (rawBlob is! Blob) throw const FormatException();
        final blob = rawBlob;
        if (blob.bytes.length > 512 * 1024) throw const FormatException();
        bytes.add(blob.bytes);
      }
      final buffer = bytes.takeBytes();
      if (sha256.convert(buffer).toString() != revision) {
        throw const FormatException();
      }
      data = jsonDecode(utf8.decode(buffer)) as Map<String, dynamic>;
    }
    validateSnapshot(data);
    if (_owner != uid || _changes != version) {
      return 'Local changes detected. Restore cancelled.';
    }
    final previous = db.txnSync(() => _snapshot(db));
    if (legacy && (previous['history'] as List).isNotEmpty) {
      return 'Legacy cloud copy lacks edit history. Export your data first. Restore on a fresh installation.';
    }
    final path = (await getApplicationDocumentsDirectory()).path;
    final rescue = File(
      '$path/${db.name}-before-restore-${DateTime.now().millisecondsSinceEpoch}.json',
    );
    if (_owner != uid) return 'Account changed.';
    final recovery = <String, dynamic>{
      'metadata': <String, dynamic>{
        'version': 1,
        'databaseVersion': AppConfig.databaseVersion,
        'compressionType': 'none',
        'checksum': '',
        'createdAt': DateTime.now().toIso8601String(),
        'platform': Platform.operatingSystem,
        'appVersion': (await PackageInfo.fromPlatform()).version,
      },
      'data': {
        ...previous,
        'attendanceRecords': previous['attendances'],
        'attendanceHistory': previous['history'],
        'settings': _ref.read(settingsProvider).toMap(),
      },
    };
    recovery['metadata']['checksum'] = sha256
        .convert(utf8.encode(jsonEncode(recovery)))
        .toString();
    await rescue.writeAsString(jsonEncode(recovery), flush: true);
    final profiles = (data['profiles'] as List)
        .map((e) => Profile.fromMap(e))
        .toList();
    final semesters = (data['semesters'] as List)
        .map((e) => Semester.fromMap(e))
        .toList();
    final selection = selectRestoreSelection(
      profiles,
      semesters,
      profileId: data['profile'],
      semesterId: data['semester'],
    );
    final profile = selection.profile;
    final semester = selection.semester;
    if (_owner != uid || _changes != version) {
      return 'Local changes detected. Restore cancelled.';
    }
    _restoring = true;
    _pendingDuringRestore = false;
    _timer?.cancel();
    try {
      await db.writeTxn(() async {
        if (_owner != uid || _changes != version) {
          throw StateError('Account or data changed');
        }
        await db.clear();
        await db.profiles.putAll(profiles);
        await db.semesters.putAll(semesters);
        await db.subjects.putAll(
          (data['subjects'] as List).map((e) => Subject.fromMap(e)).toList(),
        );
        final restoredAttendance = (data['attendances'] as List)
            .map((e) => Attendance.fromMap(e))
            .toList();
        assignMissingAttendanceSlotKeys(restoredAttendance);
        await db.attendances.putAll(restoredAttendance);
        await db.attendanceHistorys.putAll(
          (data['history'] as List)
              .map((e) => AttendanceHistory.fromMap(e))
              .toList(),
        );
        await db.schedules.putAll(
          (data['schedules'] as List).map((e) => Schedule.fromMap(e)).toList(),
        );
        await db.academicTasks.putAll(
          (data['tasks'] as List).map((e) => AcademicTask.fromMap(e)).toList(),
        );
      });
      if (_owner != uid) return 'Account changed.';
      await Future.wait([
        _prefs.setInt(PreferencesService.keyActiveProfileId, profile.id),
        _prefs.setInt(PreferencesService.keyActiveSemesterId, semester.id),
        _prefs.setString('sync_revision', revision),
        _prefs.setBool('sync_pending', false),
      ]);
      await WidgetService.instance.updateWidget();
      // Refresh live providers immediately so restored settings and active
      // semester appear without forcing an app restart.
      _ref.invalidate(settingsProvider);
      _ref.invalidate(semesterStateProvider);
      // Rescue snapshots are full-database JSON: keep only the newest two.
      try {
        final dir = Directory(path);
        final rescues =
            dir
                .listSync()
                .whereType<File>()
                .where(
                  (f) =>
                      f.path.contains('/${db.name}-before-restore-') &&
                      f.path.endsWith('.json'),
                )
                .toList()
              ..sort((a, b) => b.path.compareTo(a.path));
        for (final old in rescues.skip(2)) {
          await old.delete().catchError((_) => old);
        }
      } catch (_) {}
      return 'Restore complete!';
    } finally {
      _restoring = false;
      // A genuine edit that landed while restore suppressed scheduling
      // must still upload afterwards.
      if (_pendingDuringRestore) {
        _pendingDuringRestore = false;
        _schedule();
      }
    }
  });
}

/// Picks the active profile/semester for a restored snapshot without
/// crashing when the stored profile owns no semester (FEAT-65): fall back
/// to the first semester and *its* profile so the pair stays consistent.
/// Callers must run [validateSnapshot] first (non-empty profiles/semesters,
/// every semester's profile exists).
({Profile profile, Semester semester}) selectRestoreSelection(
  List<Profile> profiles,
  List<Semester> semesters, {
  required Object? profileId,
  required Object? semesterId,
}) {
  final preferred = profiles.where((p) => p.id == profileId).firstOrNull;
  if (preferred != null) {
    final owned = semesters.where((s) => s.profileId == preferred.id);
    final semester =
        owned.where((s) => s.id == semesterId).firstOrNull ?? owned.firstOrNull;
    if (semester != null) return (profile: preferred, semester: semester);
  }
  final semester = semesters.first;
  final profile = profiles.firstWhere((p) => p.id == semester.profileId);
  return (profile: profile, semester: semester);
}

void validateSnapshot(Map<String, dynamic> data) {
  final ids = <String, Set<int>>{};
  for (final key in [
    'profiles',
    'semesters',
    'subjects',
    'attendances',
    'history',
    'schedules',
    'tasks',
  ]) {
    final rows = data[key];
    if (rows is! List) throw FormatException('Missing $key');
    final seen = ids[key] = <int>{};
    for (final item in rows) {
      if (item is! Map<String, dynamic> ||
          item['id'] is! int ||
          item['id'] <= 0 ||
          !seen.add(item['id'] as int)) {
        throw FormatException('Invalid $key record');
      }
      if (key == 'profiles') continue;
      if (key == 'semesters') {
        if (!ids['profiles']!.contains(item['profileId'])) {
          throw const FormatException('Missing profile');
        }
      } else {
        if (!ids['semesters']!.contains(item['semesterId'])) {
          throw const FormatException('Missing semester');
        }
        if (['attendances', 'history', 'schedules'].contains(key) &&
            !ids['subjects']!.contains(item['subjectId'])) {
          throw const FormatException('Missing subject');
        }
        if (key == 'history' &&
            !ids['attendances']!.contains(item['attendanceId'])) {
          throw const FormatException('Missing attendance');
        }
      }
    }
  }
  if (ids['profiles']!.isEmpty || ids['semesters']!.isEmpty) {
    throw const FormatException('Empty backup');
  }
}

/// Chunk document IDs of the generation older than the previous one.
/// When the stored count is missing/invalid the full 0..63 range is
/// deleted (non-existent docs are a no-op) so the manifest overwrite
/// cannot orphan chunks by losing their pointer.
List<String> obsoleteChunkIds(
  Map<String, dynamic>? remote,
  String newRevision,
) {
  final obsolete = remote?['previousRevision'];
  if (obsolete is! String ||
      obsolete == newRevision ||
      obsolete == remote?['revision'] ||
      !RegExp(r'^[a-f0-9]{64}$').hasMatch(obsolete)) {
    return const [];
  }
  final count = remote?['previousCount'];
  final n = (count is int && count >= 1 && count <= 64) ? count : 64;
  return [for (var i = 0; i < n; i++) '$obsolete-$i'];
}

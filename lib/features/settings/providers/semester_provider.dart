import 'dart:async' show unawaited;
import 'package:isar_community/isar.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import '../../../database/database_providers.dart';
import '../../../database/collections/semester_collection.dart';
import '../../../database/collections/profile_collection.dart';
import '../../../database/repositories/semester_repository.dart';
import '../../../services/preferences_service.dart';
import '../../../services/widget_service.dart';
import 'settings_provider.dart';

part 'semester_provider.g.dart';

@Riverpod(keepAlive: true)
class SemesterState extends _$SemesterState {
  @override
  Semester? build() {
    final isar = ref.watch(isarProvider);
    final prefs = PreferencesService.instance;
    final activeSemesterId = prefs.getInt(
      PreferencesService.keyActiveSemesterId,
      defaultValue: 1,
    );

    // Watch the active semester for the current profile
    // Note: We use the synchronous get to populate initial state
    Semester? semester = isar.semesters.getSync(activeSemesterId);

    final profileId = prefs.getInt(
      PreferencesService.keyActiveProfileId,
      defaultValue: 1,
    );
    if (semester == null || semester.profileId != profileId) {
      semester = isar.semesters
          .filter()
          .profileIdEqualTo(profileId)
          .findFirstSync();
      if (semester != null) {
        // Defer async side-effect — can't await inside a sync build()
        Future(
          () => prefs.setInt(
            PreferencesService.keyActiveSemesterId,
            semester!.id,
          ),
        );
      }
    }

    return semester;
  }

  Future<void> updateSemesterDates(
    DateTime startDate,
    DateTime? endDate,
  ) async {
    final current = state;
    if (current == null) return;

    final start = DateTime(startDate.year, startDate.month, startDate.day);
    if (endDate != null &&
        DateTime(endDate.year, endDate.month, endDate.day).isBefore(start)) {
      throw ArgumentError('End date precedes semester start');
    }
    final updated = Semester.fromMap(current.toMap())..startDate = start;
    if (endDate != null) {
      updated.endDate = DateTime(endDate.year, endDate.month, endDate.day);
    } else {
      updated.endDate = null;
    }

    await ref.read(semesterRepositoryProvider).upsertSemester(updated);
    if (state?.id == updated.id) {
      state = updated;
    }
  }

  Future<void> _syncProfileAndWidget(String semesterName) async {
    await ref
        .read(settingsProvider.notifier)
        .updateProfile(currentSemester: semesterName);
    unawaited(WidgetService.instance.updateWidget());
  }

  /// Suggests the next semester name based on existing semesters (e.g.,
  /// `1st Semester` -> `2nd Semester`, `Semester 3` -> `4th Semester`).
  static String suggestNextSemesterName(
    List<Semester> existing, {
    String? currentName,
  }) {
    final numPattern = RegExp(
      r'\b(\d+)\b|(\d+)(?:st|nd|rd|th)\b',
      caseSensitive: false,
    );
    var maxNum = 0;

    void scan(String? raw) {
      if (raw == null) return;
      for (final m in numPattern.allMatches(raw)) {
        final n = int.tryParse(m.group(1) ?? m.group(2) ?? '');
        if (n != null && n > maxNum && n < 20) {
          maxNum = n;
        }
      }
    }

    for (final s in existing) {
      scan(s.name);
    }
    scan(currentName);

    var next = maxNum > 0 ? maxNum + 1 : existing.length + 1;
    String formatOrdinal(int n) {
      if (n <= 8) {
        final suffix = switch (n) {
          1 => 'st',
          2 => 'nd',
          3 => 'rd',
          _ => 'th',
        };
        return '$n$suffix Semester';
      }
      return 'Semester $n';
    }

    final existingNames = existing
        .map((s) => s.name.trim().toLowerCase())
        .toSet();
    var candidate = formatOrdinal(next);
    while (existingNames.contains(candidate.toLowerCase())) {
      next++;
      candidate = formatOrdinal(next);
    }
    return candidate;
  }

  Future<void> updateSemesterName(String name) async {
    final current = state;
    if (current == null) return;
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError.value(name, 'name', 'Semester name is required');
    }
    final updated = Semester.fromMap(current.toMap())..name = trimmed;
    await ref.read(semesterRepositoryProvider).upsertSemester(updated);
    state = await ref.read(semesterRepositoryProvider).getSemester(updated.id);
    await _syncProfileAndWidget(trimmed);
  }

  Future<void> updateSemester(String name, DateTime startDate) async {
    var current = state;
    if (current == null) {
      final isar = ref.read(isarProvider);
      final prefs = PreferencesService.instance;
      final activeProfileId = prefs.getInt(
        PreferencesService.keyActiveProfileId,
        defaultValue: 1,
      );

      // Check if profile exists, if not create default
      var profile = await isar.profiles.get(activeProfileId);
      if (profile == null) {
        profile = Profile()
          ..id = activeProfileId
          ..name = 'Default Profile'
          ..isDefault = true;
        await isar.writeTxn(() async {
          await isar.profiles.put(profile!);
        });
      }

      current = Semester()
        ..profileId = activeProfileId
        ..name = name
        ..startDate = DateTime(startDate.year, startDate.month, startDate.day);

      final newSemId = await ref
          .read(semesterRepositoryProvider)
          .upsertSemester(current);
      current.id = newSemId;

      await prefs.setInt(PreferencesService.keyActiveSemesterId, newSemId);
      state = current;
      await _syncProfileAndWidget(name);
    } else {
      final trimmed = name.trim();
      if (trimmed.isEmpty) {
        throw ArgumentError.value(name, 'name', 'Semester name is required');
      }
      final start = DateTime(startDate.year, startDate.month, startDate.day);
      if (current.endDate != null &&
          DateTime(
            current.endDate!.year,
            current.endDate!.month,
            current.endDate!.day,
          ).isBefore(start)) {
        throw ArgumentError('Semester start is after its end date');
      }
      final updated = Semester.fromMap(current.toMap())
        ..name = trimmed
        ..startDate = start;
      await ref.read(semesterRepositoryProvider).upsertSemester(updated);
      state = await ref
          .read(semesterRepositoryProvider)
          .getSemester(updated.id);
      await _syncProfileAndWidget(trimmed);
    }
  }

  static bool isSemesterEnded(Semester? semester, {DateTime? now}) {
    final end = semester?.endDate;
    if (end == null) return false;
    final refNow = now ?? DateTime.now();
    final today = DateTime(refNow.year, refNow.month, refNow.day);
    final endDay = DateTime(end.year, end.month, end.day);
    return today.isAfter(endDay);
  }

  Future<Semester?> createNextSemester({
    required String name,
    required DateTime startDate,
    DateTime? endDate,
  }) async {
    if (name.trim().isEmpty) {
      throw ArgumentError.value(name, 'name', 'Semester name is required');
    }
    if (endDate != null &&
        DateTime(
          endDate.year,
          endDate.month,
          endDate.day,
        ).isBefore(DateTime(startDate.year, startDate.month, startDate.day))) {
      throw ArgumentError('End date precedes semester start');
    }
    final prefs = PreferencesService.instance;
    final activeProfileId = prefs.getInt(
      PreferencesService.keyActiveProfileId,
      defaultValue: 1,
    );
    final sem = Semester()
      ..profileId = activeProfileId
      ..name = name.trim()
      ..startDate = DateTime(startDate.year, startDate.month, startDate.day)
      ..endDate = endDate != null
          ? DateTime(endDate.year, endDate.month, endDate.day)
          : null;

    final newId = await ref
        .read(semesterRepositoryProvider)
        .upsertSemester(sem);
    sem.id = newId;
    await setActiveSemester(newId);
    return sem;
  }

  /// Clears the active semester (e.g. the last semester was deleted) so
  /// the app stops running on a deleted semester and orphaning new data.
  Future<void> clearActiveSemester() async {
    await PreferencesService.instance.remove(
      PreferencesService.keyActiveSemesterId,
    );
    state = null;
    unawaited(WidgetService.instance.updateWidget());
  }

  Future<bool> setActiveSemester(int id) async {
    final prefs = PreferencesService.instance;
    final selected = await ref.read(semesterRepositoryProvider).getSemester(id);
    if (selected == null ||
        selected.profileId !=
            prefs.getInt(
              PreferencesService.keyActiveProfileId,
              defaultValue: 1,
            )) {
      return false;
    }
    await prefs.setInt(PreferencesService.keyActiveSemesterId, id);
    state = selected;
    await _syncProfileAndWidget(selected.name);
    return true;
  }
}

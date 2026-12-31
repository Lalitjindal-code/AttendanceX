import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../database/database_providers.dart';
import '../../../database/repositories/planner_repository.dart';
import '../../../database/collections/academic_task_collection.dart';

import '../../../core/enums/task_status.dart';

import '../models/planner_filter.dart';

import '../../settings/providers/semester_provider.dart';

final plannerRepositoryProvider = Provider<PlannerRepository>((ref) {
  return PlannerRepository(ref.watch(isarProvider));
});

final plannerTasksProvider = StreamProvider<List<AcademicTask>>((ref) {
  final repo = ref.watch(plannerRepositoryProvider);
  final semester = ref.watch(semesterStateProvider);
  if (semester == null) return Stream.value([]);
  return repo.watchAllTasks(semester.id);
});

final plannerFilterProvider = StateProvider<PlannerFilter>((ref) {
  ref.watch(semesterStateProvider);
  return const PlannerFilter();
});

class PlannerNotifier extends StateNotifier<AsyncValue<void>> {
  final PlannerRepository _repository;
  final Ref ref;

  PlannerNotifier(this._repository, this.ref)
    : super(const AsyncValue.data(null));

  Future<void> _tail = Future.value();

  Future<bool> _write(int semesterId, Future<void> Function() operation) {
    // Serialize writes instead of silently rejecting concurrent toggles.
    final completer = Completer<bool>();
    _tail = _tail.then((_) async {
      if (ref.read(semesterStateProvider)?.id != semesterId) {
        completer.complete(false);
        return;
      }
      state = const AsyncValue.loading();
      try {
        await operation();
        if (mounted) state = const AsyncValue.data(null);
        completer.complete(true);
      } catch (e, st) {
        if (mounted) state = AsyncValue.error(e, st);
        completer.complete(false);
      }
    });
    return completer.future;
  }

  Future<bool> saveTask(AcademicTask task) =>
      _write(task.semesterId, () => _repository.upsertTask(task));
  Future<bool> deleteTask(AcademicTask task) => _write(
    task.semesterId,
    () => _repository.deleteTask(
      task.id,
      semesterId: task.semesterId,
      expected: task.updatedAt,
    ),
  );
  Future<bool> toggleTaskCompletion(AcademicTask task) {
    final updated = AcademicTask.fromMap(task.toMap())
      ..status = task.status == TaskStatus.completed
          ? TaskStatus.pending
          : TaskStatus.completed;
    return saveTask(updated);
  }
}

final plannerNotifierProvider =
    StateNotifierProvider<PlannerNotifier, AsyncValue<void>>((ref) {
      final repo = ref.watch(plannerRepositoryProvider);
      return PlannerNotifier(repo, ref);
    });

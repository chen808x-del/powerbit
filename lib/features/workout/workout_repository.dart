import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/storage/local_database.dart';
import '../plan/training_plan.dart';
import 'workout_log.dart';

final workoutRepositoryProvider = Provider<WorkoutRepository>((ref) {
  return WorkoutRepository(ref.watch(databaseProvider));
});

final workoutBySessionProvider = FutureProvider.family<WorkoutLog?, String>((
  ref,
  sessionId,
) {
  return ref.watch(workoutRepositoryProvider).findBySession(sessionId);
});

final workoutLogsProvider = FutureProvider<List<WorkoutLog>>((ref) {
  return ref.watch(workoutRepositoryProvider).listAsync();
});

final workoutByIdProvider = FutureProvider.family<WorkoutLog?, String>((
  ref,
  workoutId,
) {
  return ref.watch(workoutRepositoryProvider).findById(workoutId);
});

class WorkoutRepository {
  const WorkoutRepository(this.database);

  static const recordKind = 'workout_log';

  final LocalDatabase database;

  WorkoutLog? findSync(String sessionId) {
    final record = database.getRecord('workout_$sessionId');
    return record == null ? null : WorkoutLog.fromJson(record.payload);
  }

  Future<WorkoutLog?> findBySession(String sessionId) async {
    return findSync(sessionId);
  }

  Future<WorkoutLog?> findById(String workoutId) async {
    final record = database.getRecord(workoutId);
    return record == null ? null : WorkoutLog.fromJson(record.payload);
  }

  WorkoutLog startOrResume({
    required TrainingPlan plan,
    required PlanSession session,
  }) {
    final existing = findSync(session.id);
    if (existing != null) return existing;
    final workout = WorkoutLog.fromPlanSession(
      planId: plan.id,
      planName: plan.name,
      session: session,
    );
    save(workout);
    return workout;
  }

  void save(WorkoutLog workout) {
    database.putRecord(
      id: workout.id,
      kind: recordKind,
      payload: workout.copyWith(updatedAt: DateTime.now().toUtc()).toJson(),
    );
  }

  List<WorkoutLog> list() {
    return database
        .listByKind(recordKind)
        .map((record) => WorkoutLog.fromJson(record.payload))
        .toList(growable: false);
  }

  Future<List<WorkoutLog>> listAsync() async => list();

  WorkoutLog? findByDate(DateTime date) {
    final target = DateTime(date.year, date.month, date.day);
    for (final workout in list()) {
      final value = DateTime(
        workout.date.year,
        workout.date.month,
        workout.date.day,
      );
      if (value == target) return workout;
    }
    return null;
  }
}

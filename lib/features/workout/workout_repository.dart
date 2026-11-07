import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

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

  /// Finds the workout linked to [sessionId].
  ///
  /// The canonical id is `workout_<sessionId>`, but copied and blank workouts
  /// use their own record ids, so the session link is also matched directly.
  WorkoutLog? findSync(String sessionId) {
    final record = database.getRecord('workout_$sessionId');
    if (record != null) return WorkoutLog.fromJson(record.payload);
    for (final item in database.listByKind(recordKind)) {
      final workout = WorkoutLog.fromJson(item.payload);
      if (workout.sessionId == sessionId) return workout;
    }
    return null;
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

  /// Creates an extra workout that is not tied to any current plan session.
  ///
  /// Used by the journal when the user logs training on a day without a
  /// planned session.
  WorkoutLog createBlank({required DateTime date, TrainingPlan? plan}) {
    final workout = WorkoutLog(
      id: 'custom_workout_${const Uuid().v4()}',
      planId: plan?.id ?? '',
      sessionId: 'custom_session_${const Uuid().v4()}',
      date: DateTime(date.year, date.month, date.day),
      status: WorkoutStatus.inProgress,
      startedAt: DateTime.now().toUtc(),
      title: plan?.name ?? '力量举训练',
      exercises: const [],
    );
    save(workout);
    return workout;
  }

  /// Removes a workout record without touching the plan session behind it.
  void delete(String workoutId) {
    database.softDelete(workoutId);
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

import 'package:flutter_test/flutter_test.dart';
import 'package:powerlifting_tracker/features/plan/training_plan.dart';
import 'package:powerlifting_tracker/features/journal/training_stats.dart';
import 'package:powerlifting_tracker/features/workout/workout_log.dart';

void main() {
  test('calculates volume and RPE-adjusted estimated 1RM per workout', () {
    final workout = _workout(
      id: 'workout-1',
      date: DateTime(2026, 11, 2),
      exercises: [
        _exercise(
          type: LiftType.squat,
          sets: [_set(100, 5, 8), _set(105, 5, 8)],
        ),
        _exercise(type: LiftType.bench, sets: [_set(80, 5, 8)]),
      ],
    );

    final points = TrainingStats.forLift([workout], LiftType.squat);

    expect(points, hasLength(1));
    expect(points.single.volumeKg, 1025);
    expect(
      points.single.estimatedOneRepMaxKg,
      closeTo(
        TrainingStats.estimateOneRepMax(weightKg: 105, reps: 5, rpe: 8),
        0.001,
      ),
    );
  });

  test('ignores skipped sets and unfinished workouts', () {
    final completed = _workout(
      id: 'completed',
      date: DateTime(2026, 11, 2),
      exercises: [
        _exercise(
          type: LiftType.deadlift,
          sets: [
            _set(150, 3, 8),
            PerformedSet(
              planned: const PlannedSet(weightKg: 200, reps: 3, rpe: 9),
              status: SetStatus.skipped,
            ),
          ],
        ),
      ],
    );
    final inProgress = _workout(
      id: 'in-progress',
      date: DateTime(2026, 11, 3),
      status: WorkoutStatus.inProgress,
      exercises: [
        _exercise(type: LiftType.deadlift, sets: [_set(180, 3, 8)]),
      ],
    );

    final points = TrainingStats.forLift([
      completed,
      inProgress,
    ], LiftType.deadlift);

    expect(points, hasLength(1));
    expect(points.single.volumeKg, 450);
  });

  test('estimated max uses minimum one effective rep', () {
    expect(
      TrainingStats.estimateOneRepMax(weightKg: 100, reps: 1, rpe: 10),
      closeTo(103.333, 0.001),
    );
  });
}

WorkoutLog _workout({
  required String id,
  required DateTime date,
  required List<PerformedExercise> exercises,
  WorkoutStatus status = WorkoutStatus.completed,
}) {
  return WorkoutLog(
    id: id,
    planId: 'plan',
    sessionId: 'session-$id',
    date: date,
    status: status,
    startedAt: date,
    completedAt: status == WorkoutStatus.completed ? date : null,
    exercises: exercises,
  );
}

PerformedExercise _exercise({
  required LiftType type,
  required List<PerformedSet> sets,
}) {
  return PerformedExercise(
    id: '${type.name}-exercise',
    name: type.label,
    type: type,
    sets: sets,
  );
}

PerformedSet _set(double weight, int reps, double rpe) {
  return PerformedSet(
    planned: PlannedSet(weightKg: weight, reps: reps, rpe: rpe),
    actualWeightKg: weight,
    actualReps: reps,
    actualRpe: rpe,
    status: SetStatus.completed,
  );
}

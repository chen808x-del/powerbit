import 'package:flutter_test/flutter_test.dart';
import 'package:powerlifting_tracker/features/journal/body_parts.dart';
import 'package:powerlifting_tracker/features/journal/training_stats.dart';
import 'package:powerlifting_tracker/features/plan/training_plan.dart';
import 'package:powerlifting_tracker/features/workout/workout_log.dart';

void main() {
  test('a pending set with recorded values counts as performed', () {
    final set = PerformedSet(
      planned: const PlannedSet(weightKg: 100, reps: 5, rpe: 8),
      actualWeightKg: 100,
      actualReps: 5,
    );

    expect(set.status, SetStatus.pending);
    expect(set.isPerformed, isTrue);
  });

  test('untouched and skipped sets never count', () {
    const planned = PlannedSet(weightKg: 100, reps: 5, rpe: 8);
    expect(const PerformedSet(planned: planned).isPerformed, isFalse);
    expect(
      const PerformedSet(
        planned: planned,
        status: SetStatus.skipped,
      ).isPerformed,
      isFalse,
    );
    expect(
      const PerformedSet(
        planned: planned,
        status: SetStatus.completed,
      ).isPerformed,
      isTrue,
    );
  });

  test('volume counts recorded pending sets but not empty or skipped ones', () {
    final workout = _workout(
      exercises: [
        _exercise(
          type: LiftType.squat,
          sets: [
            _recorded(100, 5, 8, status: SetStatus.completed),
            _recorded(120, 5, 8),
            const PerformedSet(
              planned: PlannedSet(weightKg: 100, reps: 5, rpe: 8),
            ),
            _recorded(200, 5, 8, status: SetStatus.skipped),
          ],
        ),
      ],
    );

    expect(workoutVolume(workout), 1100);

    final points = TrainingStats.forLift([workout], LiftType.squat);
    expect(points, hasLength(1));
    expect(points.single.volumeKg, 1100);
  });

  test('warm-up sets leave room in the totals, drop sets only add volume', () {
    final workout = _workout(
      exercises: [
        _exercise(
          type: LiftType.squat,
          sets: [
            PerformedSet(
              planned: const PlannedSet(weightKg: 60, reps: 5, rpe: 5),
              actualWeightKg: 60,
              actualReps: 5,
              actualRpe: 5,
              status: SetStatus.completed,
              isWarmup: true,
            ),
            PerformedSet(
              planned: const PlannedSet(weightKg: 100, reps: 5, rpe: 8),
              actualWeightKg: 100,
              actualReps: 5,
              actualRpe: 8,
              status: SetStatus.completed,
              dropSets: const [
                PerformedDropSet(id: 'drop-a', weightKg: 80, reps: 8),
              ],
            ),
          ],
        ),
      ],
    );

    // 100 * 5 working reps plus 80 * 8 drop reps; the warm-up adds nothing.
    expect(workoutVolume(workout), 1140);
    final points = TrainingStats.forLift([workout], LiftType.squat);
    expect(points.single.volumeKg, 1140);
  });

  test('unfinished workouts stay out of the statistics', () {
    final workout = _workout(
      status: WorkoutStatus.inProgress,
      exercises: [
        _exercise(type: LiftType.bench, sets: [_recorded(80, 5, 8)]),
      ],
    );

    expect(TrainingStats.forLift([workout], LiftType.bench), isEmpty);
  });
}

WorkoutLog _workout({
  required List<PerformedExercise> exercises,
  WorkoutStatus status = WorkoutStatus.completed,
}) {
  final date = DateTime(2026, 11, 7);
  return WorkoutLog(
    id: 'workout-rule',
    planId: 'plan',
    sessionId: 'session-rule',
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
    id: '${type.name}-rule',
    name: type.label,
    type: type,
    sets: sets,
  );
}

PerformedSet _recorded(
  double weight,
  int reps,
  double rpe, {
  SetStatus status = SetStatus.pending,
}) {
  return PerformedSet(
    planned: PlannedSet(weightKg: weight, reps: reps, rpe: rpe),
    actualWeightKg: weight,
    actualReps: reps,
    actualRpe: rpe,
    status: status,
  );
}

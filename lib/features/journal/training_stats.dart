import '../plan/training_plan.dart';
import '../workout/workout_log.dart';

class TrainingPoint {
  const TrainingPoint({
    required this.date,
    required this.volumeKg,
    required this.estimatedOneRepMaxKg,
    required this.workoutId,
  });

  final DateTime date;
  final double volumeKg;
  final double estimatedOneRepMaxKg;
  final String workoutId;
}

abstract final class TrainingStats {
  static List<TrainingPoint> forLift(List<WorkoutLog> workouts, LiftType lift) {
    final points = <TrainingPoint>[];
    for (final workout in workouts) {
      if (workout.status != WorkoutStatus.completed) continue;
      var volume = 0.0;
      var bestEstimate = 0.0;
      for (final exercise in workout.exercises.where(
        (exercise) => exercise.type == lift,
      )) {
        for (final set in exercise.sets.where(
          (set) => set.status == SetStatus.completed,
        )) {
          final weight = set.actualWeightKg ?? set.planned.weightKg;
          final reps = set.actualReps ?? set.planned.reps;
          final rpe = set.actualRpe ?? set.planned.rpe;
          if (weight <= 0 || reps <= 0) continue;
          volume += weight * reps;
          final estimate = estimateOneRepMax(
            weightKg: weight,
            reps: reps,
            rpe: rpe,
          );
          if (estimate > bestEstimate) bestEstimate = estimate;
        }
      }
      if (volume > 0) {
        points.add(
          TrainingPoint(
            date: workout.date,
            volumeKg: volume,
            estimatedOneRepMaxKg: bestEstimate,
            workoutId: workout.id,
          ),
        );
      }
    }
    points.sort((a, b) => a.date.compareTo(b.date));
    return points;
  }

  static double estimateOneRepMax({
    required double weightKg,
    required int reps,
    required double rpe,
  }) {
    final effectiveReps = (reps + (10 - rpe)).clamp(1.0, 15.0);
    return weightKg * (1 + effectiveReps / 30);
  }
}

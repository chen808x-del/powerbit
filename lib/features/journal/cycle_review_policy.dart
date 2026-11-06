import '../plan/training_plan.dart';
import '../workout/workout_log.dart';

bool canGenerateCycleReview({
  required TrainingPlan plan,
  required List<WorkoutLog> workouts,
  required DateTime now,
}) {
  final start = DateTime(
    plan.startDate.year,
    plan.startDate.month,
    plan.startDate.day,
  );
  final today = DateTime(now.year, now.month, now.day);
  if (today.difference(start).inDays < 7) return false;
  return workouts.any(
    (workout) =>
        workout.planId == plan.id && workout.status == WorkoutStatus.completed,
  );
}

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../plan/training_plan.dart';
import 'workout_log.dart';

class WorkoutCopyService {
  const WorkoutCopyService();

  WorkoutLog fromWorkout({
    required WorkoutLog source,
    required DateTime targetDate,
    String? id,
    String? sessionId,
    String? planId,
  }) {
    return WorkoutLog(
      id: id ?? 'copied_workout_${const Uuid().v4()}',
      planId: planId ?? source.planId,
      sessionId: sessionId ?? 'copied_session_${const Uuid().v4()}',
      date: _dateOnly(targetDate),
      status: WorkoutStatus.inProgress,
      startedAt: DateTime.now().toUtc(),
      title: source.title,
      exercises: [
        for (final exercise in source.exercises)
          PerformedExercise(
            id: exercise.id,
            name: exercise.name,
            type: exercise.type,
            planned: exercise.planned,
            notes: '',
            restSeconds: exercise.restSeconds,
            sets: [
              for (final set in exercise.sets)
                PerformedSet(
                  planned: set.planned,
                  actualWeightKg: set.actualWeightKg ?? set.planned.weightKg,
                  actualReps: set.actualReps ?? set.planned.reps,
                  actualRpe: set.actualRpe ?? set.planned.rpe,
                  wasAdded: set.wasAdded,
                ),
            ],
          ),
      ],
    );
  }

  WorkoutLog fromSession({
    required TrainingPlan plan,
    required PlanSession source,
    required DateTime targetDate,
    String? id,
    String? sessionId,
  }) {
    return WorkoutLog(
      id: id ?? 'copied_workout_${const Uuid().v4()}',
      planId: plan.id,
      sessionId: sessionId ?? 'copied_session_${const Uuid().v4()}',
      date: _dateOnly(targetDate),
      status: WorkoutStatus.inProgress,
      startedAt: DateTime.now().toUtc(),
      title: plan.name,
      exercises: [
        for (final exercise in source.exercises)
          PerformedExercise(
            id: exercise.id,
            name: exercise.name,
            type: exercise.type,
            notes: '',
            planned: true,
            sets: [
              for (final set in exercise.sets)
                PerformedSet(
                  planned: set,
                  actualWeightKg: set.weightKg,
                  actualReps: set.reps,
                  actualRpe: set.rpe,
                ),
            ],
          ),
      ],
    );
  }

  PlanSession copyPlanSession({
    required PlanSession target,
    required PlanSession source,
    required DateTime targetDate,
  }) {
    return PlanSession(
      id: target.id,
      week: target.week,
      date: _dateOnly(targetDate),
      isDeload: target.isDeload,
      phase: source.phase,
      exercises: [
        for (final exercise in source.exercises)
          PlanExercise(
            id: exercise.id,
            name: exercise.name,
            type: exercise.type,
            notes: '',
            sets: [
              for (final set in exercise.sets)
                PlannedSet(
                  weightKg: set.weightKg,
                  reps: set.reps,
                  rpe: set.rpe,
                ),
            ],
          ),
      ],
    );
  }

  PlanSession newPlanSession({
    required TrainingPlan plan,
    required PlanSession source,
    required DateTime targetDate,
  }) {
    final start = _dateOnly(plan.startDate);
    final target = _dateOnly(targetDate);
    final week = (target.difference(start).inDays ~/ 7 + 1).clamp(
      1,
      plan.weeks,
    );
    return PlanSession(
      id: 'copied_session_${const Uuid().v4()}',
      week: week,
      date: target,
      isDeload: false,
      phase: source.phase,
      exercises: [
        for (final exercise in source.exercises)
          PlanExercise(
            id: exercise.id,
            name: exercise.name,
            type: exercise.type,
            notes: '',
            sets: [
              for (final set in exercise.sets)
                PlannedSet(
                  weightKg: set.weightKg,
                  reps: set.reps,
                  rpe: set.rpe,
                ),
            ],
          ),
      ],
    );
  }

  PlanSession sourceFromWorkout(WorkoutLog workout, {String? id}) {
    return PlanSession(
      id: id ?? 'copied_source_${const Uuid().v4()}',
      week: 1,
      date: _dateOnly(workout.date),
      isDeload: false,
      exercises: [
        for (final exercise in workout.exercises)
          PlanExercise(
            id: exercise.id,
            name: exercise.name,
            type: exercise.type,
            sets: [
              for (final set in exercise.sets)
                PlannedSet(
                  weightKg: set.actualWeightKg ?? set.planned.weightKg,
                  reps: set.actualReps ?? set.planned.reps,
                  rpe: set.actualRpe ?? set.planned.rpe,
                ),
            ],
          ),
      ],
    );
  }

  static DateTime _dateOnly(DateTime value) {
    return DateTime(value.year, value.month, value.day);
  }
}

final workoutCopyServiceProvider = Provider<WorkoutCopyService>((ref) {
  return const WorkoutCopyService();
});

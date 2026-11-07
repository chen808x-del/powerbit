import '../plan/training_plan.dart';
import '../workout/workout_log.dart';

abstract final class BodyParts {
  static List<String> forWorkout(WorkoutLog workout) {
    final parts = <String>{};
    for (final exercise in workout.exercises) {
      parts.add(forExercise(exercise.name, exercise.type));
    }
    return parts.toList(growable: false);
  }

  static List<String> forPlanSession(PlanSession session) {
    return session.exercises
        .map((exercise) => forExercise(exercise.name, exercise.type))
        .toSet()
        .toList(growable: false);
  }

  static String forExercise(String name, LiftType type) {
    if (type == LiftType.squat) return '腿';
    if (type == LiftType.bench) return '胸';
    if (type == LiftType.deadlift) return '背';

    const rules = <String, List<String>>{
      '二头': ['二头', '弯举'],
      '三头': ['三头', '臂屈伸', '下压'],
      '肩': ['肩', '推举', '侧平举', '前平举'],
      '腿': ['腿', '深蹲', '腿举', '臀', '弓箭步'],
      '胸': ['胸', '卧推', '飞鸟', '夹胸'],
      '背': ['背', '划船', '引体', '下拉', '硬拉'],
    };
    final lower = name.toLowerCase();
    for (final entry in rules.entries) {
      if (entry.value.any(lower.contains)) return entry.key;
    }
    return '其他';
  }
}

double workoutVolume(WorkoutLog workout) {
  var volume = 0.0;
  for (final exercise in workout.exercises) {
    for (final set in exercise.sets) {
      if (set.status != SetStatus.completed) continue;
      final weight = set.actualWeightKg ?? set.planned.weightKg;
      final reps = set.actualReps ?? set.planned.reps;
      if (weight > 0 && reps > 0) {
        volume += weight * reps;
      }
    }
  }
  return volume;
}

double exerciseVolume(PerformedExercise exercise) {
  var volume = 0.0;
  for (final set in exercise.sets) {
    if (set.status != SetStatus.completed) continue;
    final weight = set.actualWeightKg ?? set.planned.weightKg;
    final reps = set.actualReps ?? set.planned.reps;
    if (weight > 0 && reps > 0) {
      volume += weight * reps;
    }
  }
  return volume;
}

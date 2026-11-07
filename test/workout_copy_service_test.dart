import 'package:flutter_test/flutter_test.dart';
import 'package:powerlifting_tracker/features/plan/plan_models.dart';
import 'package:powerlifting_tracker/features/plan/training_plan.dart';
import 'package:powerlifting_tracker/features/workout/workout_copy_service.dart';
import 'package:powerlifting_tracker/features/workout/workout_log.dart';

void main() {
  const service = WorkoutCopyService();

  test('copied workout keeps actual values and resets all session state', () {
    final source = WorkoutLog(
      id: 'source',
      planId: 'plan',
      sessionId: 'session',
      date: DateTime(2026, 11, 1),
      status: WorkoutStatus.completed,
      startedAt: DateTime.utc(2026, 11, 1, 8),
      completedAt: DateTime.utc(2026, 11, 1, 9),
      title: '卧推日',
      feeling: WorkoutFeeling.hard,
      comment: '训练备注',
      elapsedSeconds: 3600,
      exercises: const [
        PerformedExercise(
          id: 'bench',
          name: '卧推',
          type: LiftType.bench,
          notes: '动作备注',
          sets: [
            PerformedSet(
              planned: PlannedSet(weightKg: 80, reps: 5, rpe: 7),
              actualWeightKg: 85,
              actualReps: 4,
              actualRpe: 8.5,
              status: SetStatus.completed,
              note: '组备注',
            ),
            PerformedSet(
              planned: PlannedSet(weightKg: 80, reps: 5, rpe: 7),
              status: SetStatus.skipped,
            ),
          ],
        ),
      ],
    );

    final copied = service.fromWorkout(
      source: source,
      targetDate: DateTime(2026, 12, 3, 18),
    );

    expect(copied.date, DateTime(2026, 12, 3));
    expect(copied.status, WorkoutStatus.inProgress);
    expect(copied.completedAt, isNull);
    expect(copied.feeling, isNull);
    expect(copied.comment, isNull);
    expect(copied.timerRunningSince, isNull);
    expect(copied.elapsedSeconds, 0);
    expect(copied.exercises.single.notes, isEmpty);
    expect(copied.exercises.single.sets.first.status, SetStatus.pending);
    expect(copied.exercises.single.sets.first.note, isEmpty);
    expect(copied.exercises.single.sets.first.actualWeightKg, 85);
    expect(copied.exercises.single.sets.first.actualReps, 4);
    expect(copied.exercises.single.sets.first.actualRpe, 8.5);
    expect(copied.exercises.single.sets.last.status, SetStatus.pending);
    expect(copied.exercises.single.sets.last.actualWeightKg, 80);
  });

  test('planned session copies values as pending without notes', () {
    final plan = _plan();
    final source = PlanSession(
      id: 'source-session',
      week: 1,
      date: DateTime(2026, 11, 9),
      isDeload: false,
      phase: '储备期',
      exercises: const [
        PlanExercise(
          id: 'squat',
          name: '深蹲',
          type: LiftType.squat,
          notes: '不要复制',
          sets: [PlannedSet(weightKg: 120, reps: 3, rpe: 8)],
        ),
      ],
    );

    final copied = service.fromSession(
      plan: plan,
      source: source,
      targetDate: DateTime(2026, 12, 5),
    );

    expect(copied.status, WorkoutStatus.inProgress);
    expect(copied.exercises.single.notes, isEmpty);
    expect(copied.exercises.single.sets.single.status, SetStatus.pending);
    expect(copied.exercises.single.sets.single.actualWeightKg, 120);
    expect(copied.exercises.single.sets.single.actualReps, 3);
    expect(copied.exercises.single.sets.single.actualRpe, 8);
  });

  test('new copied plan session gets an independent id and target date', () {
    final plan = _plan();
    final source = PlanSession(
      id: 'source-session',
      week: 1,
      date: DateTime(2026, 11, 9),
      isDeload: false,
      exercises: const [
        PlanExercise(
          id: 'deadlift',
          name: '硬拉',
          type: LiftType.deadlift,
          notes: '说明',
          sets: [PlannedSet(weightKg: 160, reps: 3, rpe: 8.5)],
        ),
      ],
    );

    final copied = service.newPlanSession(
      plan: plan,
      source: source,
      targetDate: DateTime(2026, 11, 20),
    );

    expect(copied.id, isNot(source.id));
    expect(copied.date, DateTime(2026, 11, 20));
    expect(copied.exercises.single.notes, isEmpty);
    expect(copied.exercises.single.sets.single.weightKg, 160);
  });
}

TrainingPlan _plan() {
  final now = DateTime.utc(2026, 11, 1);
  return TrainingPlan(
    id: 'plan',
    name: '测试计划',
    status: TrainingPlanStatus.active,
    weeks: 4,
    startDate: DateTime(2026, 11, 9),
    scheduleMode: PlanScheduleMode.interval,
    trainingDaysPerWeek: 1,
    trainingWeekdays: const {},
    deloadEvery: null,
    sessions: const [],
    cycleSummary: '',
    createdAt: now,
    updatedAt: now,
  );
}

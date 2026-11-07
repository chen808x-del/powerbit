import 'package:flutter_test/flutter_test.dart';
import 'package:powerlifting_tracker/core/storage/local_database.dart';
import 'package:powerlifting_tracker/features/plan/plan_models.dart';
import 'package:powerlifting_tracker/features/plan/training_plan.dart';
import 'package:powerlifting_tracker/features/workout/workout_log.dart';
import 'package:powerlifting_tracker/features/workout/workout_repository.dart';

void main() {
  test('starts, resumes and saves performed sets without losing state', () {
    final database = LocalDatabase.inMemory();
    addTearDown(database.close);
    final repository = WorkoutRepository(database);
    final now = DateTime.now().toUtc();
    final session = PlanSession(
      id: 'session-1',
      week: 1,
      date: DateTime.now(),
      isDeload: false,
      exercises: const [
        PlanExercise(
          id: 'squat',
          name: '深蹲',
          type: LiftType.squat,
          sets: [
            PlannedSet(weightKg: 100, reps: 5, rpe: 8),
            PlannedSet(weightKg: 105, reps: 5, rpe: 8.5),
          ],
        ),
      ],
    );
    final plan = TrainingPlan(
      id: 'plan-1',
      name: '计划',
      status: TrainingPlanStatus.active,
      weeks: 4,
      startDate: session.date,
      scheduleMode: PlanScheduleMode.interval,
      trainingDaysPerWeek: 1,
      trainingWeekdays: const {},
      deloadEvery: null,
      sessions: [session],
      cycleSummary: '',
      createdAt: now,
      updatedAt: now,
    );

    final started = repository.startOrResume(plan: plan, session: session);
    final resumed = repository.startOrResume(plan: plan, session: session);
    expect(resumed.startedAt, started.startedAt);

    final exercise = started.exercises.single;
    final sets = [...exercise.sets];
    sets[0] = sets[0].copyWith(
      actualWeightKg: 102.5,
      actualReps: 5,
      actualRpe: 8,
      status: SetStatus.completed,
    );
    repository.save(
      started.copyWith(exercises: [exercise.copyWith(sets: sets)]),
    );

    final restored = repository.findSync(session.id)!;
    expect(restored.exercises.single.sets.first.actualWeightKg, 102.5);
    expect(restored.exercises.single.sets.first.status, SetStatus.completed);
    expect(restored.exercises.single.sets.last.status, SetStatus.pending);
  });

  test('saves workout feeling and comment', () {
    final database = LocalDatabase.inMemory();
    addTearDown(database.close);
    final repository = WorkoutRepository(database);
    final now = DateTime.now().toUtc();
    final session = PlanSession(
      id: 'session-2',
      week: 1,
      date: DateTime.now(),
      isDeload: false,
      exercises: const [
        PlanExercise(
          id: 'bench',
          name: '卧推',
          type: LiftType.bench,
          sets: [PlannedSet(weightKg: 70, reps: 5, rpe: 8)],
        ),
      ],
    );
    final plan = TrainingPlan(
      id: 'plan-2',
      name: '计划',
      status: TrainingPlanStatus.active,
      weeks: 4,
      startDate: session.date,
      scheduleMode: PlanScheduleMode.interval,
      trainingDaysPerWeek: 1,
      trainingWeekdays: const {},
      deloadEvery: null,
      sessions: [session],
      cycleSummary: '',
      createdAt: now,
      updatedAt: now,
    );
    var workout = repository.startOrResume(plan: plan, session: session);
    workout = workout.copyWith(
      status: WorkoutStatus.completed,
      completedAt: now,
      feeling: WorkoutFeeling.medium,
      comment: '卧推节奏稳定',
    );
    repository.save(workout);

    final restored = repository.findSync(session.id)!;
    expect(restored.status, WorkoutStatus.completed);
    expect(restored.feeling, WorkoutFeeling.medium);
    expect(restored.comment, '卧推节奏稳定');
  });

  test('training timer can start, pause and resume without losing time', () {
    final startedAt = DateTime.utc(2026, 11, 7, 8);
    final workout = WorkoutLog(
      id: 'timer-workout',
      planId: 'plan',
      sessionId: 'session',
      date: startedAt,
      status: WorkoutStatus.inProgress,
      startedAt: startedAt,
      exercises: const [],
    );

    expect(
      workout.elapsedAt(startedAt.add(const Duration(hours: 1))),
      Duration.zero,
    );
    final running = workout.startTimer(
      startedAt.add(const Duration(minutes: 1)),
    );
    expect(
      running.elapsedAt(startedAt.add(const Duration(minutes: 2))),
      const Duration(minutes: 1),
    );
    final paused = running.pauseTimer(
      startedAt.add(const Duration(minutes: 3)),
    );
    expect(paused.elapsedSeconds, 120);
    expect(
      paused.elapsedAt(startedAt.add(const Duration(hours: 1))),
      const Duration(minutes: 2),
    );
    final resumed = paused.startTimer(
      startedAt.add(const Duration(minutes: 5)),
    );
    expect(
      resumed.elapsedAt(startedAt.add(const Duration(minutes: 6))),
      const Duration(minutes: 3),
    );
  });
}

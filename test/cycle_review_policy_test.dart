import 'package:flutter_test/flutter_test.dart';
import 'package:powerlifting_tracker/features/journal/cycle_review_policy.dart';
import 'package:powerlifting_tracker/features/plan/plan_models.dart';
import 'package:powerlifting_tracker/features/plan/training_plan.dart';
import 'package:powerlifting_tracker/features/workout/workout_log.dart';

void main() {
  final plan = TrainingPlan(
    id: 'plan',
    name: '计划',
    status: TrainingPlanStatus.active,
    weeks: 4,
    startDate: DateTime(2026, 11, 1),
    scheduleMode: PlanScheduleMode.interval,
    trainingDaysPerWeek: 1,
    trainingWeekdays: const {},
    deloadEvery: null,
    sessions: const [],
    cycleSummary: '',
    createdAt: DateTime(2026, 10, 31),
    updatedAt: DateTime(2026, 10, 31),
  );
  final workout = WorkoutLog(
    id: 'workout',
    planId: 'plan',
    sessionId: 'session',
    date: DateTime(2026, 11, 2),
    status: WorkoutStatus.completed,
    startedAt: DateTime(2026, 11, 2),
    exercises: const [],
  );

  test('unlocks only after seven days and completed training data', () {
    expect(
      canGenerateCycleReview(
        plan: plan,
        workouts: [workout],
        now: DateTime(2026, 11, 7),
      ),
      isFalse,
    );
    expect(
      canGenerateCycleReview(
        plan: plan,
        workouts: [workout],
        now: DateTime(2026, 11, 8),
      ),
      isTrue,
    );
    expect(
      canGenerateCycleReview(
        plan: plan,
        workouts: const [],
        now: DateTime(2026, 11, 8),
      ),
      isFalse,
    );
  });
}

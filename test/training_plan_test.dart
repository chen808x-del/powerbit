import 'package:flutter_test/flutter_test.dart';
import 'package:powerlifting_tracker/features/plan/plan_models.dart';
import 'package:powerlifting_tracker/features/plan/training_plan.dart';

void main() {
  test('training plan serialization preserves sessions and lock state', () {
    final now = DateTime.utc(2026, 11, 6);
    final plan = TrainingPlan(
      id: 'plan-1',
      name: '测试计划',
      status: TrainingPlanStatus.active,
      weeks: 4,
      startDate: DateTime(2026, 11, 2),
      scheduleMode: PlanScheduleMode.weekdays,
      trainingDaysPerWeek: 2,
      trainingWeekdays: {1, 4},
      deloadEvery: 4,
      cycleSummary: '储备期',
      createdAt: now,
      updatedAt: now,
      sessions: [
        PlanSession(
          id: 'session-1',
          week: 1,
          date: DateTime(2026, 11, 2),
          isDeload: false,
          phase: '储备期',
          isLocked: true,
          exercises: const [
            PlanExercise(
              id: 'exercise-1',
              name: '深蹲',
              type: LiftType.squat,
              sets: [PlannedSet(weightKg: 100, reps: 5, rpe: 8)],
            ),
          ],
        ),
      ],
    );

    final restored = TrainingPlan.fromJson(plan.toJson());

    expect(restored.name, '测试计划');
    expect(restored.sessions.single.exercises.single.sets.single.weightKg, 100);
    expect(restored.sessionOn(DateTime(2026, 11, 2, 12)), isNotNull);
    expect(restored.sessionOn(DateTime(2026, 11, 3)), isNull);
  });
}

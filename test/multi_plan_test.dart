import 'package:flutter_test/flutter_test.dart';
import 'package:powerlifting_tracker/core/storage/local_database.dart';
import 'package:powerlifting_tracker/features/plan/plan_models.dart';
import 'package:powerlifting_tracker/features/plan/plan_repository.dart';
import 'package:powerlifting_tracker/features/plan/training_plan.dart';

void main() {
  test('keeps multiple plans while only one is active', () async {
    final database = LocalDatabase.inMemory();
    addTearDown(database.close);
    final repository = PlanRepository(database);
    final planA = _plan('plan-a', 'A计划');
    final planB = _plan('plan-b', 'B计划');

    await repository.activatePlanAt(
      planA,
      startWeek: 1,
      startDate: DateTime(2026, 11, 2),
    );
    await repository.activatePlanAt(
      planB,
      startWeek: 2,
      startDate: DateTime(2026, 11, 16),
    );

    final plans = await repository.loadPlans();
    expect(plans, hasLength(2));
    expect(
      plans.singleWhere((plan) => plan.id == 'plan-a').status,
      TrainingPlanStatus.paused,
    );
    final activeB = plans.singleWhere((plan) => plan.id == 'plan-b');
    expect(activeB.status, TrainingPlanStatus.active);
    expect(
      activeB.sessions
          .where((session) => session.week == 1)
          .every((session) => session.isSkipped),
      isTrue,
    );
    expect(
      activeB.sessions
          .where((session) => session.week == 2)
          .every((session) => !session.date.isBefore(DateTime(2026, 11, 16))),
      isTrue,
    );

    await repository.activatePlanAt(
      plans.singleWhere((plan) => plan.id == 'plan-a'),
      startWeek: 3,
      startDate: DateTime(2026, 12, 7),
    );

    final switched = await repository.loadPlans();
    expect(
      switched.singleWhere((plan) => plan.id == 'plan-a').status,
      TrainingPlanStatus.active,
    );
    expect(
      switched.singleWhere((plan) => plan.id == 'plan-b').status,
      TrainingPlanStatus.paused,
    );
  });
}

TrainingPlan _plan(String id, String name) {
  final now = DateTime.utc(2026, 10, 1);
  final schedule = const PlanScheduleGenerator().generate(
    startDate: DateTime(2026, 11, 2),
    mode: PlanScheduleMode.interval,
    weeks: 4,
    trainingDaysPerWeek: 2,
    weekdays: {},
  );
  return TrainingPlan(
    id: id,
    name: name,
    status: TrainingPlanStatus.pending,
    weeks: 4,
    startDate: DateTime(2026, 11, 2),
    scheduleMode: PlanScheduleMode.interval,
    trainingDaysPerWeek: 2,
    trainingWeekdays: const {},
    deloadEvery: null,
    cycleSummary: '',
    createdAt: now,
    updatedAt: now,
    sessions: [
      for (final day in schedule)
        PlanSession(
          id: '$id-${day.week}-${day.date.millisecondsSinceEpoch}',
          week: day.week,
          date: day.date,
          isDeload: false,
          exercises: const [
            PlanExercise(
              id: 'squat',
              name: '深蹲',
              type: LiftType.squat,
              sets: [PlannedSet(weightKg: 100, reps: 5, rpe: 8)],
            ),
          ],
        ),
    ],
  );
}

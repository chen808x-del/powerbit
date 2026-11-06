import 'package:flutter_test/flutter_test.dart';
import 'package:powerlifting_tracker/core/storage/local_database.dart';
import 'package:powerlifting_tracker/features/plan/plan_models.dart';
import 'package:powerlifting_tracker/features/plan/plan_repository.dart';
import 'package:powerlifting_tracker/features/plan/training_plan.dart';

void main() {
  late LocalDatabase database;
  late PlanRepository repository;
  late TrainingPlan plan;

  setUp(() {
    database = LocalDatabase.inMemory();
    repository = PlanRepository(database);
    final dates = const PlanScheduleGenerator().generate(
      startDate: DateTime(2026, 11, 2),
      mode: PlanScheduleMode.weekdays,
      weeks: 4,
      trainingDaysPerWeek: 2,
      weekdays: {1, 4},
    );
    final now = DateTime.utc(2026, 11, 1);
    plan = TrainingPlan(
      id: 'plan-1',
      name: '测试周期',
      status: TrainingPlanStatus.active,
      weeks: 4,
      startDate: DateTime(2026, 11, 2),
      scheduleMode: PlanScheduleMode.weekdays,
      trainingDaysPerWeek: 2,
      trainingWeekdays: {1, 4},
      deloadEvery: null,
      cycleSummary: '',
      createdAt: now,
      updatedAt: now,
      sessions: [
        for (var index = 0; index < dates.length; index++)
          PlanSession(
            id: 'session-$index',
            week: dates[index].week,
            date: dates[index].date,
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
  });

  tearDown(() {
    database.close();
  });

  test('switching schedule mode preserves session count and content', () {
    final updated = repository.reschedule(
      plan,
      startDate: DateTime(2026, 11, 9),
      mode: PlanScheduleMode.interval,
    );

    expect(updated.sessions, hasLength(plan.sessions.length));
    expect(updated.scheduleMode, PlanScheduleMode.interval);
    expect(updated.startDate, DateTime(2026, 11, 9));
    expect(
      updated.sessions.first.exercises.first.name,
      plan.sessions.first.exercises.first.name,
    );
  });

  test('makeup keeps dates while shift moves current and later sessions', () {
    final makeup = repository.applyMissedAction(
      plan,
      'session-1',
      MissedSessionAction.makeup,
    );
    expect(makeup.sessions[1].isMakeupPending, isTrue);
    expect(makeup.sessions[2].date, plan.sessions[2].date);

    final shifted = repository.applyMissedAction(
      plan,
      'session-1',
      MissedSessionAction.shift,
    );
    expect(
      shifted.sessions[1].date,
      plan.sessions[1].date.add(const Duration(days: 7)),
    );
    expect(shifted.sessions[0].date, plan.sessions[0].date);
    expect(
      shifted.sessions.last.date,
      plan.sessions.last.date.add(const Duration(days: 7)),
    );
  });

  test('skip marks only the selected session and saves it', () async {
    final updated = repository.applyMissedAction(
      plan,
      'session-2',
      MissedSessionAction.skip,
    );

    expect(updated.sessions[2].isSkipped, isTrue);
    expect(updated.sessions[1].isSkipped, isFalse);

    await repository.updatePlan(updated);
    final stored = repository.loadActivePlan();
    expect((await stored)!.sessions[2].isSkipped, isTrue);
  });
}

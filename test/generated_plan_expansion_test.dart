import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:powerlifting_tracker/core/storage/local_database.dart';
import 'package:powerlifting_tracker/features/plan/generated_plan_page.dart';
import 'package:powerlifting_tracker/features/plan/plan_models.dart';
import 'package:powerlifting_tracker/features/plan/training_plan.dart';

void main() {
  testWidgets('week expansion state survives list scrolling', (tester) async {
    final database = LocalDatabase.inMemory();
    addTearDown(database.close);
    final candidate = _candidatePlan();
    database.putRecord(
      id: 'candidate_plan',
      kind: 'candidate_plan',
      payload: candidate.toJson(),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [databaseProvider.overrideWithValue(database)],
        child: const MaterialApp(home: GeneratedPlanPage()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('第一周深蹲'), findsOneWidget);
    expect(find.text('第二周卧推'), findsNothing);

    await tester.tap(find.text('第1周'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('第2周'));
    await tester.pumpAndSettle();
    expect(find.text('第二周卧推'), findsOneWidget);

    await tester.drag(find.byType(ListView).first, const Offset(0, -700));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView).first, const Offset(0, 700));
    await tester.pumpAndSettle();

    expect(find.text('第一周深蹲'), findsNothing);
    expect(find.text('第二周卧推'), findsOneWidget);
  });
}

TrainingPlan _candidatePlan() {
  final start = DateTime.now().add(const Duration(days: 1));
  final schedule = const PlanScheduleGenerator().generate(
    startDate: start,
    mode: PlanScheduleMode.interval,
    weeks: 6,
    trainingDaysPerWeek: 1,
    weekdays: {},
  );
  final now = DateTime.now().toUtc();
  return TrainingPlan(
    id: 'candidate-expansion',
    name: '展开测试计划',
    status: TrainingPlanStatus.pending,
    weeks: 6,
    startDate: start,
    scheduleMode: PlanScheduleMode.interval,
    trainingDaysPerWeek: 1,
    trainingWeekdays: const {},
    deloadEvery: null,
    cycleSummary: '',
    createdAt: now,
    updatedAt: now,
    sessions: [
      for (final day in schedule)
        PlanSession(
          id: 'week-${day.week}',
          week: day.week,
          date: day.date,
          isDeload: false,
          exercises: [
            PlanExercise(
              id: 'exercise-${day.week}',
              name: day.week == 1
                  ? '第一周深蹲'
                  : day.week == 2
                  ? '第二周卧推'
                  : '第${day.week}周训练',
              type: day.week == 2 ? LiftType.bench : LiftType.squat,
              sets: const [PlannedSet(weightKg: 100, reps: 5, rpe: 8)],
            ),
          ],
        ),
    ],
  );
}

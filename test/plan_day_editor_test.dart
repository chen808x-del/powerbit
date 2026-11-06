import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:powerlifting_tracker/core/storage/local_database.dart';
import 'package:powerlifting_tracker/features/plan/plan_day_editor_page.dart';
import 'package:powerlifting_tracker/features/plan/plan_models.dart';
import 'package:powerlifting_tracker/features/plan/training_plan.dart';

void main() {
  late LocalDatabase database;

  setUp(() {
    database = LocalDatabase.inMemory();
  });

  tearDown(() {
    database.close();
  });

  testWidgets('candidate plan remains editable on its start date', (
    tester,
  ) async {
    final plan = _plan(DateTime.now());
    await tester.pumpWidget(
      ProviderScope(
        overrides: [databaseProvider.overrideWithValue(database)],
        child: MaterialApp(
          home: PlanDayEditorPage(
            plan: plan,
            sessionId: 'session',
            candidate: true,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('修改训练日'), findsOneWidget);
    expect(find.text('完成修改'), findsOneWidget);
    expect(find.text('该训练日已开始，计划内容已锁定'), findsNothing);

    await tester.tap(find.text('完成修改'));
    await tester.pumpAndSettle();
    expect(database.getRecord('candidate_plan'), isNotNull);
  });

  testWidgets('active started plan day is read-only', (tester) async {
    final plan = _plan(DateTime.now().subtract(const Duration(days: 1)));
    await tester.pumpWidget(
      ProviderScope(
        overrides: [databaseProvider.overrideWithValue(database)],
        child: MaterialApp(
          home: PlanDayEditorPage(plan: plan, sessionId: 'session'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('该训练日已开始，计划内容已锁定'), findsOneWidget);
    expect(find.text('完成修改'), findsNothing);
  });
}

TrainingPlan _plan(DateTime date) {
  final now = DateTime.now().toUtc();
  return TrainingPlan(
    id: 'candidate',
    name: '计划',
    status: TrainingPlanStatus.pending,
    weeks: 4,
    startDate: date,
    scheduleMode: PlanScheduleMode.interval,
    trainingDaysPerWeek: 1,
    trainingWeekdays: const {},
    deloadEvery: null,
    sessions: [
      PlanSession(
        id: 'session',
        week: 1,
        date: date,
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
    cycleSummary: '',
    createdAt: now,
    updatedAt: now,
  );
}

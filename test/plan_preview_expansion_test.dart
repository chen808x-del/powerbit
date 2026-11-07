import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:powerlifting_tracker/core/storage/local_database.dart';
import 'package:powerlifting_tracker/features/plan/plan_models.dart';
import 'package:powerlifting_tracker/features/plan/plan_preview_page.dart';
import 'package:powerlifting_tracker/features/plan/training_plan.dart';

void main() {
  testWidgets(
    'preview weeks start collapsed and never re-expand while scrolling',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final database = LocalDatabase.inMemory();
      addTearDown(database.close);
      final plan = _plan();
      database.putRecord(
        id: plan.id,
        kind: 'training_plan',
        payload: plan.toJson(),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [databaseProvider.overrideWithValue(database)],
          child: const MaterialApp(home: PlanPreviewPage()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('第1周'), findsOneWidget);
      expect(find.text('第一周深蹲'), findsNothing);
      await tester.tap(find.text('第1周'));
      await tester.pumpAndSettle();
      expect(find.text('第一周深蹲'), findsOneWidget);
      await tester.tap(find.text('第1周'));
      await tester.pumpAndSettle();
      expect(find.text('第一周深蹲'), findsNothing);

      await tester.tap(find.text('第2周'));
      await tester.pumpAndSettle();
      expect(find.text('第二周卧推'), findsOneWidget);
      final scrollable = find.byType(Scrollable).first;
      await tester.drag(scrollable, const Offset(0, -650));
      await tester.pumpAndSettle();
      await tester.drag(scrollable, const Offset(0, 650));
      await tester.pumpAndSettle();

      expect(find.text('第一周深蹲'), findsNothing);
      expect(find.text('第二周卧推'), findsOneWidget);
    },
  );
}

TrainingPlan _plan() {
  final start = DateTime(2026, 11, 9);
  final now = DateTime.utc(2026, 11, 1);
  return TrainingPlan(
    id: 'preview-expansion',
    name: '预览展开测试',
    status: TrainingPlanStatus.active,
    weeks: 6,
    startDate: start,
    scheduleMode: PlanScheduleMode.interval,
    trainingDaysPerWeek: 1,
    trainingWeekdays: const {},
    deloadEvery: null,
    sessions: [
      for (var week = 1; week <= 6; week++)
        PlanSession(
          id: 'preview-$week',
          week: week,
          date: start.add(Duration(days: (week - 1) * 7)),
          isDeload: false,
          exercises: [
            PlanExercise(
              id: 'exercise-$week',
              name: week == 1
                  ? '第一周深蹲'
                  : week == 2
                  ? '第二周卧推'
                  : '第$week周训练',
              type: week == 2 ? LiftType.bench : LiftType.squat,
              sets: const [PlannedSet(weightKg: 100, reps: 5, rpe: 8)],
            ),
          ],
        ),
    ],
    cycleSummary: '',
    createdAt: now,
    updatedAt: now,
  );
}

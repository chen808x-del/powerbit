import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:powerlifting_tracker/core/theme/app_theme.dart';
import 'package:powerlifting_tracker/features/ai/clarification_dialogs.dart';
import 'package:powerlifting_tracker/features/ai/clarification_models.dart';
import 'package:powerlifting_tracker/features/plan/plan_models.dart';
import 'package:powerlifting_tracker/features/plan/training_plan.dart';

void main() {
  testWidgets('shows one question at a time and keeps edited answers', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    var latest = const ClarificationSession();
    var completed = false;
    final initial = const ClarificationSession().addRound(
      const ClarificationRound(
        analysis: '需要确认卧推频率',
        questions: [
          ClarificationQuestion(
            id: 'q1',
            prompt: '是否保留现有训练日？',
            type: ClarificationQuestionType.yesNo,
            options: ['是', '否'],
          ),
          ClarificationQuestion(
            id: 'q2',
            prompt: '希望哪一天增加卧推？',
            type: ClarificationQuestionType.text,
          ),
        ],
      ),
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () async {
                  completed = await showClarificationQuestions(
                    context: context,
                    session: initial,
                    startRoundIndex: 0,
                    startQuestionIndex: 0,
                    onChanged: (session) => latest = session,
                  );
                },
                child: const Text('开始'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('开始'));
    await tester.pumpAndSettle();
    expect(find.text('第 1/2 问'), findsOneWidget);
    expect(find.text('是否保留现有训练日？'), findsOneWidget);

    await tester.tap(find.text('是'));
    await tester.pump();
    await tester.tap(find.text('下一条'));
    await tester.pumpAndSettle();
    expect(find.text('第 2/2 问'), findsOneWidget);
    expect(find.text('希望哪一天增加卧推？'), findsOneWidget);

    await tester.enterText(find.byType(TextField), '第三练');
    await tester.pump();
    await tester.tap(find.text('完成本轮问答'));
    await tester.pumpAndSettle();

    expect(completed, isTrue);
    expect(latest.rounds.single.questions.first.selectedOptions, ['是']);
    expect(latest.rounds.single.questions.last.customText, '第三练');
  });

  testWidgets('plan revision dialog shows before and after sets', (
    tester,
  ) async {
    bool? applied;
    final before = _plan(
      exercises: const [
        PlanExercise(
          id: 'squat',
          name: '深蹲',
          type: LiftType.squat,
          sets: [PlannedSet(weightKg: 100, reps: 5, rpe: 8)],
        ),
      ],
    );
    final after = _plan(
      exercises: const [
        PlanExercise(
          id: 'bench',
          name: '杠铃卧推',
          type: LiftType.bench,
          sets: [PlannedSet(weightKg: 90, reps: 5, rpe: 8)],
        ),
        PlanExercise(
          id: 'triceps',
          name: '绳索三头下压',
          type: LiftType.accessory,
          sets: [PlannedSet(weightKg: 25, reps: 12, rpe: 8)],
        ),
      ],
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () async {
                  applied = await showPlanRevisionDiffDialog(
                    context,
                    before: before,
                    after: after,
                    summary: '增加卧推与三头动作',
                    changedSessionIds: const {'session'},
                  );
                },
                child: const Text('查看差异'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('查看差异'));
    await tester.pumpAndSettle();

    expect(find.text('增加卧推与三头动作'), findsOneWidget);
    expect(find.textContaining('深蹲：100kg×5@8'), findsOneWidget);
    expect(find.textContaining('杠铃卧推：90kg×5@8'), findsOneWidget);
    await tester.tap(find.text('应用修改'));
    await tester.pumpAndSettle();
    expect(applied, isTrue);
  });
}

TrainingPlan _plan({required List<PlanExercise> exercises}) {
  final now = DateTime.utc(2026, 11, 7);
  return TrainingPlan(
    id: 'plan',
    name: '计划',
    status: TrainingPlanStatus.pending,
    weeks: 10,
    startDate: DateTime(2026, 11, 8),
    scheduleMode: PlanScheduleMode.weekdays,
    trainingDaysPerWeek: 3,
    trainingWeekdays: const {1, 3, 5},
    sessions: [
      PlanSession(
        id: 'session',
        week: 1,
        date: DateTime(2026, 11, 9),
        isDeload: false,
        exercises: exercises,
      ),
    ],
    cycleSummary: '',
    deloadEvery: 4,
    createdAt: now,
    updatedAt: now,
  );
}

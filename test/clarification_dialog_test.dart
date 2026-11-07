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
    final unchangedWeek = PlanSession(
      id: 'session-week-2',
      week: 2,
      date: DateTime(2026, 11, 16),
      isDeload: false,
      exercises: const [
        PlanExercise(
          id: 'squat',
          name: '深蹲',
          type: LiftType.squat,
          sets: [PlannedSet(weightKg: 102.5, reps: 5, rpe: 8)],
        ),
      ],
    );
    final before = _plan(
      exercises: const [
        PlanExercise(
          id: 'squat',
          name: '深蹲',
          type: LiftType.squat,
          sets: [PlannedSet(weightKg: 100, reps: 5, rpe: 8)],
        ),
        PlanExercise(
          id: 'deadlift',
          name: '硬拉',
          type: LiftType.deadlift,
          sets: [PlannedSet(weightKg: 140, reps: 3, rpe: 8)],
        ),
      ],
      extraSessions: [unchangedWeek],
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
        PlanExercise(
          id: 'deadlift',
          name: '硬拉',
          type: LiftType.deadlift,
          sets: [PlannedSet(weightKg: 140, reps: 3, rpe: 8)],
        ),
      ],
      extraSessions: [unchangedWeek],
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
                    summary: const ClarificationSummary(
                      goal: '增加卧推与三头动作',
                      changes: ['增加第二次卧推', '增加三头单关节动作'],
                      preserved: ['原训练日期不变'],
                      risks: ['周五训练时间可能增加'],
                    ),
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
    expect(find.text('第1周'), findsOneWidget);
    expect(find.textContaining('100kg × 5 · RPE 8'), findsNothing);
    await tester.ensureVisible(find.text('第1周'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('第1周'));
    await tester.pumpAndSettle();
    expect(find.text('修改前'), findsWidgets);
    expect(find.text('修改后'), findsWidgets);
    expect(find.textContaining('100kg × 5 · RPE 8'), findsOneWidget);
    expect(find.textContaining('90kg × 5 · RPE 8'), findsOneWidget);
    expect(find.text('硬拉'), findsNothing);
    await tester.ensureVisible(find.text('第1周'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('第1周'));
    await tester.pumpAndSettle();
    expect(find.textContaining('100kg × 5 · RPE 8'), findsNothing);
    await tester.scrollUntilVisible(
      find.text('第2周'),
      240,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('第2周'));
    await tester.pumpAndSettle();
    expect(find.text('本周计划无改变'), findsOneWidget);
    final scrollable = find.byType(Scrollable).first;
    await tester.drag(scrollable, const Offset(0, -260));
    await tester.pumpAndSettle();
    await tester.drag(scrollable, const Offset(0, 260));
    await tester.pumpAndSettle();
    expect(find.textContaining('100kg × 5 · RPE 8'), findsNothing);
    await tester.tap(find.text('应用修改'));
    await tester.pumpAndSettle();
    expect(applied, isTrue);
  });

  testWidgets('summary is a full page with fixed bottom actions', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    ClarificationSummaryDecision? decision;
    const summary = ClarificationSummary(
      goal: '围绕卧推提高训练频率',
      changes: ['每周安排两次卧推'],
      preserved: ['保持8周、每周3练'],
      risks: ['单次训练时间可能延长'],
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () async {
                  decision = await showClarificationSummary(
                    context,
                    summary: summary,
                  );
                },
                child: const Text('打开总结'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('打开总结'));
    await tester.pumpAndSettle();

    expect(find.text('确认 AI 的理解'), findsOneWidget);
    expect(find.text('将修改'), findsOneWidget);
    expect(find.text('保持不变'), findsOneWidget);
    expect(find.text('需要注意'), findsOneWidget);
    expect(find.text('不正确'), findsNothing);
    expect(find.text('稍后继续'), findsOneWidget);
    expect(find.text('返回修改答案'), findsOneWidget);
    await tester.tap(find.text('确认理解'));
    await tester.pumpAndSettle();
    expect(decision, ClarificationSummaryDecision.confirmed);
  });
}

TrainingPlan _plan({
  required List<PlanExercise> exercises,
  List<PlanSession> extraSessions = const [],
}) {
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
      ...extraSessions,
    ],
    cycleSummary: '',
    deloadEvery: 4,
    createdAt: now,
    updatedAt: now,
  );
}

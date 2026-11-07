import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:powerlifting_tracker/core/storage/local_database.dart';
import 'package:powerlifting_tracker/core/storage/secret_store.dart';
import 'package:powerlifting_tracker/features/ai/ai_gateway.dart';
import 'package:powerlifting_tracker/features/ai/ai_settings.dart';
import 'package:powerlifting_tracker/features/ai/clarification_models.dart';
import 'package:powerlifting_tracker/features/ai/clarification_repository.dart';
import 'package:powerlifting_tracker/features/ai/plan_revision_job.dart';
import 'package:powerlifting_tracker/features/plan/plan_page.dart';
import 'package:powerlifting_tracker/features/plan/plan_models.dart';
import 'package:powerlifting_tracker/features/plan/training_plan.dart';

void main() {
  test('continues plan revision after the editing page can be left', () async {
    final database = LocalDatabase.inMemory();
    final secrets = MemorySecretStore();
    final responseCompleter = Completer<http.Response>();
    addTearDown(database.close);
    final client = MockClient((request) => responseCompleter.future);
    final container = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(database),
        secretStoreProvider.overrideWithValue(secrets),
        aiHttpClientProvider.overrideWithValue(client),
      ],
    );
    addTearDown(container.dispose);
    await container.read(aiConfigurationProvider.future);
    await container
        .read(aiConfigurationProvider.notifier)
        .save(
          endpoint: 'https://api.deepseek.com/chat/completions',
          model: 'deepseek-flash',
          apiKey: 'secret',
        );
    final plan = _plan();
    const summary = ClarificationSummary(
      goal: '增加卧推频率',
      changes: ['增加第二次卧推'],
      preserved: ['保持训练日期'],
      risks: ['训练时间可能增加'],
    );

    final started = container
        .read(planRevisionJobProvider.notifier)
        .start(
          plan: plan,
          draft: PlanDraft(weeks: 10, trainingDaysPerWeek: 3),
          request: '增加卧推训练频率',
          session: const ClarificationSession(),
          summary: summary,
        );
    expect(started, isTrue);
    expect(container.read(planRevisionJobProvider).isRunning, isTrue);

    responseCompleter.complete(
      http.Response.bytes(
        utf8.encode(
          jsonEncode({
            'choices': [
              {
                'message': {
                  'content': jsonEncode({
                    'summary': '增加卧推',
                    'sessionUpdates': [
                      {
                        'sessionId': 'session-1',
                        'exercises': [
                          {
                            'name': '杠铃卧推',
                            'type': 'bench',
                            'sets': [
                              {'weightKg': 90, 'reps': 5, 'rpe': 8},
                            ],
                          },
                        ],
                      },
                    ],
                  }),
                },
              },
            ],
          }),
        ),
        200,
        headers: {'content-type': 'application/json; charset=utf-8'},
      ),
    );
    for (var attempt = 0; attempt < 100; attempt++) {
      if (!container.read(planRevisionJobProvider).isRunning) break;
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }

    final completed = container.read(planRevisionJobProvider);
    expect(completed.isCompleted, isTrue);
    expect(completed.afterPlan, isNotNull);
    expect(completed.changedSessionIds, {'session-1'});
    expect(
      database.getRecord(ClarificationRepository.planRevisionResultId),
      isNotNull,
    );
  });

  testWidgets('completed background revision is visible on plan page', (
    tester,
  ) async {
    final database = LocalDatabase.inMemory();
    addTearDown(database.close);
    final plan = _plan();
    database.putRecord(
      id: 'candidate_plan',
      kind: 'candidate_plan',
      payload: plan.toJson(),
    );
    final completedAt = DateTime.utc(2026, 11, 7, 12);
    final job = PlanRevisionJobState(
      status: PlanRevisionJobStatus.completed,
      candidatePlanId: plan.id,
      request: '增加卧推训练频率',
      afterPlan: plan,
      summary: const ClarificationSummary(
        goal: '增加卧推训练频率',
        changes: ['增加第二次卧推'],
        preserved: ['保持训练日期'],
        risks: [],
      ),
      changedSessionIds: const {'session-1'},
      startedAt: completedAt.subtract(const Duration(minutes: 1)),
      completedAt: completedAt,
    );
    database.putRecord(
      id: ClarificationRepository.planRevisionResultId,
      kind: ClarificationRepository.planRevisionResultKind,
      payload: job.toJson(),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [databaseProvider.overrideWithValue(database)],
        child: const MaterialApp(home: Scaffold(body: PlanPage())),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('后台修改已完成'), findsOneWidget);
    expect(find.text('查看修改'), findsOneWidget);
    expect(find.text('增加卧推训练频率'), findsOneWidget);
  });
}

TrainingPlan _plan() {
  final now = DateTime.utc(2026, 11, 7);
  return TrainingPlan(
    id: 'candidate',
    name: '计划',
    status: TrainingPlanStatus.pending,
    weeks: 10,
    startDate: DateTime(2026, 11, 9),
    scheduleMode: PlanScheduleMode.weekdays,
    trainingDaysPerWeek: 3,
    trainingWeekdays: const {1, 3, 5},
    deloadEvery: 4,
    sessions: [
      PlanSession(
        id: 'session-1',
        week: 1,
        date: DateTime(2026, 11, 9),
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

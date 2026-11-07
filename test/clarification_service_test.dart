import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:powerlifting_tracker/core/storage/local_database.dart';
import 'package:powerlifting_tracker/core/storage/secret_store.dart';
import 'package:powerlifting_tracker/features/ai/ai_gateway.dart';
import 'package:powerlifting_tracker/features/ai/ai_settings.dart';
import 'package:powerlifting_tracker/features/ai/clarification_models.dart';
import 'package:powerlifting_tracker/features/ai/clarification_service.dart';
import 'package:powerlifting_tracker/features/plan/plan_models.dart';
import 'package:powerlifting_tracker/features/plan/training_plan.dart';

void main() {
  late LocalDatabase database;
  late MemorySecretStore secrets;

  setUp(() {
    database = LocalDatabase.inMemory();
    secrets = MemorySecretStore();
  });

  tearDown(() => database.close());

  test('limits one AI question batch to ten and parses answer types', () async {
    final client = MockClient((request) async {
      return _chatResponse({
        'analysis': '需要确认频率',
        'questions': [
          for (var index = 1; index <= 12; index++)
            {
              'id': 'q$index',
              'question': '问题$index',
              'type': index == 1 ? 'yes_no' : 'multiple',
              'options': ['是', '否'],
            },
        ],
      });
    });
    final container = await _container(database, secrets, client);
    addTearDown(container.dispose);

    final round = await container
        .read(aiClarificationServiceProvider)
        .askPlanRevisionQuestions(
          plan: _plan(),
          draft: PlanDraft(weeks: 10, trainingDaysPerWeek: 3),
          request: '增加卧推训练频率，一周2推',
          session: const ClarificationSession(),
        );

    expect(round.questions, hasLength(10));
    expect(round.questions.first.type, ClarificationQuestionType.yesNo);
    expect(round.questions[1].type, ClarificationQuestionType.multipleChoice);
  });

  test(
    'revises only changed sessions and retries malformed JSON once',
    () async {
      var calls = 0;
      int? requestedMaxTokens;
      final client = MockClient((request) async {
        calls++;
        requestedMaxTokens =
            (jsonDecode(request.body) as Map<String, dynamic>)['max_tokens']
                as int?;
        if (calls == 1) {
          return _chatText('{"sessionUpdates":[');
        }
        return _chatResponse({
          'summary': '两次卧推，并增加三头单关节动作',
          'cycleSummary': '强化卧推频率',
          'sessionUpdates': [
            {
              'sessionId': 'session-1',
              'phase': '强化期',
              'exercises': [
                {
                  'name': '杠铃卧推',
                  'type': 'bench',
                  'notes': '主项',
                  'sets': [
                    {'weightKg': 90, 'reps': 5, 'rpe': 8},
                  ],
                },
                {
                  'name': '绳索三头下压',
                  'type': 'accessory',
                  'notes': '控制离心',
                  'sets': [
                    {'weightKg': 25, 'reps': 12, 'rpe': 8},
                  ],
                },
              ],
            },
          ],
        });
      });
      final container = await _container(database, secrets, client);
      addTearDown(container.dispose);
      final plan = _plan();

      final result = await container
          .read(aiClarificationServiceProvider)
          .revisePlan(
            plan: plan,
            draft: PlanDraft(weeks: 10, trainingDaysPerWeek: 3),
            request: '增加卧推训练频率，一周2推，增加三头单关节动作',
            session: const ClarificationSession(),
            confirmedSummary: '两次卧推并增加三头动作',
          );

      expect(calls, 2);
      expect(requestedMaxTokens, 32768);
      expect(result.changedSessionIds, {'session-1'});
      expect(result.plan.sessions.first.date, plan.sessions.first.date);
      expect(result.plan.sessions[1].toJson(), plan.sessions[1].toJson());
      expect(result.plan.sessions.first.exercises, hasLength(2));
      expect(result.summary, contains('两次卧推'));
    },
  );

  test('returns structured clarification summary sections', () async {
    final client = MockClient((request) async {
      return _chatResponse({
        'goal': '保持现有日程，将卧推增加到每周两次',
        'changes': ['周五训练增加第二次卧推', '每个训练日增加一个三头动作'],
        'preserved': ['保持10周、每周3练和原训练日期'],
        'risks': ['周五训练时间可能超过原计划'],
      });
    });
    final container = await _container(database, secrets, client);
    addTearDown(container.dispose);

    final summary = await container
        .read(aiClarificationServiceProvider)
        .summarizePlanRevision(
          plan: _plan(),
          request: '一周2推，并增加三头单关节动作',
          session: const ClarificationSession(),
        );

    expect(summary.goal, contains('每周两次'));
    expect(summary.changes, hasLength(2));
    expect(summary.preserved.single, contains('训练日期'));
    expect(summary.risks.single, contains('训练时间'));
  });
}

Future<ProviderContainer> _container(
  LocalDatabase database,
  MemorySecretStore secrets,
  http.Client client,
) async {
  final container = ProviderContainer(
    overrides: [
      databaseProvider.overrideWithValue(database),
      secretStoreProvider.overrideWithValue(secrets),
      aiHttpClientProvider.overrideWithValue(client),
    ],
  );
  await container.read(aiConfigurationProvider.future);
  await container
      .read(aiConfigurationProvider.notifier)
      .save(
        endpoint: 'https://api.deepseek.com/chat/completions',
        model: 'deepseek-flash',
        apiKey: 'secret',
      );
  return container;
}

http.Response _chatResponse(Map<String, dynamic> json) {
  return _chatText(jsonEncode(json));
}

http.Response _chatText(String content) {
  return http.Response.bytes(
    utf8.encode(
      jsonEncode({
        'choices': [
          {
            'message': {'content': content},
          },
        ],
      }),
    ),
    200,
    headers: {'content-type': 'application/json; charset=utf-8'},
  );
}

TrainingPlan _plan() {
  final now = DateTime.utc(2026, 11, 7);
  return TrainingPlan(
    id: 'plan',
    name: '10周计划',
    status: TrainingPlanStatus.pending,
    weeks: 10,
    startDate: DateTime(2026, 11, 8),
    scheduleMode: PlanScheduleMode.weekdays,
    trainingDaysPerWeek: 3,
    trainingWeekdays: const {1, 3, 5},
    deloadEvery: 4,
    cycleSummary: '原始计划',
    createdAt: now,
    updatedAt: now,
    sessions: [
      _session('session-1', 1, DateTime(2026, 11, 9)),
      _session('session-2', 1, DateTime(2026, 11, 11)),
    ],
  );
}

PlanSession _session(String id, int week, DateTime date) {
  return PlanSession(
    id: id,
    week: week,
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
  );
}

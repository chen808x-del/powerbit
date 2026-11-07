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
import 'package:powerlifting_tracker/features/ai/ai_task_activity.dart';
import 'package:powerlifting_tracker/features/ai/clarification_models.dart';
import 'package:powerlifting_tracker/features/ai/plan_generation_job.dart';
import 'package:powerlifting_tracker/features/ai/template_parse_job.dart';
import 'package:powerlifting_tracker/features/plan/plan_models.dart';
import 'package:powerlifting_tracker/features/profile/user_profile.dart';
import 'package:powerlifting_tracker/features/shell/app_shell.dart';

void main() {
  test(
    'only one AI task can run and plan generation completes in background',
    () async {
      final database = LocalDatabase.inMemory();
      final secrets = MemorySecretStore();
      final responseCompleter = Completer<http.Response>();
      addTearDown(database.close);
      final container = ProviderContainer(
        overrides: [
          databaseProvider.overrideWithValue(database),
          secretStoreProvider.overrideWithValue(secrets),
          aiHttpClientProvider.overrideWithValue(
            MockClient((request) => responseCompleter.future),
          ),
        ],
      );
      addTearDown(container.dispose);
      await _configureAi(container);

      final draft = PlanDraft(
        weeks: 4,
        trainingDaysPerWeek: 1,
        trainingWeekdays: const {},
        scheduleMode: PlanScheduleMode.interval,
        startDate: DateTime(2026, 11, 9),
      );
      final started = container
          .read(planGenerationJobProvider.notifier)
          .start(
            draft: draft,
            profile: UserProfile(
              birthDate: DateTime.utc(2000),
              gender: '男',
              heightCm: 180,
              weightKg: 90,
            ),
          );
      expect(started, isTrue);
      expect(container.read(planGenerationJobProvider).isRunning, isTrue);
      expect(
        container.read(aiTaskActivityProvider).kind,
        AiTaskKind.planGeneration,
      );

      final secondTaskStarted = container
          .read(templateParseJobProvider.notifier)
          .askQuestions(
            name: '第二任务',
            description: '',
            content: '不应启动',
            imagePaths: const [],
            session: const ClarificationSession(),
          );
      expect(secondTaskStarted, isFalse);
      expect(container.read(templateParseJobProvider).isRunning, isFalse);
      expect(
        container.read(aiTaskActivityProvider).kind,
        AiTaskKind.planGeneration,
      );

      responseCompleter.complete(
        _jsonResponse({
          'name': '后台生成计划',
          'cycleSummary': '测试周期',
          'sessions': [
            for (var week = 1; week <= 4; week++)
              {
                'phase': '储备期',
                'exercises': [
                  {
                    'name': '深蹲',
                    'type': 'squat',
                    'notes': '',
                    'sets': [
                      {'weightKg': 100 + week, 'reps': 5, 'rpe': 8},
                    ],
                  },
                ],
              },
          ],
        }),
      );
      await _waitUntil(
        () => !container.read(planGenerationJobProvider).isRunning,
      );

      expect(container.read(planGenerationJobProvider).isCompleted, isTrue);
      expect(container.read(aiTaskActivityProvider).isCompleted, isTrue);
      expect(
        database
            .listByKind('candidate_plan')
            .any((record) => record.payload['name'] == '后台生成计划'),
        isTrue,
      );
    },
  );

  test('template parsing completes even when the initiator leaves', () async {
    final database = LocalDatabase.inMemory();
    final secrets = MemorySecretStore();
    addTearDown(database.close);
    final container = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(database),
        secretStoreProvider.overrideWithValue(secrets),
        aiHttpClientProvider.overrideWithValue(
          MockClient(
            (request) async => _jsonResponse({
              'analysis': '需要确认训练频率',
              'questions': [
                {
                  'id': 'q1',
                  'question': '每周训练几次？',
                  'type': 'single',
                  'options': ['2次', '3次'],
                },
              ],
            }),
          ),
        ),
      ],
    );
    addTearDown(container.dispose);
    await _configureAi(container);

    final started = container
        .read(templateParseJobProvider.notifier)
        .askQuestions(
          name: '老牛计划',
          description: '四周计划',
          content: '每周三练',
          imagePaths: const [],
          session: const ClarificationSession(),
        );
    expect(started, isTrue);
    await _waitUntil(() => !container.read(templateParseJobProvider).isRunning);

    final completed = container.read(templateParseJobProvider);
    expect(completed.isCompleted, isTrue);
    expect(completed.round?.questions.single.prompt, '每周训练几次？');
    expect(container.read(aiTaskActivityProvider).isCompleted, isTrue);
    expect(container.read(aiTaskActivityProvider).message, '模板解析需要你确认');
  });

  testWidgets('busy feedback uses the confirmed wording', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showAiTaskBusyMessage(context),
              child: const Text('尝试任务'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('尝试任务'));
    await tester.pumpAndSettle();
    expect(find.text('现在ai有一份尚未完成的任务'), findsOneWidget);
  });

  testWidgets('completed background work shows an app-wide notice', (
    tester,
  ) async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          home: AppShell(location: '/', child: SizedBox.expand()),
        ),
      ),
    );
    container
        .read(aiTaskActivityProvider.notifier)
        .begin(
          kind: AiTaskKind.planGeneration,
          title: '生成训练计划',
          route: '/plan/generated',
        );
    container
        .read(aiTaskActivityProvider.notifier)
        .complete(message: '计划已生成，等待确认', route: '/plan/generated');
    await tester.pumpAndSettle();

    expect(find.text('计划已生成，等待确认'), findsOneWidget);
    expect(find.text('查看'), findsOneWidget);
  });
}

Future<void> _configureAi(ProviderContainer container) async {
  await container.read(aiConfigurationProvider.future);
  await container
      .read(aiConfigurationProvider.notifier)
      .save(
        endpoint: 'https://api.deepseek.com/chat/completions',
        model: 'deepseek-flash',
        apiKey: 'secret',
      );
}

http.Response _jsonResponse(Map<String, dynamic> content) {
  return http.Response.bytes(
    utf8.encode(
      jsonEncode({
        'choices': [
          {
            'message': {'content': jsonEncode(content)},
          },
        ],
      }),
    ),
    200,
    headers: {'content-type': 'application/json; charset=utf-8'},
  );
}

Future<void> _waitUntil(bool Function() condition) async {
  for (var attempt = 0; attempt < 200; attempt++) {
    if (condition()) return;
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
  fail('Timed out waiting for background AI task');
}

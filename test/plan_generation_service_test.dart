import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:powerlifting_tracker/core/storage/local_database.dart';
import 'package:powerlifting_tracker/core/storage/secret_store.dart';
import 'package:powerlifting_tracker/features/ai/ai_gateway.dart';
import 'package:powerlifting_tracker/features/ai/ai_settings.dart';
import 'package:powerlifting_tracker/features/ai/plan_generation_service.dart';
import 'package:powerlifting_tracker/features/plan/plan_models.dart';
import 'package:powerlifting_tracker/features/profile/user_profile.dart';

void main() {
  late LocalDatabase database;
  late MemorySecretStore secrets;

  setUp(() {
    database = LocalDatabase.inMemory();
    secrets = MemorySecretStore();
  });

  tearDown(() {
    database.close();
  });

  test('generates a strict plan matching the schedule', () async {
    final draft = PlanDraft(
      weeks: 4,
      trainingDaysPerWeek: 2,
      trainingWeekdays: {1, 4},
      scheduleMode: PlanScheduleMode.weekdays,
      startDate: DateTime(2026, 11, 2),
      templateName: '531',
      templateExplanationConfirmed: true,
    );
    final profile = UserProfile(
      birthDate: DateTime(1995, 1, 1),
      gender: '男',
      heightCm: 180,
      weightKg: 85,
    );
    final schedule = const PlanScheduleGenerator().generate(
      startDate: draft.startDate,
      mode: draft.scheduleMode,
      weeks: draft.weeks,
      trainingDaysPerWeek: draft.trainingDaysPerWeek,
      weekdays: draft.trainingWeekdays,
      deloadEvery: draft.deloadEvery,
    );
    final planJson = {
      'name': '四周力量计划',
      'cycleSummary': '储备期转向强化期',
      'sessions': [
        for (final day in schedule)
          {
            'phase': day.week <= 2 ? '储备期' : '强化期',
            'exercises': [
              {
                'name': '深蹲',
                'type': 'squat',
                'notes': '',
                'sets': [
                  {'weightKg': 100, 'reps': 5, 'rpe': 7.5},
                  {'weightKg': 105, 'reps': 5, 'rpe': 8},
                ],
              },
            ],
          },
      ],
    };
    final client = MockClient((request) async {
      return http.Response.bytes(
        utf8.encode(
          jsonEncode({
            'choices': [
              {
                'message': {'content': jsonEncode(planJson)},
              },
            ],
          }),
        ),
        200,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
    });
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
          endpoint: 'https://api.example.com/v1/chat/completions',
          model: 'coach-model',
          apiKey: 'secret',
        );

    final plan = await container
        .read(planGenerationServiceProvider)
        .generatePlan(draft: draft, profile: profile);

    expect(plan.name, '四周力量计划');
    expect(plan.sessions, hasLength(schedule.length));
    expect(plan.sessions.first.date, schedule.first.date);
    expect(plan.sessions.first.exercises.first.sets, hasLength(2));
    expect(secrets.value, 'secret');
    expect(
      jsonEncode(database.listByKind(AiSettings.recordKind).single.payload)
          .contains('secret'),
      isFalse,
    );
  });

  test('rejects a plan with the wrong number of sessions', () async {
    final draft = PlanDraft(
      weeks: 4,
      trainingDaysPerWeek: 2,
      trainingWeekdays: {1, 4},
    );
    final profile = UserProfile(
      birthDate: DateTime(1995, 1, 1),
      gender: '男',
      heightCm: 180,
      weightKg: 85,
    );
    final client = MockClient((request) async {
      return http.Response.bytes(
        utf8.encode(
          jsonEncode({
            'choices': [
              {
                'message': {
                  'content': jsonEncode({
                    'name': '无效计划',
                    'cycleSummary': '',
                    'sessions': [
                      {
                        'exercises': [
                          {
                            'name': '深蹲',
                            'type': 'squat',
                            'sets': [
                              {'weightKg': 100, 'reps': 5, 'rpe': 8},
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
      );
    });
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
          endpoint: 'https://api.example.com/chat/completions',
          model: 'coach-model',
          apiKey: 'secret',
        );

    await expectLater(
      container
          .read(planGenerationServiceProvider)
          .generatePlan(draft: draft, profile: profile),
      throwsA(isA<AiRequestException>()),
    );
  });

  test('splits a long plan into bounded JSON batches', () async {
    final draft = PlanDraft(
      weeks: 4,
      trainingDaysPerWeek: 3,
      trainingWeekdays: {1, 3, 5},
      templateExplanationConfirmed: true,
    );
    final profile = UserProfile(
      birthDate: DateTime(1995, 1, 1),
      gender: '男',
      heightCm: 180,
      weightKg: 85,
    );
    var requestCount = 0;
    final client = MockClient((request) async {
      requestCount++;
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      expect(body['thinking'], {'type': 'disabled'});
      expect(body['response_format'], {'type': 'json_object'});
      final messages = body['messages'] as List;
      final prompt = (messages.last as Map)['content'] as String;
      final expected = int.parse(
        RegExp(r'sessions数组长度必须严格等于(\d+)').firstMatch(prompt)!.group(1)!,
      );
      return http.Response.bytes(
        utf8.encode(
          jsonEncode({
            'choices': [
              {
                'finish_reason': 'stop',
                'message': {
                  'content': jsonEncode({
                    'name': '分批计划',
                    'cycleSummary': '测试',
                    'sessions': [
                      for (var index = 0; index < expected; index++)
                        {
                          'phase': '储备期',
                          'exercises': [
                            {
                              'name': '深蹲',
                              'type': 'squat',
                              'sets': [
                                {'weightKg': 100, 'reps': 5, 'rpe': 8},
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
      );
    });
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

    final plan = await container
        .read(planGenerationServiceProvider)
        .generatePlan(draft: draft, profile: profile);

    expect(plan.sessions, hasLength(12));
    expect(requestCount, 2);
    expect(plan.name, '分批计划');
  });
}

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
import 'package:powerlifting_tracker/features/plan/training_plan.dart';

void main() {
  test('parses auto-regulation suggestion without applying it', () async {
    final database = LocalDatabase.inMemory();
    addTearDown(database.close);
    final secrets = MemorySecretStore();
    final client = MockClient((request) async {
      return http.Response.bytes(
        utf8.encode(
          jsonEncode({
            'choices': [
              {
                'message': {
                  'content': jsonEncode({
                    'direction': 'increase',
                    'suggestedWeightKg': 105,
                    'message': '该组比计划轻松，可小幅加重。',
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
          endpoint: 'https://api.example.com/v1/chat/completions',
          model: 'coach-model',
          apiKey: 'secret',
        );

    final suggestion = await container
        .read(planGenerationServiceProvider)
        .suggestLoadAdjustment(
          exerciseName: '深蹲',
          planned: const PlannedSet(weightKg: 100, reps: 5, rpe: 8),
          actualRpe: 6,
        );

    expect(suggestion.direction, 'increase');
    expect(suggestion.suggestedWeightKg, 105);
    expect(suggestion.message, contains('加重'));
  });
}

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:powerlifting_tracker/features/ai/ai_gateway.dart';
import 'package:powerlifting_tracker/features/ai/ai_settings.dart';

void main() {
  test('normalizes base URLs and full chat endpoints', () {
    final gateway = AiGateway(
      MockClient((request) async {
        return http.Response('{}', 200);
      }),
    );

    expect(
      gateway.normalizeChatEndpoint('https://api.example.com').toString(),
      'https://api.example.com/v1/chat/completions',
    );
    expect(
      gateway.normalizeChatEndpoint('https://api.example.com/v1').toString(),
      'https://api.example.com/v1/chat/completions',
    );
    expect(
      gateway
          .normalizeChatEndpoint(
            'https://api.example.com/custom/chat/completions',
          )
          .toString(),
      'https://api.example.com/custom/chat/completions',
    );
  });

  test('sends credentials and extracts assistant text', () async {
    late http.Request captured;
    final gateway = AiGateway(
      MockClient((request) async {
        captured = request;
        return http.Response(
          jsonEncode({
            'choices': [
              {
                'message': {'content': 'OK'},
              },
            ],
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      }),
    );

    final result = await gateway.testConnection(
      settings: const AiSettings(
        endpoint: 'https://api.example.com/v1/chat/completions',
        model: 'coach-model',
      ),
      apiKey: 'secret-key',
    );

    expect(result, 'OK');
    expect(captured.headers['Authorization'], 'Bearer secret-key');
    expect(jsonDecode(captured.body)['model'], 'coach-model');
  });

  test('disables DeepSeek thinking and requests structured JSON', () async {
    late http.Request captured;
    final gateway = AiGateway(
      MockClient((request) async {
        captured = request;
        return http.Response(
          jsonEncode({
            'choices': [
              {
                'finish_reason': 'stop',
                'message': {'content': '{"ok":true}'},
              },
            ],
          }),
          200,
        );
      }),
    );

    await gateway.complete(
      settings: const AiSettings(
        endpoint: 'https://api.deepseek.com/chat/completions',
        model: 'deepseek-flash',
      ),
      apiKey: 'secret',
      messages: const [
        {'role': 'user', 'content': 'Return JSON'},
      ],
      requireJson: true,
    );

    final body = jsonDecode(captured.body) as Map<String, dynamic>;
    expect(body['thinking'], {'type': 'disabled'});
    expect(body['reasoning_effort'], 'none');
    expect(body['response_format'], {'type': 'json_object'});
  });

  test('does not expose API keys in service errors', () async {
    final gateway = AiGateway(
      MockClient((request) async {
        return http.Response(
          jsonEncode({
            'error': {'message': 'invalid credential'},
          }),
          401,
        );
      }),
    );

    await expectLater(
      gateway.testConnection(
        settings: const AiSettings(
          endpoint: 'https://api.example.com/v1/chat/completions',
          model: 'coach-model',
        ),
        apiKey: 'super-secret-key',
      ),
      throwsA(
        isA<AiRequestException>().having(
          (error) => error.message,
          'message',
          isNot(contains('super-secret-key')),
        ),
      ),
    );
  });

  test('reports truncated structured output clearly', () async {
    final gateway = AiGateway(
      MockClient((request) async {
        return http.Response(
          jsonEncode({
            'choices': [
              {
                'finish_reason': 'length',
                'message': {'content': '{"sessions":['},
              },
            ],
          }),
          200,
        );
      }),
    );

    await expectLater(
      gateway.complete(
        settings: const AiSettings(
          endpoint: 'https://api.deepseek.com/chat/completions',
          model: 'deepseek-flash',
        ),
        apiKey: 'secret',
        messages: const [
          {'role': 'user', 'content': 'Return JSON'},
        ],
        requireJson: true,
      ),
      throwsA(
        isA<AiRequestException>().having(
          (error) => error.message,
          'message',
          contains('截断'),
        ),
      ),
    );
  });
}

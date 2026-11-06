import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import 'ai_settings.dart';

final aiHttpClientProvider = Provider<http.Client>((ref) => http.Client());

final aiGatewayProvider = Provider<AiGateway>((ref) {
  return AiGateway(ref.watch(aiHttpClientProvider));
});

class AiRequestException implements Exception {
  const AiRequestException(this.message);

  final String message;

  @override
  String toString() => message;
}

class AiGateway {
  const AiGateway(this.client);

  final http.Client client;

  Future<String> testConnection({
    required AiSettings settings,
    required String apiKey,
  }) {
    return complete(
      settings: settings,
      apiKey: apiKey,
      messages: const [
        {'role': 'user', 'content': '只回复 OK，不要添加其他内容。'},
      ],
      maxTokens: 16,
    );
  }

  Future<String> complete({
    required AiSettings settings,
    required String apiKey,
    required List<Map<String, dynamic>> messages,
    int maxTokens = 4096,
  }) async {
    if (!settings.isConfigured) {
      throw const AiRequestException('请先配置 AI 服务地址和模型');
    }
    if (apiKey.isEmpty) {
      throw const AiRequestException('请先配置 API Key');
    }
    final uri = normalizeChatEndpoint(settings.endpoint);
    http.Response response;
    try {
      response = await client
          .post(
            uri,
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer $apiKey',
            },
            body: jsonEncode({
              'model': settings.model,
              'messages': messages,
              'temperature': 0.2,
              'max_tokens': maxTokens,
            }),
          )
          .timeout(const Duration(seconds: 100));
    } on Exception catch (error) {
      throw AiRequestException('无法连接 AI 服务：$error');
    }

    Map<String, dynamic> body;
    try {
      body =
          jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
    } on FormatException {
      throw AiRequestException('AI 服务返回了无法识别的响应（${response.statusCode}）');
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final error = body['error'];
      final message = error is Map ? error['message'] : null;
      throw AiRequestException(
        'AI 服务请求失败（${response.statusCode}）：${message ?? '未知错误'}',
      );
    }
    try {
      final choices = body['choices'] as List;
      final message = choices.first as Map<String, dynamic>;
      final content = message['message'] as Map<String, dynamic>;
      final text = content['content'];
      if (text is String) return text;
      if (text is List) {
        return text
            .whereType<Map>()
            .map((part) => part['text'])
            .whereType<String>()
            .join();
      }
    } on Object {
      // Fall through to the user-facing error below.
    }
    throw const AiRequestException('AI 响应中缺少文本内容');
  }

  Uri normalizeChatEndpoint(String input) {
    final value = input.trim();
    final parsed = Uri.tryParse(value);
    if (parsed == null || !parsed.hasScheme || parsed.host.isEmpty) {
      throw const AiRequestException('服务地址格式不正确');
    }
    if (parsed.path.endsWith('/chat/completions')) {
      return parsed;
    }
    final basePath = parsed.path.endsWith('/')
        ? parsed.path.substring(0, parsed.path.length - 1)
        : parsed.path;
    final path = basePath.endsWith('/v1')
        ? '$basePath/chat/completions'
        : '$basePath/v1/chat/completions';
    return parsed.replace(path: path);
  }
}

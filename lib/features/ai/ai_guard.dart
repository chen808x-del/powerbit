import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'ai_settings.dart';

Future<bool> ensureAiConfigured(BuildContext context, WidgetRef ref) async {
  final configuration = await ref.read(aiConfigurationProvider.future);
  if (configuration.isReady) return true;
  if (!context.mounted) return false;

  final openSettings = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('请先接入 AI'),
      content: const Text('制定计划需要 AI 服务。请先填写服务地址、模型名称和 API Key。'),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: const Text('去接入 API'),
        ),
      ],
    ),
  );
  if (openSettings == true && context.mounted) {
    context.push('/profile/ai');
  }
  return false;
}

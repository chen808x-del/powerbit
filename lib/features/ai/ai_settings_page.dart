import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/design/load_system.dart';
import '../../core/theme/app_theme.dart';
import 'ai_gateway.dart';
import 'ai_settings.dart';

class AiSettingsPage extends ConsumerStatefulWidget {
  const AiSettingsPage({super.key});

  @override
  ConsumerState<AiSettingsPage> createState() => _AiSettingsPageState();
}

class _AiSettingsPageState extends ConsumerState<AiSettingsPage> {
  final _endpoint = TextEditingController();
  final _model = TextEditingController();
  final _apiKey = TextEditingController();
  bool _initialized = false;
  bool _saving = false;
  bool _testing = false;
  String? _message;
  bool _messageIsError = false;

  @override
  void dispose() {
    _endpoint.dispose();
    _model.dispose();
    _apiKey.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final configuration = ref.watch(aiConfigurationProvider);
    if (!_initialized && configuration.hasValue) {
      final value = configuration.value!;
      _endpoint.text = value.settings.endpoint;
      _model.text = value.settings.model;
      _initialized = true;
    }

    return Scaffold(
      appBar: AppBar(title: const Text('AI 接入设置')),
      body: configuration.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, stackTrace) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text('读取 AI 配置失败：$error'),
          ),
        ),
        data: (value) => ListView(
          padding: appPagePadding(context),
          children: [
            SleeveSurface(
              accent: value.isReady
                  ? AppColors.plateGreen
                  : AppColors.loadingYellow,
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Icon(
                    value.isReady ? Icons.check_circle : Icons.info_outline,
                    color: value.isReady
                        ? AppColors.plateGreen
                        : AppColors.loadingYellow,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      value.isReady
                          ? 'AI 配置已就绪。API Key 仅保存在本机安全存储中。'
                          : '填写兼容聊天模型接口的地址、模型名称和 API Key 后才能使用 AI。',
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            TextField(
              controller: _endpoint,
              keyboardType: TextInputType.url,
              decoration: const InputDecoration(
                labelText: '服务地址',
                hintText: 'https://example.com/v1/chat/completions',
              ),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _model,
              decoration: const InputDecoration(labelText: '模型名称'),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _apiKey,
              obscureText: true,
              autocorrect: false,
              enableSuggestions: false,
              decoration: InputDecoration(
                labelText: 'API Key',
                hintText: value.hasApiKey ? '已保存，留空表示不修改' : '请输入 API Key',
              ),
            ),
            if (value.hasApiKey) ...[
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: _clearApiKey,
                  child: const Text('清除 API Key'),
                ),
              ),
            ],
            const SizedBox(height: 20),
            FilledButton(
              onPressed: _saving ? null : _save,
              child: Text(_saving ? '保存中…' : '保存配置'),
            ),
            const SizedBox(height: 10),
            OutlinedButton(
              onPressed: _testing ? null : _testConnection,
              child: Text(_testing ? '测试中…' : '测试连接'),
            ),
            if (_message != null) ...[
              const SizedBox(height: 18),
              Text(
                _message!,
                style: TextStyle(
                  color: _messageIsError
                      ? AppColors.collarRed
                      : AppColors.plateGreen,
                ),
              ),
            ],
            const SizedBox(height: 24),
            const Text(
              'AI 功能需要联网。计划查看、训练记录和本地资料不依赖 AI。',
              style: TextStyle(color: AppColors.steel),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _message = null;
    });
    try {
      await ref
          .read(aiConfigurationProvider.notifier)
          .save(
            endpoint: _endpoint.text,
            model: _model.text,
            apiKey: _apiKey.text,
          );
      if (!mounted) return;
      setState(() {
        _apiKey.clear();
        _message = '配置已保存';
        _messageIsError = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _message = '保存失败：$error';
        _messageIsError = true;
      });
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _testConnection() async {
    setState(() {
      _testing = true;
      _message = null;
    });
    try {
      var apiKey = _apiKey.text.trim();
      if (apiKey.isEmpty) {
        apiKey =
            await ref.read(aiConfigurationProvider.notifier).loadApiKey() ?? '';
      }
      final settings = AiSettings(
        endpoint: _endpoint.text.trim(),
        model: _model.text.trim(),
      );
      await ref
          .read(aiGatewayProvider)
          .testConnection(settings: settings, apiKey: apiKey);
      if (!mounted) return;
      setState(() {
        _message = '连接成功';
        _messageIsError = false;
      });
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _message = '连接失败：$error';
        _messageIsError = true;
      });
    } finally {
      if (mounted) setState(() => _testing = false);
    }
  }

  Future<void> _clearApiKey() async {
    await ref.read(aiConfigurationProvider.notifier).clearApiKey();
    if (mounted) {
      setState(() {
        _apiKey.clear();
        _message = 'API Key 已清除';
        _messageIsError = false;
      });
    }
  }
}

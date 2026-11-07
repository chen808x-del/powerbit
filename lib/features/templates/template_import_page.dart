import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../core/design/load_system.dart';
import '../../core/storage/file_picker_service.dart';
import '../../core/theme/app_theme.dart';
import '../ai/ai_gateway.dart';
import '../ai/plan_generation_service.dart';
import 'custom_template.dart';
import 'custom_template_repository.dart';

class TemplateImportPage extends ConsumerStatefulWidget {
  const TemplateImportPage({super.key});

  @override
  ConsumerState<TemplateImportPage> createState() => _TemplateImportPageState();
}

class _TemplateImportPageState extends ConsumerState<TemplateImportPage> {
  final _name = TextEditingController();
  final _description = TextEditingController();
  final _content = TextEditingController();
  final _correction = TextEditingController();
  final _imagePaths = <String>[];
  String? _summary;
  bool _loading = false;
  bool _awaitingConfirmation = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    _content.dispose();
    _correction.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('导入自定义模板')),
      body: ListView(
        padding: appPagePadding(context),
        children: [
          TextField(
            controller: _name,
            decoration: const InputDecoration(labelText: '模板名称'),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _description,
            decoration: const InputDecoration(labelText: '模板描述'),
            maxLines: 2,
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _content,
            decoration: const InputDecoration(
              labelText: '表格或文字说明',
              hintText: '可以直接粘贴计划表格、每周安排或动作说明',
            ),
            minLines: 6,
            maxLines: 12,
          ),
          const SizedBox(height: 14),
          OutlinedButton.icon(
            onPressed: _loading ? null : _pickImage,
            icon: const Icon(Icons.add_photo_alternate_outlined),
            label: const Text('添加模板图片'),
          ),
          if (_imagePaths.isNotEmpty) ...[
            const SizedBox(height: 10),
            for (final path in _imagePaths)
              ListTile(
                dense: true,
                leading: const Icon(Icons.image_outlined),
                title: Text(path.split(RegExp(r'[/\\]')).last),
                trailing: IconButton(
                  onPressed: () => setState(() => _imagePaths.remove(path)),
                  icon: const Icon(Icons.close),
                ),
              ),
          ],
          const SizedBox(height: 20),
          FilledButton(
            onPressed: _loading ? null : _parse,
            child: Text(_loading ? 'AI 正在解析…' : '让 AI 解析模板'),
          ),
          if (_error != null) ...[
            const SizedBox(height: 16),
            Text(_error!, style: const TextStyle(color: AppColors.collarRed)),
          ],
          if (_summary != null) ...[
            const SizedBox(height: 22),
            SleeveSurface(
              accent: AppColors.plateGreen,
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'AI 对模板的理解',
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 10),
                  SelectableText(_summary!),
                  const SizedBox(height: 18),
                  const Text(
                    '该模板理解是否正确？',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: _loading ? null : _reject,
                          child: const Text('否，继续修改'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: FilledButton(
                          onPressed: _loading ? null : _confirmParse,
                          child: const Text('是，保存模板'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
          if (_awaitingConfirmation) ...[
            const SizedBox(height: 16),
            TextField(
              controller: _correction,
              decoration: const InputDecoration(labelText: '哪里理解错了？'),
              maxLines: 3,
            ),
            const SizedBox(height: 10),
            FilledButton(
              onPressed: _loading ? null : _parseCorrection,
              child: const Text('提交修改并重新解析'),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _pickImage() async {
    try {
      final path = await ref.read(filePickerServiceProvider).pickImage();
      if (path != null && path.isNotEmpty && mounted) {
        setState(() {
          if (!_imagePaths.contains(path)) _imagePaths.add(path);
        });
      }
    } catch (error) {
      if (mounted) setState(() => _error = '选择图片失败：$error');
    }
  }

  Future<void> _parse() async {
    if (_name.text.trim().isEmpty) {
      setState(() => _error = '请填写模板名称');
      return;
    }
    if (_content.text.trim().isEmpty && _imagePaths.isEmpty) {
      setState(() => _error = '请填写文字/表格内容或添加图片');
      return;
    }
    await _requestParse();
  }

  Future<void> _parseCorrection() async {
    if (_correction.text.trim().isEmpty) {
      setState(() => _error = '请说明需要修改的地方');
      return;
    }
    await _requestParse(correction: '\n用户对上次理解的修正：${_correction.text.trim()}');
  }

  Future<void> _requestParse({String correction = ''}) async {
    setState(() {
      _loading = true;
      _error = null;
      _awaitingConfirmation = false;
    });
    try {
      final summary = await ref
          .read(planGenerationServiceProvider)
          .parseCustomTemplate(
            name: _name.text.trim(),
            description: _description.text.trim(),
            content: '${_content.text.trim()}$correction',
            imagePaths: _imagePaths,
          );
      if (!mounted) return;
      setState(() => _summary = summary);
    } on Object catch (error) {
      if (!mounted) return;
      setState(
        () => _error = error is AiRequestException ? error.message : '$error',
      );
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _reject() {
    setState(() => _awaitingConfirmation = true);
  }

  Future<void> _confirmParse() async {
    final now = DateTime.now().toUtc();
    final template = CustomTemplate(
      id: const Uuid().v4(),
      name: _name.text.trim(),
      description: _description.text.trim(),
      content: _content.text.trim(),
      imagePaths: List.unmodifiable(_imagePaths),
      aiSummary: _summary!,
      confirmed: true,
      createdAt: now,
      updatedAt: now,
    );
    await ref.read(customTemplatesProvider.notifier).save(template);
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('已导入“${template.name}”')));
      Navigator.of(context).pop();
    }
  }
}

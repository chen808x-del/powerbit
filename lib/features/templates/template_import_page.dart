import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../core/design/load_system.dart';
import '../../core/documents/document_import_service.dart';
import '../../core/storage/file_picker_service.dart';
import '../../core/theme/app_theme.dart';
import '../ai/ai_task_activity.dart';
import '../ai/clarification_dialogs.dart';
import '../ai/clarification_models.dart';
import '../ai/clarification_repository.dart';
import '../ai/template_parse_job.dart';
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
  final _files = <ImportedTemplateFile>[];
  ClarificationSession _session = const ClarificationSession();
  ClarificationSummary? _summary;
  String? _error;
  bool _ready = false;
  DateTime? _consumedJobAt;

  @override
  void initState() {
    super.initState();
    Future<void>.microtask(_restoreDraft);
  }

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    _content.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final parseJob = ref.watch(templateParseJobProvider);
    ref.listen<TemplateParseJobState>(templateParseJobProvider, (
      previous,
      next,
    ) {
      if (next.completedAt != null &&
          previous?.completedAt != next.completedAt) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _consumeTemplateJob(next);
        });
      }
    });
    final loading = parseJob.isRunning;
    return Scaffold(
      appBar: AppBar(title: const Text('导入自定义模板')),
      body: !_ready
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: appPagePadding(context),
              children: [
                TextField(
                  controller: _name,
                  decoration: const InputDecoration(labelText: '模板名称'),
                  onChanged: (_) => _sourceEdited(),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: _description,
                  decoration: const InputDecoration(labelText: '模板描述'),
                  maxLines: 2,
                  onChanged: (_) => _sourceEdited(),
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
                  onChanged: (_) => _sourceEdited(),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: loading ? null : _pickImages,
                        icon: const Icon(Icons.photo_library_outlined),
                        label: const Text('从图片导入'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: loading ? null : _pickFiles,
                        icon: const Icon(Icons.folder_open_outlined),
                        label: const Text('从文件导入'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  '图片、PDF、TXT、CSV、XLSX、DOCX；最多5个，每个不超过20MB',
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: AppColors.steel),
                ),
                if (_files.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  SleeveSurface(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    child: Column(
                      children: [
                        for (var index = 0; index < _files.length; index++) ...[
                          if (index > 0) const Divider(),
                          _FileRow(
                            file: _files[index],
                            onDelete: () => _removeFile(_files[index]),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 18),
                FilledButton.icon(
                  onPressed: loading ? null : _primaryAction,
                  icon: Icon(_primaryIcon),
                  label: Text(_primaryLabel),
                ),
                if (loading) ...[
                  const SizedBox(height: 14),
                  const LinearProgressIndicator(),
                  const SizedBox(height: 8),
                  const Text(
                    'AI 正在后台解析，你可以先返回其他页面，完成后会提示你。',
                    style: TextStyle(color: AppColors.steel),
                  ),
                ],
                if (_error != null) ...[
                  const SizedBox(height: 14),
                  Text(
                    _error!,
                    style: const TextStyle(color: AppColors.collarRed),
                  ),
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
                        Text(_summary!.promptText),
                        const SizedBox(height: 16),
                        FilledButton(
                          onPressed: _reviewSummary,
                          child: const Text('确认或修改理解'),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
    );
  }

  bool get _hasPendingQuestions =>
      _session.rounds.isNotEmpty &&
      _session.rounds
          .expand((round) => round.questions)
          .any((question) => !question.isAnswered);

  String get _primaryLabel {
    if (_summary != null) return '确认或修改理解';
    if (_hasPendingQuestions) return '继续确认问题';
    if (_session.rounds.isNotEmpty) return '生成理解总结';
    return '让 AI 分析模板';
  }

  IconData get _primaryIcon {
    if (_summary != null) return Icons.fact_check_outlined;
    if (_hasPendingQuestions) return Icons.question_answer_outlined;
    return Icons.auto_awesome;
  }

  Future<void> _restoreDraft() async {
    final payload = ref
        .read(clarificationRepositoryProvider)
        .load(ClarificationRepository.templateDraftId);
    if (payload != null) {
      _name.text = payload['name'] as String? ?? '';
      _description.text = payload['description'] as String? ?? '';
      _content.text = payload['content'] as String? ?? '';
      _files
        ..clear()
        ..addAll(
          (payload['files'] as List? ?? const []).map(
            (item) => ImportedTemplateFile.fromJson(
              Map<String, dynamic>.from(item as Map),
            ),
          ),
        );
      _session = ClarificationSession.fromJson(
        Map<String, dynamic>.from(payload['clarification'] as Map? ?? const {}),
      );
      _summary = _parseSummary(payload['summary']);
    }
    if (mounted) {
      setState(() => _ready = true);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _consumeTemplateJob(ref.read(templateParseJobProvider));
        }
      });
    }
  }

  void _saveDraft() {
    if (!_ready) return;
    ref
        .read(clarificationRepositoryProvider)
        .save(
          id: ClarificationRepository.templateDraftId,
          kind: ClarificationRepository.templateDraftKind,
          payload: {
            'name': _name.text,
            'description': _description.text,
            'content': _content.text,
            'files': _files.map((file) => file.toJson()).toList(),
            'clarification': _session.toJson(),
            'summary': _summary?.toJson(),
          },
        );
  }

  void _sourceEdited() {
    if (_session.rounds.isNotEmpty || _summary != null) {
      setState(() {
        _session = const ClarificationSession();
        _summary = null;
      });
    }
    _saveDraft();
  }

  Future<void> _pickImages() async {
    await _pick(
      () => ref.read(filePickerServiceProvider).pickImages(),
      source: '图片',
    );
  }

  Future<void> _pickFiles() async {
    await _pick(
      () => ref.read(filePickerServiceProvider).pickTemplateFiles(),
      source: '文件',
    );
  }

  Future<void> _pick(
    Future<List<String>> Function() picker, {
    required String source,
  }) async {
    setState(() => _error = null);
    try {
      final paths = await picker();
      if (!mounted || paths.isEmpty) return;
      final remaining = DocumentImportService.maxFiles - _files.length;
      if (remaining <= 0) {
        setState(() => _error = '最多只能导入5个文件');
        return;
      }
      if (paths.length > remaining) {
        setState(() => _error = '本次只导入前$remaining个文件，合计最多5个');
      }
      final service = ref.read(documentImportServiceProvider);
      final imported = <ImportedTemplateFile>[];
      for (final path in paths.take(remaining)) {
        try {
          imported.add(await service.importFile(path));
        } on Object catch (error) {
          setState(() => _error = '导入$source失败：$error');
        }
      }
      if (!mounted || imported.isEmpty) return;
      setState(() {
        _files.addAll(imported);
        _session = const ClarificationSession();
        _summary = null;
      });
      _saveDraft();
    } on Object catch (error) {
      if (mounted) setState(() => _error = '选择$source失败：$error');
    }
  }

  void _removeFile(ImportedTemplateFile file) {
    setState(() {
      _files.removeWhere((item) => item.id == file.id);
      _session = const ClarificationSession();
      _summary = null;
    });
    _saveDraft();
  }

  Future<void> _primaryAction() async {
    if (_summary != null) {
      await _reviewSummary();
      return;
    }
    if (_session.rounds.isNotEmpty) {
      final position = _resumePosition();
      if (position != null) {
        await _askQuestions(position.$1, position.$2);
      } else {
        await _summarize();
      }
      return;
    }
    if (!_validateInput()) return;
    await _requestQuestions();
  }

  bool _validateInput() {
    if (_name.text.trim().isEmpty) {
      setState(() => _error = '请填写模板名称');
      return false;
    }
    final hasDocumentText = _files.any(
      (file) => !file.isImage && file.extractedText.trim().isNotEmpty,
    );
    if (_content.text.trim().isEmpty &&
        !hasDocumentText &&
        !_files.any((file) => file.isImage)) {
      setState(() => _error = '请填写文字，或导入包含可用内容的图片/文档');
      return false;
    }
    final emptyDocuments = _files.where(
      (file) =>
          !file.isImage &&
          file.extractedText.trim().isEmpty &&
          file.extractionError != null,
    );
    if (emptyDocuments.isNotEmpty &&
        _content.text.trim().isEmpty &&
        !_files.any((file) => file.isImage)) {
      setState(() => _error = '文档没有提取到文字，请重新导入文字版文件或改用图片导入');
      return false;
    }
    return true;
  }

  Future<void> _requestQuestions({String correction = ''}) async {
    setState(() => _error = null);
    final started = ref
        .read(templateParseJobProvider.notifier)
        .askQuestions(
          name: _name.text.trim(),
          description: _description.text.trim(),
          content: _combinedText,
          imagePaths: _imagePaths,
          session: _session,
          correction: correction,
        );
    if (!started && mounted) {
      showAiTaskBusyMessage(context);
    }
  }

  Future<bool> _askQuestions(
    int roundIndex,
    int questionIndex, {
    bool summarizeAfter = true,
  }) async {
    final completed = await showClarificationQuestions(
      context: context,
      session: _session,
      startRoundIndex: roundIndex,
      startQuestionIndex: questionIndex,
      onChanged: (session) {
        setState(() => _session = session);
        _saveDraft();
      },
    );
    if (!mounted) return false;
    if (completed) {
      if (_session.rounds[roundIndex].questions.length >= 10) {
        final decision = await showClarificationLimitDialog(context);
        if (!mounted) return false;
        if (decision == ClarificationLimitDecision.supplement) {
          final text = await showClarificationCorrectionDialog(context);
          if (text != null && mounted) {
            setState(() => _session = _session.withSupplement(text));
            _saveDraft();
          }
        }
        if (!mounted) return false;
      }
      if (summarizeAfter) await _summarize();
    }
    return completed;
  }

  Future<void> _summarize() async {
    if (!_validateInput()) return;
    setState(() => _error = null);
    final started = ref
        .read(templateParseJobProvider.notifier)
        .summarize(
          name: _name.text.trim(),
          description: _description.text.trim(),
          content: _combinedText,
          imagePaths: _imagePaths,
          session: _session,
        );
    if (!started && mounted) {
      showAiTaskBusyMessage(context);
    }
  }

  Future<void> _consumeTemplateJob(TemplateParseJobState job) async {
    if (!_ready ||
        job.completedAt == null ||
        _consumedJobAt == job.completedAt ||
        !job.matches(
          name: _name.text.trim(),
          description: _description.text.trim(),
          content: _combinedText,
          imagePaths: _imagePaths,
          session: _session,
        )) {
      return;
    }
    _consumedJobAt = job.completedAt;
    if (job.isFailed) {
      setState(() => _error = job.error ?? 'AI 模板解析失败');
      ref.read(templateParseJobProvider.notifier).clear();
      return;
    }
    if (!job.isCompleted) return;
    switch (job.operation) {
      case TemplateParseOperation.questions:
        final round = job.round;
        if (round == null) return;
        if (round.questions.isEmpty) {
          ref.read(templateParseJobProvider.notifier).clear();
          await _summarize();
          return;
        }
        final roundIndex = _session.rounds.length;
        setState(() {
          _session = _session.addRound(round);
          _summary = null;
        });
        _saveDraft();
        await _askQuestions(roundIndex, 0);
      case TemplateParseOperation.summary:
        final summary = job.summary;
        if (summary == null) return;
        setState(() {
          _summary = summary;
          _session = _session.withSummary(summary);
        });
        _saveDraft();
        await _reviewSummary();
      case null:
        return;
    }
  }

  Future<void> _reviewSummary() async {
    final summary = _summary;
    if (summary == null) return;
    final decision = await showClarificationSummary(context, summary: summary);
    if (!mounted) return;
    switch (decision) {
      case ClarificationSummaryDecision.confirmed:
        await _confirmParse();
      case ClarificationSummaryDecision.editAnswers:
        final position = _firstQuestionPosition();
        if (position == null) {
          await _requestQuestions(correction: '用户认为上一轮理解不正确，请重新检查需求并继续提问。');
          break;
        }
        final completed = await _askQuestions(
          position.$1,
          position.$2,
          summarizeAfter: false,
        );
        if (completed && mounted) {
          await _requestQuestions(correction: '用户认为上一轮理解不正确，并已返回修改答案。请重新检查需求。');
        }
      case ClarificationSummaryDecision.incorrect:
        final correction = await showClarificationCorrectionDialog(context);
        if (correction != null && mounted) {
          setState(() => _summary = null);
          await _requestQuestions(correction: correction);
        }
      case ClarificationSummaryDecision.cancelled:
        break;
    }
  }

  (int, int)? _firstQuestionPosition() {
    for (
      var roundIndex = 0;
      roundIndex < _session.rounds.length;
      roundIndex++
    ) {
      if (_session.rounds[roundIndex].questions.isNotEmpty) {
        return (roundIndex, 0);
      }
    }
    return null;
  }

  (int, int)? _resumePosition() {
    for (
      var roundIndex = 0;
      roundIndex < _session.rounds.length;
      roundIndex++
    ) {
      final questions = _session.rounds[roundIndex].questions;
      for (
        var questionIndex = 0;
        questionIndex < questions.length;
        questionIndex++
      ) {
        if (!questions[questionIndex].isAnswered) {
          return (roundIndex, questionIndex);
        }
      }
    }
    return null;
  }

  String get _combinedText {
    final parts = <String>[
      if (_content.text.trim().isNotEmpty) _content.text.trim(),
      for (final file in _files)
        if (!file.isImage && file.extractedText.trim().isNotEmpty)
          '文件：${file.name}\n${file.extractedText.trim()}',
    ];
    return parts.join('\n\n');
  }

  List<String> get _imagePaths => [
    for (final file in _files)
      if (file.isImage) file.path,
  ];

  Future<void> _confirmParse() async {
    final now = DateTime.now().toUtc();
    final template = CustomTemplate(
      id: const Uuid().v4(),
      name: _name.text.trim(),
      description: _description.text.trim(),
      content: _combinedText,
      imagePaths: List.unmodifiable(_imagePaths),
      aiSummary: _summary!.promptText,
      confirmed: true,
      createdAt: now,
      updatedAt: now,
    );
    await ref.read(customTemplatesProvider.notifier).save(template);
    ref
        .read(clarificationRepositoryProvider)
        .clear(ClarificationRepository.templateDraftId);
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('已导入“${template.name}”')));
      Navigator.of(context).pop();
    }
  }

  ClarificationSummary? _parseSummary(Object? value) {
    if (value is Map) {
      return ClarificationSummary.fromJson(Map<String, dynamic>.from(value));
    }
    if (value is String && value.isNotEmpty) {
      return ClarificationSummary.fromLegacy(value);
    }
    return null;
  }
}

class _FileRow extends StatelessWidget {
  const _FileRow({required this.file, required this.onDelete});

  final ImportedTemplateFile file;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final hasError = file.extractionError != null;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(
        file.isImage ? Icons.image_outlined : Icons.description_outlined,
        color: hasError ? AppColors.collarRed : AppColors.plateBlue,
      ),
      title: Text(file.name, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(
        hasError
            ? file.extractionError!
            : file.isImage
            ? '由 AI 识别图片'
            : '已提取 ${file.extractedText.length} 个字符',
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          color: hasError ? AppColors.collarRed : AppColors.steel,
        ),
      ),
      trailing: IconButton(
        tooltip: '移除文件',
        onPressed: onDelete,
        icon: const Icon(Icons.close),
      ),
    );
  }
}

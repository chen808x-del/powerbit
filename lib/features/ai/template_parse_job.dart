import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'ai_gateway.dart';
import 'ai_task_activity.dart';
import 'clarification_models.dart';
import 'clarification_service.dart';

enum TemplateParseOperation { questions, summary }

enum TemplateParseJobStatus { idle, running, completed, failed }

class TemplateParseJobState {
  const TemplateParseJobState({
    required this.status,
    this.operation,
    this.name = '',
    this.description = '',
    this.content = '',
    this.imagePaths = const [],
    this.session = const ClarificationSession(),
    this.correction = '',
    this.round,
    this.summary,
    this.error,
    this.startedAt,
    this.completedAt,
  });

  const TemplateParseJobState.idle()
    : status = TemplateParseJobStatus.idle,
      operation = null,
      name = '',
      description = '',
      content = '',
      imagePaths = const [],
      session = const ClarificationSession(),
      correction = '',
      round = null,
      summary = null,
      error = null,
      startedAt = null,
      completedAt = null;

  final TemplateParseJobStatus status;
  final TemplateParseOperation? operation;
  final String name;
  final String description;
  final String content;
  final List<String> imagePaths;
  final ClarificationSession session;
  final String correction;
  final ClarificationRound? round;
  final ClarificationSummary? summary;
  final String? error;
  final DateTime? startedAt;
  final DateTime? completedAt;

  bool get isRunning => status == TemplateParseJobStatus.running;
  bool get isCompleted => status == TemplateParseJobStatus.completed;
  bool get isFailed => status == TemplateParseJobStatus.failed;

  bool matches({
    required String name,
    required String description,
    required String content,
    required List<String> imagePaths,
    required ClarificationSession session,
  }) {
    return this.name == name &&
        this.description == description &&
        this.content == content &&
        _sameStrings(this.imagePaths, imagePaths) &&
        this.session.toJson().toString() == session.toJson().toString();
  }

  static bool _sameStrings(List<String> left, List<String> right) {
    if (left.length != right.length) return false;
    for (var index = 0; index < left.length; index++) {
      if (left[index] != right[index]) return false;
    }
    return true;
  }
}

final templateParseJobProvider =
    NotifierProvider<TemplateParseJobController, TemplateParseJobState>(
      TemplateParseJobController.new,
    );

class TemplateParseJobController extends Notifier<TemplateParseJobState> {
  @override
  TemplateParseJobState build() => const TemplateParseJobState.idle();

  bool askQuestions({
    required String name,
    required String description,
    required String content,
    required List<String> imagePaths,
    required ClarificationSession session,
    String correction = '',
  }) {
    final started = TemplateParseJobState(
      status: TemplateParseJobStatus.running,
      operation: TemplateParseOperation.questions,
      name: name,
      description: description,
      content: content,
      imagePaths: List.unmodifiable(imagePaths),
      session: session,
      correction: correction,
      startedAt: DateTime.now().toUtc(),
    );
    if (!_begin(started)) return false;
    unawaited(_runQuestions(started));
    return true;
  }

  Future<void> _runQuestions(TemplateParseJobState started) async {
    try {
      final round = await ref
          .read(aiClarificationServiceProvider)
          .askTemplateQuestions(
            name: started.name,
            description: started.description,
            content: started.content,
            imagePaths: started.imagePaths,
            session: started.session,
            correction: started.correction,
          );
      if (state.startedAt != started.startedAt) return;
      final completed = TemplateParseJobState(
        status: TemplateParseJobStatus.completed,
        operation: TemplateParseOperation.questions,
        name: started.name,
        description: started.description,
        content: started.content,
        imagePaths: started.imagePaths,
        session: started.session,
        correction: started.correction,
        round: round,
        startedAt: started.startedAt,
        completedAt: DateTime.now().toUtc(),
      );
      state = completed;
      ref
          .read(aiTaskActivityProvider.notifier)
          .complete(
            message: round.questions.isEmpty ? '模板分析完成，正在整理理解' : '模板解析需要你确认',
            route: '/profile/templates/import',
          );
    } on Object catch (error) {
      _fail(started, error);
    }
  }

  bool summarize({
    required String name,
    required String description,
    required String content,
    required List<String> imagePaths,
    required ClarificationSession session,
  }) {
    final started = TemplateParseJobState(
      status: TemplateParseJobStatus.running,
      operation: TemplateParseOperation.summary,
      name: name,
      description: description,
      content: content,
      imagePaths: List.unmodifiable(imagePaths),
      session: session,
      startedAt: DateTime.now().toUtc(),
    );
    if (!_begin(started)) return false;
    unawaited(_runSummary(started));
    return true;
  }

  Future<void> _runSummary(TemplateParseJobState started) async {
    try {
      final summary = await ref
          .read(aiClarificationServiceProvider)
          .summarizeTemplate(
            name: started.name,
            description: started.description,
            content: started.content,
            imagePaths: started.imagePaths,
            session: started.session,
          );
      if (state.startedAt != started.startedAt) return;
      final completed = TemplateParseJobState(
        status: TemplateParseJobStatus.completed,
        operation: TemplateParseOperation.summary,
        name: started.name,
        description: started.description,
        content: started.content,
        imagePaths: started.imagePaths,
        session: started.session,
        summary: summary,
        startedAt: started.startedAt,
        completedAt: DateTime.now().toUtc(),
      );
      state = completed;
      ref
          .read(aiTaskActivityProvider.notifier)
          .complete(message: '模板理解已生成', route: '/profile/templates/import');
    } on Object catch (error) {
      _fail(started, error);
    }
  }

  bool _begin(TemplateParseJobState started) {
    if (state.isRunning) return false;
    if (!ref
        .read(aiTaskActivityProvider.notifier)
        .begin(
          kind: AiTaskKind.templateParsing,
          title: '解析自定义模板',
          route: '/profile/templates/import',
        )) {
      return false;
    }
    state = started;
    return true;
  }

  void _fail(TemplateParseJobState started, Object error) {
    if (state.startedAt != started.startedAt) return;
    final message = error is AiRequestException ? error.message : '$error';
    final failed = TemplateParseJobState(
      status: TemplateParseJobStatus.failed,
      operation: started.operation,
      name: started.name,
      description: started.description,
      content: started.content,
      imagePaths: started.imagePaths,
      session: started.session,
      correction: started.correction,
      error: message,
      startedAt: started.startedAt,
      completedAt: DateTime.now().toUtc(),
    );
    state = failed;
    ref
        .read(aiTaskActivityProvider.notifier)
        .fail(message, route: '/profile/templates/import');
  }

  void clear() {
    state = const TemplateParseJobState.idle();
  }
}

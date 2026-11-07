import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

enum AiTaskKind { planGeneration, templateParsing, planRevision }

enum AiTaskStatus { idle, running, completed, failed }

class AiTaskActivityState {
  const AiTaskActivityState({
    required this.status,
    this.kind,
    this.title = '',
    this.route,
    this.message,
    this.startedAt,
    this.completedAt,
  });

  const AiTaskActivityState.idle()
    : status = AiTaskStatus.idle,
      kind = null,
      title = '',
      route = null,
      message = null,
      startedAt = null,
      completedAt = null;

  final AiTaskStatus status;
  final AiTaskKind? kind;
  final String title;
  final String? route;
  final String? message;
  final DateTime? startedAt;
  final DateTime? completedAt;

  bool get isRunning => status == AiTaskStatus.running;
  bool get isCompleted => status == AiTaskStatus.completed;
  bool get isFailed => status == AiTaskStatus.failed;
}

final aiTaskActivityProvider =
    NotifierProvider<AiTaskActivityController, AiTaskActivityState>(
      AiTaskActivityController.new,
    );

class AiTaskActivityController extends Notifier<AiTaskActivityState> {
  @override
  AiTaskActivityState build() => const AiTaskActivityState.idle();

  bool begin({
    required AiTaskKind kind,
    required String title,
    required String route,
  }) {
    if (state.isRunning) return false;
    state = AiTaskActivityState(
      status: AiTaskStatus.running,
      kind: kind,
      title: title,
      route: route,
      startedAt: DateTime.now().toUtc(),
    );
    return true;
  }

  void complete({required String message, String? route}) {
    if (!state.isRunning) return;
    state = AiTaskActivityState(
      status: AiTaskStatus.completed,
      kind: state.kind,
      title: state.title,
      route: route ?? state.route,
      message: message,
      startedAt: state.startedAt,
      completedAt: DateTime.now().toUtc(),
    );
  }

  void fail(String error, {String? route}) {
    if (!state.isRunning) return;
    state = AiTaskActivityState(
      status: AiTaskStatus.failed,
      kind: state.kind,
      title: state.title,
      route: route ?? state.route,
      message: error,
      startedAt: state.startedAt,
      completedAt: DateTime.now().toUtc(),
    );
  }

  void clear() {
    state = const AiTaskActivityState.idle();
  }
}

const aiTaskBusyMessage = '现在ai有一份尚未完成的任务';

void showAiTaskBusyMessage(BuildContext context) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(const SnackBar(content: Text(aiTaskBusyMessage)));
}

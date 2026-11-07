import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../plan/plan_models.dart';
import '../plan/training_plan.dart';
import 'ai_gateway.dart';
import 'ai_task_activity.dart';
import 'clarification_models.dart';
import 'clarification_repository.dart';
import 'clarification_service.dart';

enum PlanRevisionJobStatus { idle, running, completed, failed }

class PlanRevisionJobState {
  const PlanRevisionJobState({
    required this.status,
    this.candidatePlanId,
    this.request = '',
    this.afterPlan,
    this.summary,
    this.changedSessionIds = const {},
    this.error,
    this.startedAt,
    this.completedAt,
  });

  const PlanRevisionJobState.idle()
    : status = PlanRevisionJobStatus.idle,
      candidatePlanId = null,
      request = '',
      afterPlan = null,
      summary = null,
      changedSessionIds = const {},
      error = null,
      startedAt = null,
      completedAt = null;

  final PlanRevisionJobStatus status;
  final String? candidatePlanId;
  final String request;
  final TrainingPlan? afterPlan;
  final ClarificationSummary? summary;
  final Set<String> changedSessionIds;
  final String? error;
  final DateTime? startedAt;
  final DateTime? completedAt;

  bool get isRunning => status == PlanRevisionJobStatus.running;
  bool get isCompleted => status == PlanRevisionJobStatus.completed;
  bool get isFailed => status == PlanRevisionJobStatus.failed;

  Map<String, dynamic> toJson() => {
    'status': status.name,
    'candidatePlanId': candidatePlanId,
    'request': request,
    'afterPlan': afterPlan?.toJson(),
    'summary': summary?.toJson(),
    'changedSessionIds': changedSessionIds.toList(),
    'error': error,
    'startedAt': startedAt?.toIso8601String(),
    'completedAt': completedAt?.toIso8601String(),
  };

  factory PlanRevisionJobState.fromJson(Map<String, dynamic> json) {
    final status = PlanRevisionJobStatus.values.byName(
      json['status'] as String? ?? PlanRevisionJobStatus.idle.name,
    );
    return PlanRevisionJobState(
      status: status == PlanRevisionJobStatus.running
          ? PlanRevisionJobStatus.failed
          : status,
      candidatePlanId: json['candidatePlanId'] as String?,
      request: json['request'] as String? ?? '',
      afterPlan: json['afterPlan'] == null
          ? null
          : TrainingPlan.fromJson(
              Map<String, dynamic>.from(json['afterPlan'] as Map),
            ),
      summary: json['summary'] == null
          ? null
          : ClarificationSummary.fromJson(
              Map<String, dynamic>.from(json['summary'] as Map),
            ),
      changedSessionIds: Set<String>.from(
        json['changedSessionIds'] as List? ?? const [],
      ),
      error: status == PlanRevisionJobStatus.running
          ? '上次后台生成因应用关闭而中断'
          : json['error'] as String?,
      startedAt: json['startedAt'] == null
          ? null
          : DateTime.parse(json['startedAt'] as String),
      completedAt: json['completedAt'] == null
          ? null
          : DateTime.parse(json['completedAt'] as String),
    );
  }
}

final planRevisionJobProvider =
    NotifierProvider<PlanRevisionJobController, PlanRevisionJobState>(
      PlanRevisionJobController.new,
    );

class PlanRevisionJobController extends Notifier<PlanRevisionJobState> {
  @override
  PlanRevisionJobState build() {
    final payload = ref
        .read(clarificationRepositoryProvider)
        .load(ClarificationRepository.planRevisionResultId);
    return payload == null
        ? const PlanRevisionJobState.idle()
        : PlanRevisionJobState.fromJson(payload);
  }

  bool start({
    required TrainingPlan plan,
    required PlanDraft draft,
    required String request,
    required ClarificationSession session,
    required ClarificationSummary summary,
  }) {
    if (state.isRunning) return false;
    final activity = ref.read(aiTaskActivityProvider.notifier);
    if (!activity.begin(
      kind: AiTaskKind.planRevision,
      title: 'AI 修改训练计划',
      route: '/plan',
    )) {
      return false;
    }
    final started = PlanRevisionJobState(
      status: PlanRevisionJobStatus.running,
      candidatePlanId: plan.id,
      request: request,
      summary: summary,
      startedAt: DateTime.now().toUtc(),
    );
    state = started;
    _persist(started);
    unawaited(
      _run(
        started: started,
        plan: plan,
        draft: draft,
        request: request,
        session: session,
        summary: summary,
      ),
    );
    return true;
  }

  Future<void> _run({
    required PlanRevisionJobState started,
    required TrainingPlan plan,
    required PlanDraft draft,
    required String request,
    required ClarificationSession session,
    required ClarificationSummary summary,
  }) async {
    try {
      final result = await ref
          .read(aiClarificationServiceProvider)
          .revisePlan(
            plan: plan,
            draft: draft,
            request: request,
            session: session,
            confirmedSummary: summary.promptText,
          );
      if (state.startedAt != started.startedAt) return;
      final completed = PlanRevisionJobState(
        status: PlanRevisionJobStatus.completed,
        candidatePlanId: plan.id,
        request: request,
        afterPlan: result.plan,
        summary: summary,
        changedSessionIds: result.changedSessionIds,
        startedAt: started.startedAt,
        completedAt: DateTime.now().toUtc(),
      );
      state = completed;
      _persist(completed);
      ref
          .read(aiTaskActivityProvider.notifier)
          .complete(message: 'AI 计划修改已完成', route: '/plan');
    } on Object catch (error) {
      if (state.startedAt != started.startedAt) return;
      final message = error is AiRequestException ? error.message : '$error';
      final failed = PlanRevisionJobState(
        status: PlanRevisionJobStatus.failed,
        candidatePlanId: plan.id,
        request: request,
        summary: summary,
        error: message,
        startedAt: started.startedAt,
        completedAt: DateTime.now().toUtc(),
      );
      state = failed;
      _persist(failed);
      ref.read(aiTaskActivityProvider.notifier).fail(message, route: '/plan');
    }
  }

  void clear() {
    state = const PlanRevisionJobState.idle();
    ref
        .read(clarificationRepositoryProvider)
        .clear(ClarificationRepository.planRevisionResultId);
  }

  void _persist(PlanRevisionJobState value) {
    ref
        .read(clarificationRepositoryProvider)
        .save(
          id: ClarificationRepository.planRevisionResultId,
          kind: ClarificationRepository.planRevisionResultKind,
          payload: value.toJson(),
        );
  }
}

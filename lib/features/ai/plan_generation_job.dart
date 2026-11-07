import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../plan/plan_models.dart';
import '../plan/plan_repository.dart';
import '../plan/training_plan.dart';
import '../profile/user_profile.dart';
import 'ai_gateway.dart';
import 'ai_task_activity.dart';
import 'plan_generation_service.dart';

enum PlanGenerationJobStatus { idle, running, completed, failed }

class PlanGenerationJobState {
  const PlanGenerationJobState({
    required this.status,
    this.plan,
    this.error,
    this.startedAt,
    this.completedAt,
  });

  const PlanGenerationJobState.idle()
    : status = PlanGenerationJobStatus.idle,
      plan = null,
      error = null,
      startedAt = null,
      completedAt = null;

  final PlanGenerationJobStatus status;
  final TrainingPlan? plan;
  final String? error;
  final DateTime? startedAt;
  final DateTime? completedAt;

  bool get isRunning => status == PlanGenerationJobStatus.running;
  bool get isCompleted => status == PlanGenerationJobStatus.completed;
  bool get isFailed => status == PlanGenerationJobStatus.failed;
}

final planGenerationJobProvider =
    NotifierProvider<PlanGenerationJobController, PlanGenerationJobState>(
      PlanGenerationJobController.new,
    );

class PlanGenerationJobController extends Notifier<PlanGenerationJobState> {
  @override
  PlanGenerationJobState build() => const PlanGenerationJobState.idle();

  bool start({required PlanDraft draft, required UserProfile profile}) {
    if (state.isRunning) return false;
    final activity = ref.read(aiTaskActivityProvider.notifier);
    if (!activity.begin(
      kind: AiTaskKind.planGeneration,
      title: '生成训练计划',
      route: '/plan/generated',
    )) {
      return false;
    }
    final started = PlanGenerationJobState(
      status: PlanGenerationJobStatus.running,
      startedAt: DateTime.now().toUtc(),
    );
    state = started;
    unawaited(_run(started: started, draft: draft, profile: profile));
    return true;
  }

  Future<void> _run({
    required PlanGenerationJobState started,
    required PlanDraft draft,
    required UserProfile profile,
  }) async {
    try {
      final plan = await ref
          .read(planGenerationServiceProvider)
          .generatePlan(draft: draft, profile: profile);
      ref.read(planRepositoryProvider).saveCandidate(plan);
      if (state.startedAt != started.startedAt) return;
      state = PlanGenerationJobState(
        status: PlanGenerationJobStatus.completed,
        plan: plan,
        startedAt: started.startedAt,
        completedAt: DateTime.now().toUtc(),
      );
      ref.invalidate(candidatePlanProvider);
      ref
          .read(aiTaskActivityProvider.notifier)
          .complete(message: '计划已生成，等待确认', route: '/plan/generated');
    } on Object catch (error) {
      if (state.startedAt != started.startedAt) return;
      final message = error is AiRequestException ? error.message : '$error';
      state = PlanGenerationJobState(
        status: PlanGenerationJobStatus.failed,
        error: message,
        startedAt: started.startedAt,
        completedAt: DateTime.now().toUtc(),
      );
      ref
          .read(aiTaskActivityProvider.notifier)
          .fail(message, route: '/plan/generated');
    }
  }

  void clear() {
    state = const PlanGenerationJobState.idle();
  }
}

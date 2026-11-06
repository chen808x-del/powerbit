import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/storage/local_database.dart';
import 'plan_models.dart';
import 'training_plan.dart';

final planRepositoryProvider = Provider<PlanRepository>((ref) {
  return PlanRepository(ref.watch(databaseProvider));
});

final planDraftProvider =
    AsyncNotifierProvider<PlanDraftController, PlanDraft?>(
      PlanDraftController.new,
    );

final candidatePlanProvider = FutureProvider<TrainingPlan?>((ref) {
  return ref.watch(planRepositoryProvider).loadCandidate();
});

final activePlanProvider = FutureProvider<TrainingPlan?>((ref) {
  return ref.watch(planRepositoryProvider).loadActivePlan();
});

class PlanRepository {
  const PlanRepository(this.database);

  final LocalDatabase database;

  PlanDraft? loadDraft() {
    final record = database.getRecord(PlanDraft.recordId);
    return record == null ? null : PlanDraft.fromJson(record.payload);
  }

  void saveDraft(PlanDraft draft) {
    database.putRecord(
      id: PlanDraft.recordId,
      kind: PlanDraft.recordKind,
      payload: draft.toJson(),
    );
  }

  void deleteDraft() {
    database.softDelete(PlanDraft.recordId);
  }

  TrainingPlan? loadCandidate() {
    final record = database.getRecord('candidate_plan');
    return record == null ? null : TrainingPlan.fromJson(record.payload);
  }

  void saveCandidate(TrainingPlan plan) {
    database.putRecord(
      id: 'candidate_plan',
      kind: 'candidate_plan',
      payload: plan.toJson(),
    );
  }

  Future<TrainingPlan?> loadActivePlan() async {
    final plans = database
        .listByKind('training_plan')
        .map((record) => TrainingPlan.fromJson(record.payload));
    for (final plan in plans) {
      if (plan.status == TrainingPlanStatus.active) return plan;
    }
    return null;
  }

  Future<void> activatePlan(TrainingPlan plan) async {
    for (final record in database.listByKind('training_plan')) {
      final existing = TrainingPlan.fromJson(record.payload);
      if (existing.status == TrainingPlanStatus.active) {
        database.putRecord(
          id: existing.id,
          kind: 'training_plan',
          payload: existing
              .copyWith(
                status: TrainingPlanStatus.replaced,
                updatedAt: DateTime.now().toUtc(),
              )
              .toJson(),
        );
      }
    }
    final active = plan.copyWith(
      status: TrainingPlanStatus.active,
      updatedAt: DateTime.now().toUtc(),
    );
    database.putRecord(
      id: active.id,
      kind: 'training_plan',
      payload: active.toJson(),
    );
    database.softDelete('candidate_plan');
  }

  Future<void> updatePlan(TrainingPlan plan) async {
    database.putRecord(
      id: plan.id,
      kind: 'training_plan',
      payload: plan.copyWith(updatedAt: DateTime.now().toUtc()).toJson(),
    );
  }

  TrainingPlan applyMissedAction(
    TrainingPlan plan,
    String sessionId,
    MissedSessionAction action,
  ) {
    final sessionIndex = plan.sessions.indexWhere(
      (session) => session.id == sessionId,
    );
    if (sessionIndex < 0) {
      throw StateError('Plan session not found');
    }
    final sessions = [...plan.sessions];
    switch (action) {
      case MissedSessionAction.makeup:
        sessions[sessionIndex] = sessions[sessionIndex].copyWith(
          isMakeupPending: true,
        );
      case MissedSessionAction.shift:
        for (var index = sessionIndex; index < sessions.length; index++) {
          sessions[index] = sessions[index].copyWith(
            date: sessions[index].date.add(const Duration(days: 7)),
          );
        }
      case MissedSessionAction.skip:
        sessions[sessionIndex] = sessions[sessionIndex].copyWith(
          isSkipped: true,
          isMakeupPending: false,
        );
    }
    return plan.copyWith(sessions: sessions, updatedAt: DateTime.now().toUtc());
  }

  TrainingPlan reschedule(
    TrainingPlan plan, {
    required DateTime startDate,
    required PlanScheduleMode mode,
  }) {
    final dates = const PlanScheduleGenerator().generate(
      startDate: startDate,
      mode: mode,
      weeks: plan.weeks,
      trainingDaysPerWeek: plan.trainingDaysPerWeek,
      weekdays: plan.trainingWeekdays,
      deloadEvery: plan.deloadEvery,
    );
    if (dates.length != plan.sessions.length) {
      throw StateError('Rescheduling changed the number of workouts');
    }
    return TrainingPlan(
      id: plan.id,
      name: plan.name,
      status: plan.status,
      weeks: plan.weeks,
      startDate: dateOnly(startDate),
      scheduleMode: mode,
      trainingDaysPerWeek: plan.trainingDaysPerWeek,
      trainingWeekdays: plan.trainingWeekdays,
      deloadEvery: plan.deloadEvery,
      sessions: [
        for (var index = 0; index < plan.sessions.length; index++)
          plan.sessions[index].copyWith(
            date: dates[index].date,
            isLocked: false,
          ),
      ],
      cycleSummary: plan.cycleSummary,
      createdAt: plan.createdAt,
      updatedAt: DateTime.now().toUtc(),
    );
  }
}

class PlanDraftController extends AsyncNotifier<PlanDraft?> {
  @override
  Future<PlanDraft?> build() async {
    return ref.watch(planRepositoryProvider).loadDraft();
  }

  Future<PlanDraft> ensureDraft() async {
    final existing =
        state.value ?? ref.read(planRepositoryProvider).loadDraft();
    final draft = existing ?? PlanDraft();
    if (existing == null) {
      ref.read(planRepositoryProvider).saveDraft(draft);
    }
    state = AsyncData(draft);
    return draft;
  }

  Future<void> save(PlanDraft draft) async {
    ref.read(planRepositoryProvider).saveDraft(draft);
    state = AsyncData(draft);
  }

  Future<void> discard() async {
    ref.read(planRepositoryProvider).deleteDraft();
    state = const AsyncData(null);
  }
}

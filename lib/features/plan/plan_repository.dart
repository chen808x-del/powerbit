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

final trainingPlansProvider = FutureProvider<List<TrainingPlan>>((ref) {
  return ref.watch(planRepositoryProvider).loadPlans();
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
    for (final plan in await loadPlans()) {
      if (plan.status == TrainingPlanStatus.active) return plan;
    }
    return null;
  }

  Future<List<TrainingPlan>> loadPlans() async {
    final plans = database
        .listByKind('training_plan')
        .map((record) => TrainingPlan.fromJson(record.payload))
        .toList();
    plans.sort((a, b) {
      if (a.status == TrainingPlanStatus.active &&
          b.status != TrainingPlanStatus.active) {
        return -1;
      }
      if (b.status == TrainingPlanStatus.active &&
          a.status != TrainingPlanStatus.active) {
        return 1;
      }
      return b.updatedAt.compareTo(a.updatedAt);
    });
    return plans;
  }

  Future<void> activatePlan(TrainingPlan plan) async {
    await activatePlanAt(
      plan,
      startWeek: 1,
      startDate: plan.startDate,
      consumeCandidate: true,
    );
  }

  Future<void> activatePlanAt(
    TrainingPlan plan, {
    required int startWeek,
    required DateTime startDate,
    bool consumeCandidate = false,
  }) async {
    if (startWeek < 1 || startWeek > plan.weeks) {
      throw ArgumentError.value(startWeek, 'startWeek');
    }
    final prepared = rebaseForExecution(
      plan,
      startWeek: startWeek,
      startDate: startDate,
    );
    for (final record in database.listByKind('training_plan')) {
      final existing = TrainingPlan.fromJson(record.payload);
      if (existing.status == TrainingPlanStatus.active) {
        database.putRecord(
          id: existing.id,
          kind: 'training_plan',
          payload: existing
              .copyWith(
                status: TrainingPlanStatus.paused,
                updatedAt: DateTime.now().toUtc(),
              )
              .toJson(),
        );
      }
    }
    final active = prepared.copyWith(
      status: TrainingPlanStatus.active,
      updatedAt: DateTime.now().toUtc(),
    );
    database.putRecord(
      id: active.id,
      kind: 'training_plan',
      payload: active.toJson(),
    );
    if (consumeCandidate) {
      database.softDelete('candidate_plan');
    }
  }

  TrainingPlan rebaseForExecution(
    TrainingPlan plan, {
    required int startWeek,
    required DateTime startDate,
  }) {
    final remainingWeeks = plan.weeks - startWeek + 1;
    final schedule = const PlanScheduleGenerator().generate(
      startDate: startDate,
      mode: plan.scheduleMode,
      weeks: remainingWeeks,
      trainingDaysPerWeek: plan.trainingDaysPerWeek,
      weekdays: plan.trainingWeekdays,
      deloadEvery: plan.deloadEvery,
      enforcePlanRange: false,
    );
    final datesByRelativeWeek = <int, List<DateTime>>{};
    for (final day in schedule) {
      datesByRelativeWeek.putIfAbsent(day.week, () => []).add(day.date);
    }
    final counts = <int, int>{};
    final sessions = <PlanSession>[];
    for (final session in plan.sessions) {
      if (session.week < startWeek) {
        sessions.add(
          session.copyWith(
            isSkipped: true,
            isMakeupPending: false,
            isLocked: true,
          ),
        );
        continue;
      }
      final relativeWeek = session.week - startWeek + 1;
      final sessionIndex = counts[relativeWeek] ?? 0;
      counts[relativeWeek] = sessionIndex + 1;
      final weekDates = datesByRelativeWeek[relativeWeek] ?? const [];
      if (weekDates.isEmpty) {
        throw StateError('无法为第${session.week}周重新计算训练日期');
      }
      final date = weekDates[sessionIndex.clamp(0, weekDates.length - 1)];
      sessions.add(
        session.copyWith(
          date: date,
          isSkipped: false,
          isMakeupPending: false,
          isLocked: false,
        ),
      );
    }
    return TrainingPlan(
      id: plan.id,
      name: plan.name,
      status: plan.status,
      weeks: plan.weeks,
      startDate: dateOnly(startDate),
      scheduleMode: plan.scheduleMode,
      trainingDaysPerWeek: plan.trainingDaysPerWeek,
      trainingWeekdays: plan.trainingWeekdays,
      deloadEvery: plan.deloadEvery,
      sessions: sessions,
      cycleSummary: plan.cycleSummary,
      createdAt: plan.createdAt,
      updatedAt: DateTime.now().toUtc(),
    );
  }

  Future<void> updatePlan(TrainingPlan plan) async {
    database.putRecord(
      id: plan.id,
      kind: 'training_plan',
      payload: plan.copyWith(updatedAt: DateTime.now().toUtc()).toJson(),
    );
  }

  /// Renames a plan. Returns false when the name is blank or unchanged.
  Future<bool> renamePlan(TrainingPlan plan, String name) async {
    final next = name.trim();
    if (next.isEmpty || next == plan.name) return false;
    await updatePlan(plan.copyWith(name: next));
    return true;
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
